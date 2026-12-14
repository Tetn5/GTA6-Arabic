pub mod config;
pub mod dstorage_hook;
pub mod log;
pub mod packs;
pub mod text_hooks;
pub mod win32;

use std::ffi::c_void;
use std::path::PathBuf;
use std::sync::OnceLock;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};

use crate::config::{ModConfig, matches_target_language};
use crate::packs::{LarFontPack, LarPack};
use crate::win32::{
    DLL_PROCESS_ATTACH, DisableThreadLibraryCalls, GetModuleHandleW, GetProcAddress,
    GetUserDefaultLocaleNameFn, LDR_DLL_LOADED_NOTIFICATION_DATA,
    LDR_DLL_NOTIFICATION_REASON_LOADED, LdrRegisterDllNotificationFn, module_path_from_handle,
    utf16_ptr_to_string,
};

/// IAT slot RVA of `GetUserDefaultLocaleName` in GTA VI Xbox Series 1.0.2.1.
const GET_USER_DEFAULT_LOCALE_IAT_RVA: usize = 0x6793A90;

static MOD_DIR: OnceLock<PathBuf> = OnceLock::new();
static DLL_STEM: OnceLock<String> = OnceLock::new();
static IMAGE_BASE: AtomicUsize = AtomicUsize::new(0);
static IMAGE_SIZE: AtomicUsize = AtomicUsize::new(0);
static ATTACHED_TO_TITLE: AtomicBool = AtomicBool::new(false);
static ENTRY_RAN: AtomicBool = AtomicBool::new(false);

fn is_title_image_name(base_name: &str) -> bool {
    let lower = base_name.to_ascii_lowercase();
    lower.starts_with("larp-image-")
        || lower.starts_with("victory-image-")
        || lower.starts_with("game_scarlett_master")
}

/// Queries the effective game locale as VODKA exposes it to GTA VI via its bound
/// `GetUserDefaultLocaleName` IAT slot (which automatically honors `LARP_GAME_LANGUAGE`
/// set by VODKA Launcher's Settings -> Game & Paths -> Game Language, and otherwise
/// falls back to the Windows user locale).
unsafe fn query_effective_game_locale(image_base: usize) -> String {
    let iat_slot = image_base + GET_USER_DEFAULT_LOCALE_IAT_RVA;
    let bound_fn_addr = unsafe { *(iat_slot as *const usize) };
    if bound_fn_addr != 0 {
        let f: GetUserDefaultLocaleNameFn = unsafe { std::mem::transmute(bound_fn_addr) };
        let mut buf = [0u16; 128];
        let n = unsafe { f(buf.as_mut_ptr(), buf.len() as i32) };
        if n > 0 {
            let s = unsafe { utf16_ptr_to_string(buf.as_ptr(), buf.len()) };
            if !s.is_empty() {
                return s;
            }
        }
    }
    if let Ok(env_lang) = std::env::var("LARP_GAME_LANGUAGE")
        && !env_lang.trim().is_empty()
    {
        return env_lang.trim().to_owned();
    }
    String::new()
}

/// Runs once on the title's main thread right before `game_scarlett_master.exe` executes
/// its very first instruction. All VODKA IAT bindings and hooks are already in place,
/// and no Windows loader lock is held.
unsafe extern "win64" fn on_title_entry() {
    if ENTRY_RAN.swap(true, Ordering::AcqRel) {
        return;
    }

    let orig_five: [u8; 5] = text_hooks::ENTRY_POINT_SIG[..5].try_into().unwrap();
    if let Err(e) = unsafe { text_hooks::restore_entry_point(&orig_five) } {
        mod_log!("FATAL: failed restoring EntryPoint bytes: {e}");
        return;
    }

    let Some(mod_dir) = MOD_DIR.get() else {
        return;
    };
    let dll_stem = DLL_STEM.get().map_or("gta6_arabic_fr", |s| s.as_str());
    let base = IMAGE_BASE.load(Ordering::Acquire);
    let size = IMAGE_SIZE.load(Ordering::Acquire);

    let cfg = ModConfig::load(mod_dir, dll_stem);
    let env_lang = std::env::var("LARP_GAME_LANGUAGE").unwrap_or_else(|_| "(unset)".to_owned());
    let locale = unsafe { query_effective_game_locale(base) };

    mod_log!(
        "entry: mod='{dll_stem}' base={base:#x} size={size:#x} effective_locale='{locale}' LARP_GAME_LANGUAGE='{env_lang}' target_language='{}' subtitles_only={} font='{}' enabled={}",
        cfg.target_language,
        cfg.subtitles_only,
        cfg.font,
        cfg.enabled
    );

    if !cfg.enabled {
        mod_log!("status: disabled via {dll_stem}.ini — game untouched");
        return;
    }

    if !matches_target_language(&locale, &cfg.target_language) {
        mod_log!(
            "status: dormant — active game language '{locale}' does not match target '{}'.",
            cfg.target_language
        );
        return;
    }

    let mode_label = if cfg.subtitles_only {
        "Arabic Subtitles-Only (English UI)"
    } else {
        "Full Arabic Localization"
    };
    mod_log!("status: ACTIVATING {mode_label} for locale '{locale}'!");

    match LarFontPack::load(&cfg.font_path) {
        Ok(font_pack) => {
            mod_log!(
                "font: loaded {} ({} chunks, {} bytes)",
                cfg.font_path.display(),
                font_pack.chunks.len(),
                font_pack.gfx.len()
            );
            if let Err(e) = unsafe { dstorage_hook::install(base, font_pack) } {
                mod_log!("ERROR: font DStorage hook failed: {e}");
            }
        }
        Err(e) => {
            mod_log!("ERROR: failed loading font pack: {e}");
        }
    }

    match LarPack::load(&cfg.pack_path) {
        Ok(str_pack) => {
            mod_log!(
                "strings: loaded {} ({} entries, shape_rtl={})",
                cfg.pack_path.display(),
                str_pack.entries.len(),
                str_pack.shape_rtl
            );
            // Always install all 3 hooks (Site A + Site B + Site C). In subtitles_only mode,
            // `ar_subtitles_only.bin` contains ONLY dialogue/subtitle hashes, so every UI/menu/phone
            // widget misses and stays 100% in the game's original language (English), while any
            // subtitle resolved through either Site A or Site B is reliably translated to Arabic.
            if let Err(e) =
                unsafe { text_hooks::install_text_hooks(base, size, str_pack, true) }
            {
                mod_log!("ERROR: text hook install failed: {e}");
            }
        }
        Err(e) => {
            mod_log!("ERROR: failed loading string pack: {e}");
        }
    }
}

unsafe extern "system" fn on_dll_notify(
    reason: u32,
    data: *const LDR_DLL_LOADED_NOTIFICATION_DATA,
    _context: *mut c_void,
) {
    if reason != LDR_DLL_NOTIFICATION_REASON_LOADED || data.is_null() {
        return;
    }
    if ATTACHED_TO_TITLE.load(Ordering::Acquire) {
        return;
    }

    let d = unsafe { &*data };
    if d.SizeOfImage < (64 * 1024 * 1024) || d.BaseDllName.is_null() || d.DllBase.is_null() {
        return;
    }
    let name_us = unsafe { &*d.BaseDllName };
    if name_us.Buffer.is_null() || name_us.Length == 0 {
        return;
    }
    let units = (name_us.Length / 2) as usize;
    let base_name =
        String::from_utf16_lossy(unsafe { std::slice::from_raw_parts(name_us.Buffer, units) });
    if !is_title_image_name(&base_name) {
        return;
    }

    if ATTACHED_TO_TITLE.swap(true, Ordering::AcqRel) {
        return;
    }

    let base = d.DllBase as usize;
    let size = d.SizeOfImage as usize;
    IMAGE_BASE.store(base, Ordering::Release);
    IMAGE_SIZE.store(size, Ordering::Release);

    mod_log!(
        "loader: detected mapped title image '{base_name}' at {base:#x} (SizeOfImage={size:#x})"
    );

    if text_hooks::ENTRY_POINT_RVA + text_hooks::ENTRY_POINT_SIG.len() > size {
        mod_log!("ERROR: mapped image smaller than expected EntryPoint RVA");
        return;
    }

    let ep = base + text_hooks::ENTRY_POINT_RVA;
    match unsafe {
        text_hooks::install_entry_hook(base, ep, &text_hooks::ENTRY_POINT_SIG, on_title_entry)
    } {
        Ok(()) => mod_log!("loader: armed EntryPoint trampoline at {ep:#x}"),
        Err(e) => mod_log!("ERROR: failed arming EntryPoint hook: {e}"),
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "system" fn DllMain(
    hinst: *mut c_void,
    reason: u32,
    _reserved: *mut c_void,
) -> i32 {
    if reason == DLL_PROCESS_ATTACH {
        unsafe { DisableThreadLibraryCalls(hinst) };
        if let Some((dir, stem)) = module_path_from_handle(hinst) {
            log::init(&dir, &stem);
            let _ = MOD_DIR.set(dir.clone());
            let _ = DLL_STEM.set(stem.clone());
            mod_log!("{stem} v1.1.0 loaded from {}", dir.display());
        }

        let ntdll_name: Vec<u16> = "ntdll.dll\0".encode_utf16().collect();
        let ntdll = unsafe { GetModuleHandleW(ntdll_name.as_ptr()) };
        if !ntdll.is_null() {
            let proc = unsafe { GetProcAddress(ntdll, b"LdrRegisterDllNotification\0".as_ptr()) };
            if !proc.is_null() {
                let reg: LdrRegisterDllNotificationFn = unsafe { std::mem::transmute(proc) };
                let mut cookie: *mut c_void = std::ptr::null_mut();
                let status = unsafe { reg(0, on_dll_notify, std::ptr::null_mut(), &mut cookie) };
                mod_log!("loader: LdrRegisterDllNotification status={status:#x}");
            } else {
                mod_log!("ERROR: LdrRegisterDllNotification not found in ntdll.dll");
            }
        }
    }
    1
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::config::{ModConfig, matches_target_language};
    use crate::dstorage_hook::{
        DStorageRequest, OPT_BCPACK, OPT_MEMORY_SOURCE, OPT_PAGE_DESTINATION, OPT_ZLIB,
        is_data_rpf_path, maybe_rewrite_font_request,
    };
    use crate::packs::{LarFontPack, LarPack};
    use crate::text_hooks::{
        CODE_PAGE_LEN, contains_arabic_utf8, install_prologue_hook, install_site_b_hook,
        rel32_jump,
    };
    use crate::win32::{MEM_COMMIT, MEM_RELEASE, MEM_RESERVE, PAGE_EXECUTE_READWRITE, VirtualAlloc, VirtualFree};
    use std::ffi::CStr;
    use std::path::Path;
    use std::sync::atomic::AtomicUsize;

    fn build_lar1(items: &[(u32, &str)], shape_rtl: bool) -> Vec<u8> {
        let mut sorted = items.to_vec();
        sorted.sort_by_key(|&(h, _)| h);
        let mut index = Vec::new();
        let mut blob = Vec::new();
        for (h, text) in &sorted {
            let off = blob.len() as u32;
            let raw = text.as_bytes();
            let ln = raw.len() as u32;
            index.extend_from_slice(&h.to_le_bytes());
            index.extend_from_slice(&off.to_le_bytes());
            index.extend_from_slice(&ln.to_le_bytes());
            blob.extend_from_slice(raw);
            blob.push(0);
        }
        let mut out = Vec::new();
        out.extend_from_slice(b"LAR1");
        out.extend_from_slice(&1u32.to_le_bytes());
        out.extend_from_slice(&(sorted.len() as u32).to_le_bytes());
        out.extend_from_slice(&(u32::from(shape_rtl)).to_le_bytes());
        out.extend_from_slice(&index);
        out.extend_from_slice(&blob);
        out
    }

    fn build_laf1(chunks: &[(u64, &[u8])]) -> Vec<u8> {
        let mut gfx = Vec::new();
        let mut table = Vec::new();
        for &(rpf_off, payload) in chunks {
            let gfx_off = gfx.len() as u32;
            let chunk_len = payload.len() as u32;
            table.extend_from_slice(&rpf_off.to_le_bytes());
            table.extend_from_slice(&gfx_off.to_le_bytes());
            table.extend_from_slice(&chunk_len.to_le_bytes());
            gfx.extend_from_slice(payload);
        }
        let mut out = Vec::new();
        out.extend_from_slice(b"LAF1");
        out.extend_from_slice(&1u32.to_le_bytes());
        out.extend_from_slice(&(chunks.len() as u32).to_le_bytes());
        out.extend_from_slice(&(gfx.len() as u32).to_le_bytes());
        out.extend_from_slice(&table);
        out.extend_from_slice(&gfx);
        out
    }

    #[test]
    fn locale_matching_french_only_by_default() {
        assert!(matches_target_language("fr-FR", "fr"));
        assert!(matches_target_language("fr-CA", "fr"));
        assert!(matches_target_language("FR_fr", "fr"));
        assert!(matches_target_language("fr", "fr"));
        assert!(matches_target_language("fr-FR", "french"));
        assert!(!matches_target_language("en-US", "fr"));
        assert!(!matches_target_language("de-DE", "fr"));
        assert!(!matches_target_language("es-ES", "fr"));
        assert!(!matches_target_language("", "fr"));
        assert!(matches_target_language("en-US", "all"));
    }

    #[test]
    fn config_parsing_defaults_and_presets() {
        let dir = Path::new("C:\\mods");
        let cfg = ModConfig::parse("", dir, false);
        assert!(cfg.enabled);
        assert!(!cfg.subtitles_only);
        assert_eq!(cfg.target_language, "fr");
        assert!(cfg.font_path.ends_with("ar_font_tajawal_comfort.bin"));
        assert!(cfg.pack_path.ends_with("ar_strings_packed.bin"));

        let cfg_subs = ModConfig::parse("", dir, true);
        assert!(cfg_subs.enabled);
        assert!(cfg_subs.subtitles_only);
        assert_eq!(cfg_subs.target_language, "all");
        assert!(cfg_subs.font_path.ends_with("ar_font_tajawal_comfort.bin"));
        assert!(cfg_subs.pack_path.ends_with("ar_subtitles_only.bin"));

        let cfg2 = ModConfig::parse("enabled = true\ntarget_language = fr\nfont = cairo_comfort # rounded\n", dir, false);
        assert!(cfg2.font_path.ends_with("ar_font_cairo_comfort.bin"));
    }

    #[test]
    fn dstorage_request_rewrite_only_targets_data_rpf_font_chunks() {
        assert!(is_data_rpf_path("G:\\data.rpf"));
        assert!(is_data_rpf_path("G:\\.\\data.rpf"));
        assert!(is_data_rpf_path("D:/GTA6/DATA.RPF"));
        assert!(!is_data_rpf_path("G:\\pack\\core_licenses\\core_licenses_data.rpf"));
        assert!(!is_data_rpf_path("G:\\common.rpf"));

        let c0 = b"GFX*arabic_font_chunk_zero";
        let c1 = b"arabic_font_chunk_one_tail";
        let fp = LarFontPack::from_bytes(build_laf1(&[(0x0ADF3000, c0), (0x0ADFC1F0, c1)])).unwrap();

        let mut dst = vec![0u8; c0.len()];
        let req = DStorageRequest {
            options: OPT_ZLIB,
            destination: dst.as_mut_ptr().cast(),
            page_offset: 0,
            destination_size: c0.len() as u32,
            source: 0x1234 as *const c_void,
            offset: 0x0ADF3000,
            source_size: 10,
            intermediate_size: 0,
            tag: 42,
            name: std::ptr::null(),
        };

        // Non-data.rpf ignored
        assert!(maybe_rewrite_font_request(&req, false, &fp).is_none());

        // data.rpf matching chunk rewritten to uncompressed MEMORY_SOURCE
        let patched = maybe_rewrite_font_request(&req, true, &fp).unwrap();
        assert_eq!(patched.options & (OPT_ZLIB | OPT_BCPACK), 0);
        assert_eq!(patched.options & OPT_MEMORY_SOURCE, OPT_MEMORY_SOURCE);
        assert_eq!(patched.offset, 0);
        assert_eq!(patched.source_size as usize, c0.len());
        assert_eq!(patched.tag, 42);
        let copied = unsafe { std::slice::from_raw_parts(patched.source as *const u8, patched.source_size as usize) };
        assert_eq!(copied, c0);

        // PAGE_DESTINATION ignored safely
        let mut paged = req;
        paged.options |= OPT_PAGE_DESTINATION;
        assert!(maybe_rewrite_font_request(&paged, true, &fp).is_none());
    }

    #[test]
    fn arabic_utf8_detection_distinguishes_french_accents() {
        assert!(!contains_arabic_utf8("Paramètres vidéo — Français".as_bytes()));
        assert!(!contains_arabic_utf8("Hello World 123".as_bytes()));
        assert!(contains_arabic_utf8("الإعدادات".as_bytes()));
        assert!(contains_arabic_utf8("ﺽﺮﻌﻟﺍ".as_bytes()));
    }

    #[test]
    fn synthetic_site_a_and_b_detour_roundtrip() {
        static TEST_PACK: OnceLock<LarPack> = OnceLock::new();
        static TEST_ORIG_A: AtomicUsize = AtomicUsize::new(0);

        let full_ar = "إعدادات العرض والرسوميات الكاملة باللغة العربية";
        let _ = TEST_PACK.get_or_init(|| {
            LarPack::from_bytes(build_lar1(&[(0xC399_A717, full_ar)], true)).unwrap()
        });

        unsafe extern "win64" fn test_detour_a(ctx: *mut u8, hash: u32, raw: u8) -> *const u8 {
            let tramp = TEST_ORIG_A.load(Ordering::Acquire);
            let orig_fn: unsafe extern "win64" fn(*mut u8, u32, u8) -> *const u8 =
                unsafe { std::mem::transmute(tramp) };
            let orig = unsafe { orig_fn(ctx, hash, raw) };
            if orig.is_null() {
                return orig;
            }
            match TEST_PACK.get().unwrap().lookup_cstr(hash) {
                Some((p, _)) => p,
                None => orig,
            }
        }

        unsafe extern "win64" fn test_detour_b(hash: u32, orig: *const u8) -> *const u8 {
            if orig.is_null() {
                return orig;
            }
            match TEST_PACK.get().unwrap().lookup_cstr(hash) {
                Some((p, _)) => p,
                None => orig,
            }
        }

        #[repr(C)]
        struct FakeResolver {
            vtable: *const [usize; 2],
            should_resolve: u8,
        }
        #[repr(C)]
        struct FakeWidget {
            pad: [u8; 0x28],
            hash: u32,
            flags: u8,
            _pad2: [u8; 3],
            captured_stack_slot: *const u8,
        }
        unsafe extern "win64" fn fake_resolve(this: *const FakeResolver) -> u8 {
            unsafe { (*this).should_resolve }
        }

        unsafe {
            let page = VirtualAlloc(
                std::ptr::null(),
                CODE_PAGE_LEN * 2,
                MEM_COMMIT | MEM_RESERVE,
                PAGE_EXECUTE_READWRITE,
            ) as usize;
            assert!(page != 0);

            // Synthetic Site A
            let site_a_addr = page;
            let site_a_code: [u8; 29] = [
                0x56, 0x57, 0x53, 0x48, 0x83, 0xEC, 0x40, 0x45, 0x31, 0xC9, 0x31, 0xF6,
                0x31, 0xC0, 0x81, 0xFA, 0xAD, 0xDE, 0x00, 0x00, 0x48, 0x0F, 0x45, 0xC1,
                0x48, 0x83, 0xC4, 0x40, 0x5B,
            ];
            let site_a_epilogue: [u8; 3] = [0x5F, 0x5E, 0xC3];
            std::ptr::copy_nonoverlapping(site_a_code.as_ptr(), site_a_addr as *mut u8, site_a_code.len());
            std::ptr::copy_nonoverlapping(
                site_a_epilogue.as_ptr(),
                (site_a_addr + site_a_code.len()) as *mut u8,
                site_a_epilogue.len(),
            );

            // Synthetic Site B
            let site_b_addr = page + 0x100;
            let site_b_code: [u8; 64] = [
                0x56, 0x57, 0x48, 0x83, 0xEC, 0x58, 0x48, 0x89, 0xCE, 0x48, 0x89, 0xD7,
                0x4C, 0x89, 0x44, 0x24, 0x40, 0x4C, 0x89, 0xC9, 0x49, 0x8B, 0x01,
                0x90, 0x90, 0x90, 0x90, 0x90, 0x90, 0x90,
                0xFF, 0x50, 0x08, 0x84, 0xC0, 0x74, 0x05, 0x48, 0x8B, 0x7C, 0x24, 0x40, 0x8A, 0x4E, 0x2F,
                0x48, 0x8B, 0x44, 0x24, 0x40, 0x48, 0x89, 0x46, 0x30, 0x48, 0x89, 0xF8,
                0x48, 0x83, 0xC4, 0x58, 0x5F, 0x5E, 0xC3,
            ];
            std::ptr::copy_nonoverlapping(site_b_code.as_ptr(), site_b_addr as *mut u8, site_b_code.len());

            let mut cursor = page + CODE_PAGE_LEN;
            install_prologue_hook(
                site_a_addr,
                &text_hooks::SITE_A_SIG,
                text_hooks::SITE_A_STOLEN_LEN,
                &mut cursor,
                test_detour_a as *const () as usize,
                &TEST_ORIG_A,
            )
            .unwrap();
            install_site_b_hook(
                site_b_addr + 37,
                site_b_addr + 30,
                &text_hooks::SITE_B_SIG,
                &mut cursor,
                test_detour_b as *const () as usize,
            )
            .unwrap();

            let fr_orig = b"Affichage\0";
            let fn_a: unsafe extern "win64" fn(*mut u8, u32, u8) -> *const u8 =
                std::mem::transmute(site_a_addr);
            let out_ar = fn_a(fr_orig.as_ptr().cast_mut(), 0xC399_A717, 1);
            assert_eq!(CStr::from_ptr(out_ar.cast()).to_str().unwrap(), full_ar);
            assert_eq!(fn_a(fr_orig.as_ptr().cast_mut(), 0x1111_2222, 1), fr_orig.as_ptr());

            let vtable: [usize; 2] = [0, fake_resolve as *const () as usize];
            let resolver = FakeResolver { vtable: &vtable, should_resolve: 1 };
            let mut widget = FakeWidget {
                pad: [0; 0x28],
                hash: 0xC399_A717,
                flags: 0,
                _pad2: [0; 3],
                captured_stack_slot: std::ptr::null(),
            };
            let fn_b: unsafe extern "win64" fn(*mut FakeWidget, *const u8, *const u8, *const FakeResolver) -> *const u8 =
                std::mem::transmute(site_b_addr);
            let w_ar = fn_b(&mut widget, b"Fallback\0".as_ptr(), fr_orig.as_ptr(), &resolver);
            assert_eq!(CStr::from_ptr(w_ar.cast()).to_str().unwrap(), full_ar);
            assert_eq!(widget.captured_stack_slot, w_ar);

            VirtualFree(page as *mut _, 0, MEM_RELEASE);
        }
    }

    #[test]
    fn real_downloaded_packs_load_and_validate() {
        let Some(base_os) = std::env::var_os("GTA6_ARABIC_TEST_DIR").filter(|v| !v.is_empty())
        else {
            let _ = rel32_jump(0x1000, 0x2000).unwrap();
            return;
        };
        let base = Path::new(&base_os);
        let str_path = base.join("ar_strings_packed.bin");
        if str_path.exists() {
            let p = LarPack::load(&str_path).unwrap();
            assert!(p.entries.len() > 100_000);
            assert!(p.shape_rtl);
            assert!(p.lookup_cstr(0xC399_A717).is_some());
        }
        for fname in [
            "ar_font_tajawal_comfort.bin",
            "ar_font_cairo_comfort.bin",
            "ar_font_ibm_plex.bin",
            "ar_font_thmanyah_sans.bin",
            "ar_font_thmanyah_serif.bin",
            "ar_font_tahoma.bin",
        ] {
            let fp = base.join("fonts").join(fname);
            if fp.exists() {
                let loaded = LarFontPack::load(&fp).unwrap();
                assert_eq!(loaded.chunks.len(), 15);
                assert_eq!(loaded.gfx.len(), 926_563);
                assert!(loaded.chunk_for_offset(0x0ADF3000, 0x10000).is_some());
                assert!(loaded.chunk_for_offset(0x0AE81AD0, 0x2363).is_some());
            }
        }
        let _ = rel32_jump(0x1000, 0x2000).unwrap();
    }

    #[test]
    fn entry_point_trampoline_preserves_args_restores_bytes_and_runs_target() {
        static CALLBACK_RAN: AtomicBool = AtomicBool::new(false);
        static ORIG_FIVE: OnceLock<[u8; 5]> = OnceLock::new();

        unsafe extern "win64" fn fake_entry_cb() {
            CALLBACK_RAN.store(true, Ordering::Release);
            unsafe {
                text_hooks::restore_entry_point(ORIG_FIVE.get().unwrap()).unwrap();
            }
        }

        unsafe {
            // Allocate an executable page simulating the title image's EntryPoint
            let page = VirtualAlloc(
                std::ptr::null(),
                CODE_PAGE_LEN,
                MEM_COMMIT | MEM_RESERVE,
                PAGE_EXECUTE_READWRITE,
            ) as usize;
            assert!(page != 0);

            // Synthetic EntryPoint:
            //   48 89 C8   mov rax, rcx
            //   48 01 D0   add rax, rdx
            //   4C 01 C0   add rax, r8
            //   4C 01 C8   add rax, r9
            //   C3         ret
            let ep_code: [u8; 13] = [
                0x48, 0x89, 0xC8,
                0x48, 0x01, 0xD0,
                0x4C, 0x01, 0xC0,
                0x4C, 0x01, 0xC8,
                0xC3,
            ];
            std::ptr::copy_nonoverlapping(ep_code.as_ptr(), page as *mut u8, ep_code.len());
            let _ = ORIG_FIVE.set(ep_code[..5].try_into().unwrap());

            // Note: install_entry_hook anchors against image_base + SITE_*_RVA;
            // using `page` as both base and entry_addr works because all RVAs are < 90 MB (well within +/-2 GiB).
            text_hooks::install_entry_hook(page, page, &ep_code, fake_entry_cb).unwrap();

            // Verify first byte is now 0xE9 (jmp rel32)
            assert_eq!(*(page as *const u8), 0xE9);

            // Invoke the hooked EntryPoint with 4 distinct register arguments!
            let ep_fn: unsafe extern "win64" fn(u64, u64, u64, u64) -> u64 =
                std::mem::transmute(page);
            let sum = ep_fn(0x1111, 0x2222, 0x3333, 0x4444);
            assert!(CALLBACK_RAN.load(Ordering::Acquire));
            assert_eq!(sum, 0x1111 + 0x2222 + 0x3333 + 0x4444);

            // Verify original EntryPoint bytes were restored!
            let restored = std::slice::from_raw_parts(page as *const u8, ep_code.len());
            assert_eq!(restored, &ep_code);

            VirtualFree(page as *mut _, 0, MEM_RELEASE);
        }
    }

    #[test]
    fn dstorage_com_vtable_chain_patches_font_request_to_memory_source() {
        static RECEIVED_WAS_MEMORY: AtomicBool = AtomicBool::new(false);
        static RECEIVED_BYTES: OnceLock<Vec<u8>> = OnceLock::new();

        #[repr(C)]
        struct FakeComObj {
            vtable: *mut usize,
        }

        static mut FAKE_FILE: FakeComObj = FakeComObj { vtable: std::ptr::null_mut() };
        static mut FAKE_QUEUE_VTABLE: [usize; 12] = [0; 12];
        static mut FAKE_QUEUE: FakeComObj = FakeComObj { vtable: std::ptr::null_mut() };
        static mut FAKE_FACTORY_VTABLE: [usize; 16] = [0; 16];
        static mut FAKE_FACTORY: FakeComObj = FakeComObj { vtable: std::ptr::null_mut() };

        unsafe extern "system" fn fake_open_file(
            _this: *mut c_void,
            _path: *const u16,
            _iid: *const c_void,
            out: *mut *mut c_void,
        ) -> i32 {
            unsafe {
                *out = std::ptr::addr_of_mut!(FAKE_FILE).cast();
            }
            0
        }

        unsafe extern "system" fn fake_create_queue(
            _this: *mut c_void,
            _desc: *const c_void,
            _iid: *const c_void,
            out: *mut *mut c_void,
        ) -> i32 {
            unsafe {
                *out = std::ptr::addr_of_mut!(FAKE_QUEUE).cast();
            }
            0
        }

        unsafe extern "system" fn fake_enqueue_request(
            _this: *mut c_void,
            req: *const DStorageRequest,
        ) {
            let r = unsafe { *req };
            if (r.options & OPT_MEMORY_SOURCE) != 0 && (r.options & (OPT_ZLIB | OPT_BCPACK)) == 0 {
                RECEIVED_WAS_MEMORY.store(true, Ordering::Release);
                let data = unsafe {
                    std::slice::from_raw_parts(r.source as *const u8, r.source_size as usize)
                };
                let _ = RECEIVED_BYTES.set(data.to_vec());
            }
        }

        unsafe extern "system" fn fake_get_factory(
            _iid: *const c_void,
            out: *mut *mut c_void,
        ) -> i32 {
            unsafe {
                *out = std::ptr::addr_of_mut!(FAKE_FACTORY).cast();
            }
            0
        }

        let font_payload = b"GFX*TEST_ARABIC_FONT_CHUNK_0";
        let fp = LarFontPack::from_bytes(build_laf1(&[(0x0ADF3000, font_payload)])).unwrap();

        unsafe {
            FAKE_QUEUE_VTABLE[3] = fake_enqueue_request as *const () as usize;
            FAKE_QUEUE.vtable = std::ptr::addr_of_mut!(FAKE_QUEUE_VTABLE) as *mut usize;
            FAKE_FACTORY_VTABLE[4] = fake_open_file as *const () as usize;
            FAKE_FACTORY_VTABLE[10] = fake_create_queue as *const () as usize;
            FAKE_FACTORY.vtable = std::ptr::addr_of_mut!(FAKE_FACTORY_VTABLE) as *mut usize;

            // Simulate an IAT slot at `fake_base + DSTORAGE_GET_FACTORY_IAT_RVA`
            let mut fake_iat_slot: usize = fake_get_factory as *const () as usize;
            let fake_base = (&mut fake_iat_slot as *mut usize as usize)
                .wrapping_sub(dstorage_hook::DSTORAGE_GET_FACTORY_IAT_RVA);
            dstorage_hook::install(fake_base, fp).unwrap();

            // Call through the hooked IAT slot just like game_scarlett_master.exe does!
            let get_factory: unsafe extern "system" fn(*const c_void, *mut *mut c_void) -> i32 =
                std::mem::transmute(fake_iat_slot);
            let mut factory: *mut c_void = std::ptr::null_mut();
            assert_eq!(get_factory(std::ptr::null(), &mut factory), 0);

            let fv = *(factory as *const *const usize);
            let open_fn: unsafe extern "system" fn(*mut c_void, *const u16, *const c_void, *mut *mut c_void) -> i32 =
                std::mem::transmute(*fv.add(4));
            let create_q_fn: unsafe extern "system" fn(*mut c_void, *const c_void, *const c_void, *mut *mut c_void) -> i32 =
                std::mem::transmute(*fv.add(10));

            let path_w: Vec<u16> = "G:\\data.rpf\0".encode_utf16().collect();
            let mut file_obj: *mut c_void = std::ptr::null_mut();
            assert_eq!(open_fn(factory, path_w.as_ptr(), std::ptr::null(), &mut file_obj), 0);

            let mut queue_obj: *mut c_void = std::ptr::null_mut();
            assert_eq!(create_q_fn(factory, std::ptr::null(), std::ptr::null(), &mut queue_obj), 0);

            let qv = *(queue_obj as *const *const usize);
            let enq_fn: unsafe extern "system" fn(*mut c_void, *const DStorageRequest) =
                std::mem::transmute(*qv.add(3));

            let mut dst = vec![0u8; font_payload.len()];
            let req = DStorageRequest {
                options: OPT_ZLIB,
                destination: dst.as_mut_ptr().cast(),
                page_offset: 0,
                destination_size: font_payload.len() as u32,
                source: file_obj,
                offset: 0x0ADF3000,
                source_size: 16,
                intermediate_size: 0,
                tag: 0,
                name: std::ptr::null(),
            };
            enq_fn(queue_obj, &req);

            assert!(RECEIVED_WAS_MEMORY.load(Ordering::Acquire));
            assert_eq!(RECEIVED_BYTES.get().unwrap().as_slice(), font_payload);
            assert_eq!(dstorage_hook::FONT_CHUNKS_PATCHED.load(Ordering::Relaxed), 1);
        }
    }
}
