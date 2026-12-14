use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Mutex, OnceLock};

use crate::mod_log;
use crate::packs::LarFontPack;
use crate::win32::{utf16_ptr_to_string, write_protected_usize};

/// IAT slot RVA of `XCRDAPI.dll!DStorageGetFactory` in GTA VI Xbox Series 1.0.2.1.
pub const DSTORAGE_GET_FACTORY_IAT_RVA: usize = 0x6793FB8;

/// Xbox Series `IDStorageFactoryX` vtable indices (ABI-fixed by XCRDAPI.dll / VODKA dstorage.rs).
const FACTORY_VTABLE_OPEN_FILE: usize = 4; // +0x20
const FACTORY_VTABLE_CREATE_QUEUE: usize = 10; // +0x50

/// Xbox Series `IDStorageQueueX` vtable index for `EnqueueRequest`.
const QUEUE_VTABLE_ENQUEUE_REQUEST: usize = 3; // +0x18

/// VODKA / Xbox Series DirectStorage request option bits.
pub const OPT_ZLIB: u64 = 1;
pub const OPT_BCPACK: u64 = 0xf << 1;
pub const OPT_PAGE_DESTINATION: u64 = 1 << 21;
pub const OPT_MEMORY_SOURCE: u64 = 1 << 22;

/// Exact C layout of `DSTORAGE_REQUEST` in Xbox Series `XCRDAPI.dll` and VODKA `dstorage.rs`.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct DStorageRequest {
    pub options: u64,
    pub destination: *mut c_void,
    pub page_offset: u64,
    pub destination_size: u32,
    pub source: *const c_void,
    pub offset: u64,
    pub source_size: u32,
    pub intermediate_size: u32,
    pub tag: u64,
    pub name: *const i8,
}

const _: () = assert!(std::mem::size_of::<DStorageRequest>() == 72);

type DStorageGetFactoryFn =
    unsafe extern "system" fn(iid: *const c_void, out: *mut *mut c_void) -> i32;
type OpenFileFn = unsafe extern "system" fn(
    this: *mut c_void,
    path: *const u16,
    iid: *const c_void,
    out: *mut *mut c_void,
) -> i32;
type CreateQueueFn = unsafe extern "system" fn(
    this: *mut c_void,
    desc: *const c_void,
    iid: *const c_void,
    out: *mut *mut c_void,
) -> i32;
type EnqueueRequestFn =
    unsafe extern "system" fn(this: *mut c_void, request: *const DStorageRequest);

static FONT_PACK: OnceLock<LarFontPack> = OnceLock::new();
static ORIG_GET_FACTORY: AtomicUsize = AtomicUsize::new(0);
static ORIG_OPEN_FILE: AtomicUsize = AtomicUsize::new(0);
static ORIG_CREATE_QUEUE: AtomicUsize = AtomicUsize::new(0);
static ORIG_ENQUEUE_REQUEST: AtomicUsize = AtomicUsize::new(0);

static FACTORY_HOOKED: AtomicBool = AtomicBool::new(false);
static QUEUE_HOOKED: AtomicBool = AtomicBool::new(false);

static DATA_RPF_HANDLES: OnceLock<Mutex<Vec<usize>>> = OnceLock::new();
pub static FONT_CHUNKS_PATCHED: AtomicU64 = AtomicU64::new(0);
pub static FONT_BYTES_PATCHED: AtomicU64 = AtomicU64::new(0);

fn handles_lock() -> &'static Mutex<Vec<usize>> {
    DATA_RPF_HANDLES.get_or_init(|| Mutex::new(Vec::new()))
}

pub fn is_data_rpf_path(path: &str) -> bool {
    let lower = path.trim().replace('/', "\\").to_ascii_lowercase();
    lower == "data.rpf" || lower.ends_with("\\data.rpf")
}

fn record_data_rpf_handle(handle: usize) {
    if handle == 0 {
        return;
    }
    if let Ok(mut list) = handles_lock().lock()
        && !list.contains(&handle)
    {
        list.push(handle);
    }
}

fn is_data_rpf_handle(handle: usize) -> bool {
    if handle == 0 {
        return false;
    }
    handles_lock()
        .lock()
        .is_ok_and(|list| list.contains(&handle))
}

/// Installs the `DStorageGetFactory` IAT hook for `gfxfontlib_efigs` Arabic font injection.
pub unsafe fn install(image_base: usize, font_pack: LarFontPack) -> Result<(), String> {
    let expected = font_pack.chunks.len();
    let _ = FONT_PACK.set(font_pack);

    let iat_slot = image_base + DSTORAGE_GET_FACTORY_IAT_RVA;
    // SAFETY: IAT slot is inside mapped title image.
    let orig = unsafe { *(iat_slot as *const usize) };
    if orig == 0 {
        return Err(format!(
            "DStorageGetFactory IAT slot at {iat_slot:#x} is null (not bound yet)"
        ));
    }
    ORIG_GET_FACTORY.store(orig, Ordering::Release);
    // SAFETY: replacing IAT entry with our detour.
    unsafe {
        write_protected_usize(iat_slot, hk_dstorage_get_factory as *const () as usize)?;
    }
    mod_log!(
        "dstorage: hooked DStorageGetFactory IAT at {iat_slot:#x} (orig={orig:#x}, expected_font_chunks={expected})"
    );
    Ok(())
}

unsafe extern "system" fn hk_dstorage_get_factory(
    iid: *const c_void,
    out: *mut *mut c_void,
) -> i32 {
    let orig_addr = ORIG_GET_FACTORY.load(Ordering::Acquire);
    let orig_fn: DStorageGetFactoryFn = unsafe { std::mem::transmute(orig_addr) };
    let hr = unsafe { orig_fn(iid, out) };
    if hr >= 0 && !out.is_null() {
        let factory = unsafe { *out };
        if !factory.is_null() && !FACTORY_HOOKED.swap(true, Ordering::AcqRel) {
            unsafe {
                hook_factory_vtable(factory);
            }
        }
    }
    hr
}

unsafe fn hook_factory_vtable(factory: *mut c_void) {
    // COM object: first qword points to vtable array of function pointers.
    let vtable = unsafe { *(factory as *const *mut usize) };
    if vtable.is_null() {
        mod_log!("dstorage: factory vtable is null");
        return;
    }
    let open_slot = unsafe { vtable.add(FACTORY_VTABLE_OPEN_FILE) } as usize;
    let queue_slot = unsafe { vtable.add(FACTORY_VTABLE_CREATE_QUEUE) } as usize;

    match unsafe { write_protected_usize(open_slot, hk_open_file as *const () as usize) } {
        Ok(orig) => {
            ORIG_OPEN_FILE.store(orig, Ordering::Release);
            mod_log!("dstorage: hooked IDStorageFactoryX::OpenFile (orig={orig:#x})");
        }
        Err(e) => mod_log!("dstorage: failed hooking OpenFile: {e}"),
    }

    match unsafe { write_protected_usize(queue_slot, hk_create_queue as *const () as usize) } {
        Ok(orig) => {
            ORIG_CREATE_QUEUE.store(orig, Ordering::Release);
            mod_log!("dstorage: hooked IDStorageFactoryX::CreateQueue (orig={orig:#x})");
        }
        Err(e) => mod_log!("dstorage: failed hooking CreateQueue: {e}"),
    }
}

unsafe extern "system" fn hk_open_file(
    this: *mut c_void,
    path: *const u16,
    iid: *const c_void,
    out: *mut *mut c_void,
) -> i32 {
    let orig_addr = ORIG_OPEN_FILE.load(Ordering::Acquire);
    let orig_fn: OpenFileFn = unsafe { std::mem::transmute(orig_addr) };
    let hr = unsafe { orig_fn(this, path, iid, out) };
    if hr >= 0 && !path.is_null() && !out.is_null() {
        let file_obj = unsafe { *out };
        let path_str = unsafe { utf16_ptr_to_string(path, 512) };
        if is_data_rpf_path(&path_str) {
            record_data_rpf_handle(file_obj as usize);
            mod_log!(
                "dstorage: tracking data.rpf handle={:#x} (path={})",
                file_obj as usize,
                path_str
            );
        }
    }
    hr
}

unsafe extern "system" fn hk_create_queue(
    this: *mut c_void,
    desc: *const c_void,
    iid: *const c_void,
    out: *mut *mut c_void,
) -> i32 {
    let orig_addr = ORIG_CREATE_QUEUE.load(Ordering::Acquire);
    let orig_fn: CreateQueueFn = unsafe { std::mem::transmute(orig_addr) };
    let hr = unsafe { orig_fn(this, desc, iid, out) };
    if hr >= 0 && !out.is_null() {
        let queue = unsafe { *out };
        if !queue.is_null() && !QUEUE_HOOKED.swap(true, Ordering::AcqRel) {
            unsafe {
                hook_queue_vtable(queue);
            }
        }
    }
    hr
}

unsafe fn hook_queue_vtable(queue: *mut c_void) {
    let vtable = unsafe { *(queue as *const *mut usize) };
    if vtable.is_null() {
        mod_log!("dstorage: queue vtable is null");
        return;
    }
    let enq_slot = unsafe { vtable.add(QUEUE_VTABLE_ENQUEUE_REQUEST) } as usize;
    match unsafe { write_protected_usize(enq_slot, hk_enqueue_request as *const () as usize) } {
        Ok(orig) => {
            ORIG_ENQUEUE_REQUEST.store(orig, Ordering::Release);
            mod_log!("dstorage: hooked IDStorageQueueX::EnqueueRequest (orig={orig:#x})");
        }
        Err(e) => mod_log!("dstorage: failed hooking EnqueueRequest: {e}"),
    }
}

/// Core pure helper: if `req` targets one of our `LAF1` font chunks in `data.rpf`,
/// returns a rewritten uncompressed `MEMORY_SOURCE` request pointing to the patched bytes.
pub fn maybe_rewrite_font_request(
    req: &DStorageRequest,
    is_data_rpf: bool,
    font_pack: &LarFontPack,
) -> Option<DStorageRequest> {
    if !is_data_rpf {
        return None;
    }
    if (req.options & (OPT_PAGE_DESTINATION | OPT_MEMORY_SOURCE)) != 0 {
        return None;
    }
    let chunk = font_pack.chunk_for_offset(req.offset, req.destination_size as usize)?;
    let mut patched = *req;
    patched.options = (req.options & !(OPT_ZLIB | OPT_BCPACK)) | OPT_MEMORY_SOURCE;
    patched.source = chunk.as_ptr().cast();
    patched.offset = 0;
    patched.source_size = chunk.len() as u32;
    patched.intermediate_size = 0;
    Some(patched)
}

unsafe extern "system" fn hk_enqueue_request(this: *mut c_void, request: *const DStorageRequest) {
    let orig_addr = ORIG_ENQUEUE_REQUEST.load(Ordering::Acquire);
    let orig_fn: EnqueueRequestFn = unsafe { std::mem::transmute(orig_addr) };

    if !request.is_null()
        && let Some(fp) = FONT_PACK.get()
    {
        let req = unsafe { *request };
        // Ultra-fast pre-filter: avoids touching the mutex for 99.9999% of requests.
        if (req.options & (OPT_PAGE_DESTINATION | OPT_MEMORY_SOURCE)) == 0
            && req.offset >= fp.min_rpf_offset
            && req.offset <= fp.max_rpf_offset
            && is_data_rpf_handle(req.source as usize)
            && let Some(patched) = maybe_rewrite_font_request(&req, true, fp)
        {
            let count = FONT_CHUNKS_PATCHED.fetch_add(1, Ordering::Relaxed) + 1;
            let bytes = FONT_BYTES_PATCHED.fetch_add(patched.source_size as u64, Ordering::Relaxed)
                + patched.source_size as u64;
            let expected = fp.chunks.len() as u64;
            if count == 1 || count == expected {
                mod_log!(
                    "dstorage: patched gfxfontlib_efigs Arabic font chunk {count}/{expected} (rpf_off={:#x}, total_bytes={bytes})",
                    req.offset
                );
            }
            unsafe { orig_fn(this, &patched) };
            return;
        }
    }

    unsafe { orig_fn(this, request) };
}
