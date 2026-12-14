#![allow(non_snake_case, non_camel_case_types, dead_code)]

use std::ffi::c_void;

pub const DLL_PROCESS_ATTACH: u32 = 1;
pub const DLL_PROCESS_DETACH: u32 = 0;

pub const MEM_COMMIT: u32 = 0x1000;
pub const MEM_RESERVE: u32 = 0x2000;
pub const MEM_RELEASE: u32 = 0x8000;

pub const PAGE_READWRITE: u32 = 0x04;
pub const PAGE_EXECUTE_READ: u32 = 0x20;
pub const PAGE_EXECUTE_READWRITE: u32 = 0x40;

pub const LDR_DLL_NOTIFICATION_REASON_LOADED: u32 = 1;

#[repr(C)]
pub struct UNICODE_STRING {
    pub Length: u16,
    pub MaximumLength: u16,
    pub Buffer: *const u16,
}

#[repr(C)]
pub struct LDR_DLL_LOADED_NOTIFICATION_DATA {
    pub Flags: u32,
    pub FullDllName: *const UNICODE_STRING,
    pub BaseDllName: *const UNICODE_STRING,
    pub DllBase: *mut c_void,
    pub SizeOfImage: u32,
}

pub type LdrDllNotificationCallback = unsafe extern "system" fn(
    reason: u32,
    data: *const LDR_DLL_LOADED_NOTIFICATION_DATA,
    context: *mut c_void,
);

pub type LdrRegisterDllNotificationFn = unsafe extern "system" fn(
    flags: u32,
    callback: LdrDllNotificationCallback,
    context: *mut c_void,
    cookie: *mut *mut c_void,
) -> i32;

pub type GetUserDefaultLocaleNameFn = unsafe extern "system" fn(out: *mut u16, cap: i32) -> i32;

#[link(name = "kernel32")]
unsafe extern "system" {
    pub fn DisableThreadLibraryCalls(hLibModule: *mut c_void) -> i32;
    pub fn GetModuleFileNameW(hModule: *mut c_void, lpFilename: *mut u16, nSize: u32) -> u32;
    pub fn GetModuleHandleW(lpModuleName: *const u16) -> *mut c_void;
    pub fn GetProcAddress(hModule: *mut c_void, lpProcName: *const u8) -> *mut c_void;
    pub fn GetCurrentProcess() -> *mut c_void;
    pub fn VirtualAlloc(
        lpAddress: *const c_void,
        dwSize: usize,
        flAllocationType: u32,
        flProtect: u32,
    ) -> *mut c_void;
    pub fn VirtualFree(lpAddress: *mut c_void, dwSize: usize, dwFreeType: u32) -> i32;
    pub fn VirtualProtect(
        lpAddress: *const c_void,
        dwSize: usize,
        flNewProtect: u32,
        lpflOldProtect: *mut u32,
    ) -> i32;
    pub fn FlushInstructionCache(
        hProcess: *mut c_void,
        lpBaseAddress: *const c_void,
        dwSize: usize,
    ) -> i32;
}

pub unsafe fn write_protected_bytes(addr: usize, bytes: &[u8]) -> Result<(), String> {
    let mut old = 0u32;
    // SAFETY: caller ensures `addr..addr+bytes.len()` is mapped.
    unsafe {
        if VirtualProtect(
            addr as *const c_void,
            bytes.len(),
            PAGE_EXECUTE_READWRITE,
            &mut old,
        ) == 0
        {
            return Err(format!("VirtualProtect RWX failed at {addr:#x}"));
        }
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), addr as *mut u8, bytes.len());
        VirtualProtect(addr as *const c_void, bytes.len(), old, &mut old);
        FlushInstructionCache(GetCurrentProcess(), addr as *const c_void, bytes.len());
    }
    Ok(())
}

pub unsafe fn write_protected_usize(addr: usize, value: usize) -> Result<usize, String> {
    let mut old = 0u32;
    // SAFETY: caller ensures `addr` is a mapped pointer-aligned slot (e.g. IAT or vtable).
    unsafe {
        let prev = *(addr as *const usize);
        if VirtualProtect(
            addr as *const c_void,
            std::mem::size_of::<usize>(),
            PAGE_READWRITE,
            &mut old,
        ) == 0
        {
            return Err(format!("VirtualProtect RW failed at {addr:#x}"));
        }
        *(addr as *mut usize) = value;
        VirtualProtect(
            addr as *const c_void,
            std::mem::size_of::<usize>(),
            old,
            &mut old,
        );
        Ok(prev)
    }
}

pub unsafe fn utf16_ptr_to_string(ptr: *const u16, max_units: usize) -> String {
    if ptr.is_null() {
        return String::new();
    }
    // SAFETY: bounded scan until NUL or `max_units`.
    unsafe {
        let mut len = 0usize;
        while len < max_units && *ptr.add(len) != 0 {
            len += 1;
        }
        String::from_utf16_lossy(std::slice::from_raw_parts(ptr, len))
    }
}

pub fn module_path_from_handle(hinst: *mut c_void) -> Option<(std::path::PathBuf, String)> {
    let mut buf = [0u16; 1024];
    // SAFETY: valid writable buffer for `GetModuleFileNameW`.
    let n = unsafe { GetModuleFileNameW(hinst, buf.as_mut_ptr(), buf.len() as u32) } as usize;
    if n == 0 || n >= buf.len() {
        return None;
    }
    let full = String::from_utf16_lossy(&buf[..n]);
    let p = std::path::Path::new(&full);
    let dir = p.parent()?.to_path_buf();
    let stem = p.file_stem()?.to_string_lossy().into_owned();
    Some((dir, stem))
}
