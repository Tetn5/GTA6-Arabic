use std::ffi::CStr;
use std::sync::OnceLock;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};

use crate::mod_log;
use crate::packs::LarPack;
use crate::win32::{
    FlushInstructionCache, GetCurrentProcess, MEM_COMMIT, MEM_RESERVE, PAGE_EXECUTE_READ,
    PAGE_EXECUTE_READWRITE, VirtualAlloc, VirtualProtect, write_protected_bytes,
};

/// Verified RVAs and signatures for GTA VI Xbox Series 1.0.2.1 (`game_scarlett_master.exe`).
pub const ENTRY_POINT_RVA: usize = 0x56A1EC8;
pub const ENTRY_POINT_SIG: [u8; 14] = [
    0x48, 0x83, 0xEC, 0x28, 0xE8, 0x0B, 0x00, 0x00, 0x00, 0x48, 0x83, 0xC4, 0x28, 0xE9,
];

pub const SITE_A_RVA: usize = 0x375D280;
pub const SITE_A_STOLEN_LEN: usize = 7;
pub const SITE_A_SIG: [u8; 12] = [
    0x56, 0x57, 0x53, 0x48, 0x83, 0xEC, 0x40, 0x45, 0x31, 0xC9, 0x31, 0xF6,
];

pub const SITE_B_RVA: usize = 0x0C3F49E;
pub const SITE_B_SIG_OFFSET: usize = 7;
pub const SITE_B_SIG: [u8; 15] = [
    0xFF, 0x50, 0x08, 0x84, 0xC0, 0x74, 0x05, 0x48, 0x8B, 0x7C, 0x24, 0x40, 0x8A, 0x4E, 0x2F,
];

pub const SITE_C_RVA: usize = 0x27F7A70;
pub const SITE_C_STOLEN_LEN: usize = 5;
pub const SITE_C_SIG: [u8; 12] = [
    0x56, 0x48, 0x83, 0xEC, 0x30, 0x48, 0x8D, 0x44, 0x24, 0x50, 0xBA, 0x00,
];
pub const SITE_C_POST_RVA: usize = 0x54F9210;

pub const CODE_PAGE_LEN: usize = 4096;

static STRING_PACK: OnceLock<LarPack> = OnceLock::new();
static ORIG_GET_TEXT: AtomicUsize = AtomicUsize::new(0);
static ORIG_SUBTITLE_FORMAT: AtomicUsize = AtomicUsize::new(0);
static SUBTITLE_POST_FN: AtomicUsize = AtomicUsize::new(0);

static STUB_PAGE: AtomicUsize = AtomicUsize::new(0);
static STUB_CURSOR: AtomicUsize = AtomicUsize::new(0);
static ENTRY_PATCH_ADDR: AtomicUsize = AtomicUsize::new(0);

pub static HOOK_HITS_GET: AtomicU64 = AtomicU64::new(0);
pub static HOOK_HITS_WIDGET: AtomicU64 = AtomicU64::new(0);
pub static HOOK_HITS_SUBTITLE: AtomicU64 = AtomicU64::new(0);
pub static HOOK_MISSES: AtomicU64 = AtomicU64::new(0);

pub fn rel32_jump(from: usize, to: usize) -> Result<[u8; 5], String> {
    let disp = to as i64 - (from as i64 + 5);
    let rel = i32::try_from(disp)
        .map_err(|_| format!("rel32 jump out of range: {from:#x} -> {to:#x}"))?;
    let [a, b, c, d] = rel.to_le_bytes();
    Ok([0xE9, a, b, c, d])
}

/// Allocates a 4 KiB RWX page within `rel32` jump reach of all `anchors`.
pub unsafe fn alloc_near_code_page(base: usize, anchors: &[usize]) -> Result<usize, String> {
    let aligned = base & !0xFFFF;
    let in_range = |cand: usize| -> bool {
        anchors.iter().all(|&a| {
            rel32_jump(a, cand).is_ok() && rel32_jump(cand + 512, a + 16).is_ok()
        })
    };
    let found = (0x10_0000..0x7000_0000usize)
        .step_by(0x10_0000)
        .flat_map(|d| [aligned.checked_sub(d), aligned.checked_add(d)])
        .flatten()
        .filter(|&cand| in_range(cand))
        .find_map(|place| {
            let got = unsafe {
                VirtualAlloc(
                    place as *const _,
                    CODE_PAGE_LEN,
                    MEM_COMMIT | MEM_RESERVE,
                    PAGE_EXECUTE_READWRITE,
                )
            } as usize;
            (got != 0 && in_range(got)).then_some(got)
        });
    found.ok_or_else(|| format!("failed allocating near RWX code page for base {base:#x}"))
}

/// Installs a one-shot trampoline on `entry_addr` that preserves all volatile Win64 arg
/// registers and 16-byte stack alignment, calls `callback()`, and jumps back to the
/// restored `entry_addr`.
pub unsafe fn install_entry_hook(
    image_base: usize,
    entry_addr: usize,
    expected_sig: &[u8],
    callback: unsafe extern "win64" fn(),
) -> Result<(), String> {
    let actual = unsafe { std::slice::from_raw_parts(entry_addr as *const u8, expected_sig.len()) };
    if actual != expected_sig {
        return Err(format!(
            "EntryPoint signature mismatch at {entry_addr:#x}: found {:02x?}",
            actual
        ));
    }

    let anchors = [
        entry_addr,
        image_base + SITE_A_RVA,
        image_base + SITE_B_RVA,
        image_base + SITE_C_RVA,
    ];
    let page = unsafe { alloc_near_code_page(image_base, &anchors)? };
    let stub = page;

    // Trampoline layout (37 bytes):
    //   51                      push rcx
    //   52                      push rdx
    //   41 50                   push r8
    //   41 51                   push r9
    //   48 83 EC 28             sub rsp, 0x28    (aligns stack to 16 + 32B shadow space)
    //   48 B8 <imm64>           mov rax, callback
    //   FF D0                   call rax
    //   48 83 C4 28             add rsp, 0x28
    //   41 59                   pop r9
    //   41 58                   pop r8
    //   5A                      pop rdx
    //   59                      pop rcx
    //   E9 <rel32>              jmp entry_addr   (now restored to original bytes!)
    let mut code = [0u8; 37];
    code[0] = 0x51;
    code[1] = 0x52;
    code[2..4].copy_from_slice(&[0x41, 0x50]);
    code[4..6].copy_from_slice(&[0x41, 0x51]);
    code[6..10].copy_from_slice(&[0x48, 0x83, 0xEC, 0x28]);
    code[10..12].copy_from_slice(&[0x48, 0xB8]);
    code[12..20].copy_from_slice(&(callback as *const () as u64).to_le_bytes());
    code[20..22].copy_from_slice(&[0xFF, 0xD0]);
    code[22..26].copy_from_slice(&[0x48, 0x83, 0xC4, 0x28]);
    code[26..28].copy_from_slice(&[0x41, 0x59]);
    code[28..30].copy_from_slice(&[0x41, 0x58]);
    code[30] = 0x5A;
    code[31] = 0x59;
    let jmp_back = rel32_jump(stub + 32, entry_addr)?;
    code[32..37].copy_from_slice(&jmp_back);

    unsafe {
        std::ptr::copy_nonoverlapping(code.as_ptr(), stub as *mut u8, code.len());
        FlushInstructionCache(GetCurrentProcess(), stub as *const _, code.len());
    }

    STUB_PAGE.store(page, Ordering::Release);
    STUB_CURSOR.store((stub + code.len()).next_multiple_of(16), Ordering::Release);
    ENTRY_PATCH_ADDR.store(entry_addr, Ordering::Release);

    let jmp_to_stub = rel32_jump(entry_addr, stub)?;
    unsafe { write_protected_bytes(entry_addr, &jmp_to_stub)? };
    Ok(())
}

/// Restores the original 5 bytes at `EntryPoint` so the trampoline can jump right back into it.
pub unsafe fn restore_entry_point(original_five: &[u8; 5]) -> Result<(), String> {
    let addr = ENTRY_PATCH_ADDR.load(Ordering::Acquire);
    if addr == 0 {
        return Err("entry point address not recorded".to_owned());
    }
    unsafe { write_protected_bytes(addr, original_five) }
}

pub unsafe fn install_prologue_hook(
    target_addr: usize,
    expected_sig: &[u8],
    stolen_len: usize,
    stub_cursor: &mut usize,
    detour_fn: usize,
    orig_slot: &AtomicUsize,
) -> Result<(), String> {
    if stolen_len < 5 || expected_sig.len() < stolen_len {
        return Err("invalid stolen_len".to_owned());
    }
    let actual = unsafe { std::slice::from_raw_parts(target_addr as *const u8, expected_sig.len()) };
    if actual != expected_sig {
        return Err(format!(
            "prologue mismatch at {target_addr:#x}: expected {:02x?}, found {:02x?}",
            expected_sig, actual
        ));
    }

    let tramp = *stub_cursor;
    let jmp_back = rel32_jump(tramp + stolen_len, target_addr + stolen_len)?;
    unsafe {
        std::ptr::copy_nonoverlapping(expected_sig.as_ptr(), tramp as *mut u8, stolen_len);
        std::ptr::copy_nonoverlapping(
            jmp_back.as_ptr(),
            (tramp + stolen_len) as *mut u8,
            jmp_back.len(),
        );
    }
    orig_slot.store(tramp, Ordering::Release);
    *stub_cursor = (tramp + stolen_len + jmp_back.len()).next_multiple_of(16);

    let relay = *stub_cursor;
    let mut relay_bytes = [0u8; 12];
    relay_bytes[0] = 0x48;
    relay_bytes[1] = 0xB8;
    relay_bytes[2..10].copy_from_slice(&(detour_fn as u64).to_le_bytes());
    relay_bytes[10] = 0xFF;
    relay_bytes[11] = 0xE0;
    unsafe {
        std::ptr::copy_nonoverlapping(relay_bytes.as_ptr(), relay as *mut u8, relay_bytes.len());
    }
    *stub_cursor = (relay + relay_bytes.len()).next_multiple_of(16);

    let jmp_to_relay = rel32_jump(target_addr, relay)?;
    let mut patch = vec![0x90u8; stolen_len];
    patch[..5].copy_from_slice(&jmp_to_relay);
    unsafe { write_protected_bytes(target_addr, &patch)? };
    Ok(())
}

pub unsafe fn install_site_b_hook(
    patch_addr: usize,
    sig_addr: usize,
    expected_sig: &[u8],
    stub_cursor: &mut usize,
    detour_fn: usize,
) -> Result<(), String> {
    if patch_addr < sig_addr || patch_addr + 5 > sig_addr + expected_sig.len() {
        return Err("invalid Site B signature span".to_owned());
    }
    let actual = unsafe { std::slice::from_raw_parts(sig_addr as *const u8, expected_sig.len()) };
    if actual != expected_sig {
        return Err(format!(
            "Site B mismatch at {sig_addr:#x}: expected {:02x?}, found {:02x?}",
            expected_sig, actual
        ));
    }

    let stub_b = *stub_cursor;
    let jmp_back = rel32_jump(stub_b + 36, patch_addr + 5)?;
    let mut code = [0u8; 41];
    code[0..3].copy_from_slice(&[0x8B, 0x4E, 0x28]); // mov ecx, dword ptr [rsi+28h]
    code[3..8].copy_from_slice(&[0x48, 0x8B, 0x54, 0x24, 0x40]); // mov rdx, [rsp+40h]
    code[8..12].copy_from_slice(&[0x48, 0x83, 0xEC, 0x20]); // sub rsp, 20h
    code[12..14].copy_from_slice(&[0x48, 0xB8]); // mov rax, detour_fn
    code[14..22].copy_from_slice(&(detour_fn as u64).to_le_bytes());
    code[22..24].copy_from_slice(&[0xFF, 0xD0]); // call rax
    code[24..28].copy_from_slice(&[0x48, 0x83, 0xC4, 0x20]); // add rsp, 20h
    code[28..31].copy_from_slice(&[0x48, 0x89, 0xC7]); // mov rdi, rax
    code[31..36].copy_from_slice(&[0x48, 0x89, 0x44, 0x24, 0x40]); // mov [rsp+40h], rax
    code[36..41].copy_from_slice(&jmp_back); // jmp patch_addr + 5

    unsafe {
        std::ptr::copy_nonoverlapping(code.as_ptr(), stub_b as *mut u8, code.len());
    }
    *stub_cursor = (stub_b + code.len()).next_multiple_of(16);

    let jmp_to_stub = rel32_jump(patch_addr, stub_b)?;
    unsafe { write_protected_bytes(patch_addr, &jmp_to_stub)? };
    Ok(())
}

/// Returns true if `bytes` contains any UTF-8 encoded Arabic script codepoint
/// (Basic Arabic `U+0600..=U+06FF` or Presentation Forms `U+FB50..=U+FDFF`, `U+FE70..=U+FEFF`).
pub fn contains_arabic_utf8(bytes: &[u8]) -> bool {
    let Ok(s) = std::str::from_utf8(bytes) else {
        return false;
    };
    s.chars().any(|ch| {
        let cp = ch as u32;
        (0x0600..=0x06FF).contains(&cp)
            || (0xFB50..=0xFDFF).contains(&cp)
            || (0xFE70..=0xFEFF).contains(&cp)
    })
}

#[inline]
unsafe fn resolve_arabic(hash: u32, orig: *const u8, is_widget: bool) -> *const u8 {
    if orig.is_null() {
        return orig;
    }
    let Some(pack) = STRING_PACK.get() else {
        return orig;
    };
    let Some((ptr, _len)) = pack.lookup_cstr(hash) else {
        HOOK_MISSES.fetch_add(1, Ordering::Relaxed);
        return orig;
    };
    let hits = if is_widget {
        HOOK_HITS_WIDGET.fetch_add(1, Ordering::Relaxed)
            + HOOK_HITS_GET.load(Ordering::Relaxed)
            + 1
    } else {
        HOOK_HITS_GET.fetch_add(1, Ordering::Relaxed)
            + HOOK_HITS_WIDGET.load(Ordering::Relaxed)
            + 1
    };
    if hits == 1 || hits == 100 || hits == 1000 || (hits % 10_000) == 0 {
        mod_log!(
            "text: Arabic active (hits_get={}, hits_widget={}, hits_sub={}, misses={})",
            HOOK_HITS_GET.load(Ordering::Relaxed),
            HOOK_HITS_WIDGET.load(Ordering::Relaxed),
            HOOK_HITS_SUBTITLE.load(Ordering::Relaxed),
            HOOK_MISSES.load(Ordering::Relaxed)
        );
    }
    ptr
}

unsafe extern "win64" fn detour_get_text(ctx: *mut u8, hash: u32, raw: u8) -> *const u8 {
    let tramp = ORIG_GET_TEXT.load(Ordering::Acquire);
    let orig_fn: unsafe extern "win64" fn(*mut u8, u32, u8) -> *const u8 =
        unsafe { std::mem::transmute(tramp) };
    let orig = unsafe { orig_fn(ctx, hash, raw) };
    unsafe { resolve_arabic(hash, orig, false) }
}

unsafe extern "win64" fn detour_widget_text(hash: u32, orig: *const u8) -> *const u8 {
    unsafe { resolve_arabic(hash, orig, true) }
}

unsafe extern "win64" fn detour_subtitle_format(
    out_buf: *mut u8,
    arg2: u64,
    color: u32,
    speaker: *const u8,
    dialogue: *const u8,
) -> usize {
    let call_orig = || -> usize {
        let tramp = ORIG_SUBTITLE_FORMAT.load(Ordering::Acquire);
        let orig_fn: unsafe extern "win64" fn(*mut u8, u64, u32, *const u8, *const u8) -> usize =
            unsafe { std::mem::transmute(tramp) };
        unsafe { orig_fn(out_buf, arg2, color, speaker, dialogue) }
    };

    if out_buf.is_null() || speaker.is_null() || dialogue.is_null() {
        return call_orig();
    }
    let spk = unsafe { CStr::from_ptr(speaker.cast::<i8>()).to_bytes() };
    let dlg = unsafe { CStr::from_ptr(dialogue.cast::<i8>()).to_bytes() };
    if !contains_arabic_utf8(spk) && !contains_arabic_utf8(dlg) {
        return call_orig();
    }

    HOOK_HITS_SUBTITLE.fetch_add(1, Ordering::Relaxed);

    let nl_tilde = dlg.windows(3).position(|w| w == b"~n~");
    let nl_byte = dlg.iter().position(|&b| b == b'\n');
    let split_at = match (nl_tilde, nl_byte) {
        (Some(a), Some(b)) => Some(a.min(b)),
        (Some(a), None) => Some(a),
        (None, Some(b)) => Some(b),
        (None, None) => None,
    };
    let (first_line, rest) = match split_at {
        Some(idx) => (&dlg[..idx], &dlg[idx..]),
        None => (dlg, &[][..]),
    };

    let mut buf = [0u8; 0x1800];
    let mut pos = 0usize;
    let mut push_bytes = |src: &[u8]| {
        let avail = (buf.len() - 1).saturating_sub(pos);
        let n = src.len().min(avail);
        buf[pos..pos + n].copy_from_slice(&src[..n]);
        pos += n;
    };

    push_bytes(first_line);
    if !spk.is_empty() {
        let tag = format!(" ~HC_0x{color:08x}~:");
        push_bytes(tag.as_bytes());
        push_bytes(spk);
        push_bytes(b"~s~");
    }
    push_bytes(rest);

    unsafe {
        std::ptr::copy_nonoverlapping(buf.as_ptr(), out_buf, pos + 1);
    }
    let post = SUBTITLE_POST_FN.load(Ordering::Acquire);
    if post != 0 {
        let post_fn: unsafe extern "win64" fn(*mut u8) -> usize =
            unsafe { std::mem::transmute(post) };
        return unsafe { post_fn(out_buf) };
    }
    pos
}

/// Installs Site A (`GetTextString`), optionally Site B (UI widget resolver — skipped in
/// `subtitles_only` mode so all UI/menus/HUD/phone widgets stay in the original language),
/// and Site C (subtitle RTL formatter).
pub unsafe fn install_text_hooks(
    image_base: usize,
    image_size: usize,
    pack: LarPack,
    hook_widgets: bool,
) -> Result<usize, String> {
    let entries_count = pack.entries.len();
    let _ = STRING_PACK.set(pack);

    if SITE_A_RVA + SITE_A_SIG.len() > image_size || SITE_B_RVA + 8 > image_size {
        return Err(format!("image too small ({image_size:#x}) for text hooks"));
    }

    let page = STUB_PAGE.load(Ordering::Acquire);
    let mut cursor = STUB_CURSOR.load(Ordering::Acquire);
    if page == 0 || cursor == 0 {
        return Err("stub code page not initialized".to_owned());
    }

    let site_a_addr = image_base + SITE_A_RVA;
    let site_b_patch_addr = image_base + SITE_B_RVA;
    let site_b_sig_addr = site_b_patch_addr - SITE_B_SIG_OFFSET;

    unsafe {
        install_prologue_hook(
            site_a_addr,
            &SITE_A_SIG,
            SITE_A_STOLEN_LEN,
            &mut cursor,
            detour_get_text as *const () as usize,
            &ORIG_GET_TEXT,
        )?;
    }

    let mut installed = 1usize;
    if hook_widgets {
        unsafe {
            install_site_b_hook(
                site_b_patch_addr,
                site_b_sig_addr,
                &SITE_B_SIG,
                &mut cursor,
                detour_widget_text as *const () as usize,
            )?;
        }
        installed += 1;
    }

    if SITE_C_RVA + SITE_C_SIG.len() <= image_size && SITE_C_POST_RVA < image_size {
        SUBTITLE_POST_FN.store(image_base + SITE_C_POST_RVA, Ordering::Release);
        match unsafe {
            install_prologue_hook(
                image_base + SITE_C_RVA,
                &SITE_C_SIG,
                SITE_C_STOLEN_LEN,
                &mut cursor,
                detour_subtitle_format as *const () as usize,
                &ORIG_SUBTITLE_FORMAT,
            )
        } {
            Ok(()) => installed += 1,
            Err(e) => mod_log!("text: Site C subtitle RTL hook skipped: {e}"),
        }
    }

    STUB_CURSOR.store(cursor, Ordering::Release);
    let mut old = 0u32;
    unsafe {
        VirtualProtect(page as *const _, CODE_PAGE_LEN, PAGE_EXECUTE_READ, &mut old);
        FlushInstructionCache(GetCurrentProcess(), page as *const _, CODE_PAGE_LEN);
    }

    mod_log!(
        "text: installed {installed} hooks (entries={entries_count}, hook_widgets={hook_widgets}, site_a={site_a_addr:#x})"
    );
    Ok(installed)
}
