use ash::vk;

pub const AUTO: u32 = 0;
pub const STANDARD: u32 = 1;
pub const LINEAR: u32 = 2;
pub const PQ: u32 = 3;
pub const EXTENDED_SRGB: u32 = 4;
pub const EXTENDED_P3: u32 = 5;

pub fn space(id: u32, format: wgt::TextureFormat) -> vk::ColorSpaceKHR {
    match id {
        STANDARD => vk::ColorSpaceKHR::SRGB_NONLINEAR,
        LINEAR => vk::ColorSpaceKHR::EXTENDED_SRGB_LINEAR_EXT,
        PQ => vk::ColorSpaceKHR::HDR10_ST2084_EXT,
        EXTENDED_SRGB => vk::ColorSpaceKHR::EXTENDED_SRGB_NONLINEAR_EXT,
        EXTENDED_P3 => vk::ColorSpaceKHR::DISPLAY_P3_NONLINEAR_EXT,
        _ if format == wgt::TextureFormat::Rgba16Float => vk::ColorSpaceKHR::EXTENDED_SRGB_LINEAR_EXT,
        _ => vk::ColorSpaceKHR::SRGB_NONLINEAR,
    }
}

pub fn format(id: u32, offer: vk::SurfaceFormatKHR) -> Option<wgt::TextureFormat> {
    if id == AUTO || id == STANDARD || id == LINEAR {
        let format = super::conv::map_vk_surface_formats(offer)?;
        return (id == AUTO || space(id, format) == offer.color_space).then_some(format);
    }
    if offer.color_space != space(id, wgt::TextureFormat::Rgba16Float) {
        return None;
    }
    match offer.format {
        vk::Format::R16G16B16A16_SFLOAT => Some(wgt::TextureFormat::Rgba16Float),
        vk::Format::A2B10G10R10_UNORM_PACK32 if id == PQ => Some(wgt::TextureFormat::Rgb10a2Unorm),
        _ => None,
    }
}

pub fn spaces(offers: Result<alloc::vec::Vec<vk::SurfaceFormatKHR>, vk::Result>) -> u32 {
    let offers = offers.unwrap_or_default();
    (STANDARD..=EXTENDED_P3)
        .filter(|id| offers.iter().any(|offer| format(*id, *offer).is_some()))
        .fold(0, |all, id| all | 1 << id)
}

impl super::Surface {
    fn native(&self) -> Option<&super::swapchain::NativeSurface> {
        self.inner.as_any().downcast_ref()
    }

    pub fn set_bitey_space(&self, id: u32) {
        if let Some(native) = self.native() {
            native.bitey_space.store(id, core::sync::atomic::Ordering::Relaxed);
        }
    }

    pub fn bitey_spaces(&self, adapter: &super::Adapter) -> u32 {
        self.native().map_or(0, |native| native.bitey_spaces(adapter))
    }
}
