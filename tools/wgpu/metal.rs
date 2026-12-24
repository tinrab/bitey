use core::{ffi::c_void, ptr};

use objc2::{msg_send, Encoding, RefEncode};
use objc2_foundation::NSString;
use objc2_quartz_core::CAMetalLayer;

pub const LINEAR: u32 = 2;

#[repr(C)]
struct ColorSpace {
    _opaque: [u8; 0],
}

unsafe impl RefEncode for ColorSpace {
    const ENCODING_REF: Encoding = Encoding::Pointer(&Encoding::Struct("CGColorSpace", &[]));
}

#[link(name = "CoreGraphics", kind = "framework")]
extern "C" {
    fn CGColorSpaceCreateWithName(name: *const c_void) -> *mut ColorSpace;
    fn CGColorSpaceRelease(space: *mut ColorSpace);
}

const NAMES: [&str; 6] = [
    "",
    "kCGColorSpaceSRGB",
    "kCGColorSpaceExtendedLinearSRGB",
    "kCGColorSpaceITUR_2100_PQ",
    "kCGColorSpaceExtendedSRGB",
    "kCGColorSpaceExtendedDisplayP3",
];

fn space(id: u32) -> *mut ColorSpace {
    let name = NAMES.get(id as usize).copied().unwrap_or("");
    if name.is_empty() {
        return ptr::null_mut();
    }
    let name = NSString::from_str(name);
    unsafe { CGColorSpaceCreateWithName(ptr::from_ref(&*name).cast()) }
}

impl super::Surface {
    pub fn set_bitey_space(&self, id: u32) {
        self.bitey_space.store(id, core::sync::atomic::Ordering::Relaxed);
    }

    pub fn bitey_spaces(&self, _adapter: &super::Adapter) -> u32 {
        let mut out = 0;
        for id in 1..NAMES.len() as u32 {
            let made = space(id);
            if !made.is_null() {
                out |= 1 << id;
                unsafe { CGColorSpaceRelease(made) };
            }
        }
        out
    }

    pub(super) fn wear_bitey_space(&self, layer: &CAMetalLayer, format: wgt::TextureFormat) -> bool {
        let id = self.bitey_space.load(core::sync::atomic::Ordering::Relaxed);
        let made = space(id);
        let _: () = unsafe { msg_send![layer, setColorspace: made] };
        if !made.is_null() {
            unsafe { CGColorSpaceRelease(made) };
        }
        id >= LINEAR || (id == 0 && format == wgt::TextureFormat::Rgba16Float)
    }
}
