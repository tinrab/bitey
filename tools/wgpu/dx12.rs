use windows::Win32::Graphics::Dxgi::{self, Common::DXGI_COLOR_SPACE_TYPE};

pub const STANDARD: u32 = 1;
pub const LINEAR: u32 = 2;
pub const PQ: u32 = 3;

fn space(id: u32, format: wgt::TextureFormat) -> DXGI_COLOR_SPACE_TYPE {
    match id {
        LINEAR => Dxgi::Common::DXGI_COLOR_SPACE_RGB_FULL_G10_NONE_P709,
        PQ => Dxgi::Common::DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020,
        STANDARD => Dxgi::Common::DXGI_COLOR_SPACE_RGB_FULL_G22_NONE_P709,
        _ if format == wgt::TextureFormat::Rgba16Float => Dxgi::Common::DXGI_COLOR_SPACE_RGB_FULL_G10_NONE_P709,
        _ => Dxgi::Common::DXGI_COLOR_SPACE_RGB_FULL_G22_NONE_P709,
    }
}

impl super::Surface {
    pub fn set_bitey_space(&self, id: u32) {
        self.bitey_space.store(id, core::sync::atomic::Ordering::Relaxed);
    }

    pub fn bitey_spaces(&self, _adapter: &super::Adapter) -> u32 {
        1 << STANDARD | 1 << LINEAR | 1 << PQ
    }

    pub(super) fn wear_bitey_space(&self, chain: &Dxgi::IDXGISwapChain3, format: wgt::TextureFormat) {
        let id = self.bitey_space.load(core::sync::atomic::Ordering::Relaxed);
        if let Err(err) = unsafe { chain.SetColorSpace1(space(id, format)) } {
            log::error!("the swapchain refused color space {id}: {err}");
        }
    }
}
