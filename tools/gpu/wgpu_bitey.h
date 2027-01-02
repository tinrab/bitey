#ifndef WGPU_BITEY_H_
#define WGPU_BITEY_H_

#include "bgpu_atomic.h"
#include "bgpu_format.h"
#include "bgpu_mesh.h"
#include "bgpu_options.h"
#include "bgpu_rays.h"
#include "bgpu_spirv.h"
#include "bgpu_surface.h"
#include "wgpu.h"

typedef enum WGPUBiteyMissing {
    WGPUBiteyMissing_Nothing = 0x00000000,
    WGPUBiteyMissing_Backend = 0x00000001,
    WGPUBiteyMissing_Library = 0x00000002,
    WGPUBiteyMissing_Vendor = 0x00000003,
    WGPUBiteyMissing_NewerCard = 0x00000004,
    WGPUBiteyMissing_NewerDriver = 0x00000005,
    WGPUBiteyMissing_Permission = 0x00000006,
    WGPUBiteyMissing_Force32 = 0x7FFFFFFF
} WGPUBiteyMissing;

typedef enum WGPUBiteyModelKind {
    WGPUBiteyModelKind_Upscaler = 0x00000000,
    WGPUBiteyModelKind_RayUpscaler = 0x00000001,
    WGPUBiteyModelKind_Generator = 0x00000002,
    WGPUBiteyModelKind_Force32 = 0x7FFFFFFF
} WGPUBiteyModelKind;

typedef enum WGPUBiteyPart {
    WGPUBiteyPart_Color = 0x00000001,
    WGPUBiteyPart_Depth = 0x00000002,
    WGPUBiteyPart_Motion = 0x00000003,
    WGPUBiteyPart_Output = 0x00000004,
    WGPUBiteyPart_Exposure = 0x00000005,
    WGPUBiteyPart_Mask = 0x00000006,
    WGPUBiteyPart_Diffuse = 0x00000007,
    WGPUBiteyPart_Specular = 0x00000008,
    WGPUBiteyPart_Normals = 0x00000009,
    WGPUBiteyPart_Distance = 0x0000000A,
    WGPUBiteyPart_Scene = 0x0000000B,
    WGPUBiteyPart_Force32 = 0x7FFFFFFF
} WGPUBiteyPart;

typedef struct WGPUBiteyDlssImpl *WGPUBiteyDlss;
typedef struct WGPUBiteyModelImpl *WGPUBiteyModel;
typedef struct WGPUBiteyPresenterImpl *WGPUBiteyPresenter;

typedef struct WGPUBiteyDlssDescriptor {
    WGPUStringView project;
    WGPUStringView version;
    WGPUStringView folder;
    WGPUStringView notes;
} WGPUBiteyDlssDescriptor;

typedef struct WGPUBiteyModels {
    WGPUBiteyMissing upscaler;
    WGPUBiteyMissing rayUpscaler;
    WGPUBiteyMissing generator;
    uint32_t upscalerCode;
    uint32_t rayUpscalerCode;
    uint32_t generatorCode;
    uint32_t mostGenerated;
} WGPUBiteyModels;

typedef struct WGPUBiteyModelSize {
    uint32_t width;
    uint32_t height;
    uint32_t leastWidth;
    uint32_t leastHeight;
    uint32_t mostWidth;
    uint32_t mostHeight;
} WGPUBiteyModelSize;

typedef struct WGPUBiteyModelDescriptor {
    WGPUStringView label;
    WGPUBiteyModelKind kind;
    uint32_t mode;
    uint32_t width;
    uint32_t height;
    uint32_t outputWidth;
    uint32_t outputHeight;
    WGPUTextureFormat outputFormat;
    WGPUBool ownExposure;
} WGPUBiteyModelDescriptor;

typedef struct WGPUBiteyPicture {
    WGPUBiteyPart part;
    WGPUTexture texture;
    WGPUTextureView view;
} WGPUBiteyPicture;

typedef struct WGPUBiteyUpscale {
    uint32_t width;
    uint32_t height;
    float jitter[2];
    float motionScale[2];
    float milliseconds;
    WGPUBool reset;
    float view[16];
    float projection[16];
} WGPUBiteyUpscale;

typedef struct WGPUBiteyGeneration {
    uint64_t frame;
    uint32_t count;
    uint32_t index;
    uint32_t width;
    uint32_t height;
    uint32_t innerWidth;
    uint32_t innerHeight;
    float motionScale[2];
    float viewToClip[16];
    float clipToView[16];
    float clipToLast[16];
    float lastToClip[16];
    float place[3];
    float up[3];
    float right[3];
    float ahead[3];
    float nearPlane;
    float farPlane;
    float angle;
    float aspect;
    WGPUBool reset;
    WGPUBool orthographic;
} WGPUBiteyGeneration;

typedef enum WGPUBiteyShown {
    WGPUBiteyShown_Good = 0,
    WGPUBiteyShown_Timeout = 1,
    WGPUBiteyShown_Outdated = 2,
    WGPUBiteyShown_Lost = 3,
    WGPUBiteyShown_Force32 = 0x7FFFFFFF
} WGPUBiteyShown;

typedef struct WGPUBiteyPresenterDescriptor {
    WGPUSurface surface;
    WGPUTextureFormat format;
    WGPUPresentMode presentMode;
    WGPUCompositeAlphaMode alphaMode;
    uint32_t width;
    uint32_t height;
    uint32_t images;
} WGPUBiteyPresenterDescriptor;

#ifdef __cplusplus
extern "C" {
#endif

WGPUBiteyDlss wgpuBiteyOpenDlss(WGPUBiteyDlssDescriptor const *descriptor);
void wgpuBiteyDlssRelease(WGPUBiteyDlss dlss);
WGPUFuture wgpuBiteyDlssRequestDevice(WGPUBiteyDlss dlss, WGPUAdapter adapter, WGPUDeviceDescriptor const *descriptor, size_t optionCount, BGPUDeviceOption const *options, WGPURequestDeviceCallbackInfo callbackInfo);
void wgpuBiteyDlssStart(WGPUBiteyDlss dlss, WGPUDevice device, WGPUBiteyModels *models);
void wgpuBiteyDlssStop(WGPUBiteyDlss dlss);
WGPUBool wgpuBiteyDlssGetModelSize(WGPUBiteyDlss dlss, WGPUBiteyModelKind kind, uint32_t mode, uint32_t width, uint32_t height, WGPUBiteyModelSize *size);
uint64_t wgpuBiteyDlssGetModelBytes(WGPUBiteyDlss dlss);

WGPUBiteyModel wgpuBiteyDlssCreateModel(WGPUBiteyDlss dlss, WGPUBiteyModelDescriptor const *descriptor);
void wgpuBiteyModelRelease(WGPUBiteyModel model);
WGPUCommandBuffer wgpuBiteyModelUpscale(WGPUBiteyModel model, WGPUCommandEncoder before, WGPUBiteyUpscale const *upscale, size_t pictureCount, WGPUBiteyPicture const *pictures);
WGPUCommandBuffer wgpuBiteyModelGenerate(WGPUBiteyModel model, WGPUCommandEncoder before, WGPUBiteyGeneration const *generation, size_t pictureCount, WGPUBiteyPicture const *pictures);

WGPUBiteyPresenter wgpuBiteyDlssCreatePresenter(WGPUBiteyDlss dlss, WGPUBiteyPresenterDescriptor const *descriptor);
void wgpuBiteyPresenterRelease(WGPUBiteyPresenter presenter);
uint64_t wgpuBiteyPresenterMark(WGPUBiteyPresenter presenter, WGPUCommandEncoder encoder, size_t textureCount, WGPUTexture const *textures);
WGPUBiteyShown wgpuBiteyPresenterWait(WGPUBiteyPresenter presenter, uint64_t mark, uint64_t nanoseconds);
WGPUBiteyShown wgpuBiteyPresenterPrepare(WGPUBiteyPresenter presenter, WGPUTexture texture, uint64_t mark, uint64_t nanoseconds);
WGPUBiteyShown wgpuBiteyPresenterPresent(WGPUBiteyPresenter presenter);
WGPUBiteyShown wgpuBiteyPresenterSettle(WGPUBiteyPresenter presenter, uint64_t nanoseconds);

#ifdef __cplusplus
}
#endif

#endif
