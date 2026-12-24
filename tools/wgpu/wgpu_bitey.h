#ifndef WGPU_BITEY_H_
#define WGPU_BITEY_H_

#include "wgpu.h"

typedef enum WGPUBiteyFeature {
    WGPUBiteyFeature_MeshShader = 0x00040001,
    WGPUBiteyFeature_RayHitVertexReturn = 0x00040002,
    WGPUBiteyFeature_PassthroughShaders = 0x00040003,
    WGPUBiteyFeature_Force32 = 0x7FFFFFFF
} WGPUBiteyFeature;

typedef enum WGPUBiteyTextureFormat {
    WGPUBiteyTextureFormat_R64Uint = 0x00040001,
    WGPUBiteyTextureFormat_Force32 = 0x7FFFFFFF
} WGPUBiteyTextureFormat;

typedef enum WGPUBiteySlotKind {
    WGPUBiteySlotKind_Scene = 0x00000001,
    WGPUBiteySlotKind_SceneWithVertices = 0x00000002,
    WGPUBiteySlotKind_AtomicTexture = 0x00000003,
    WGPUBiteySlotKind_Force32 = 0x7FFFFFFF
} WGPUBiteySlotKind;

typedef enum WGPUBiteyColorSpace {
    WGPUBiteyColorSpace_Auto = 0x00000000,
    WGPUBiteyColorSpace_Standard = 0x00000001,
    WGPUBiteyColorSpace_ExtendedLinear = 0x00000002,
    WGPUBiteyColorSpace_Pq = 0x00000003,
    WGPUBiteyColorSpace_ExtendedSrgb = 0x00000004,
    WGPUBiteyColorSpace_ExtendedDisplayP3 = 0x00000005,
    WGPUBiteyColorSpace_Force32 = 0x7FFFFFFF
} WGPUBiteyColorSpace;

typedef WGPUFlags WGPUBiteyBuild;
static const WGPUBiteyBuild WGPUBiteyBuild_None = 0x00000000;
static const WGPUBiteyBuild WGPUBiteyBuild_Updates = 0x00000001;
static const WGPUBiteyBuild WGPUBiteyBuild_Compact = 0x00000002;
static const WGPUBiteyBuild WGPUBiteyBuild_Quick = 0x00000004;
static const WGPUBiteyBuild WGPUBiteyBuild_Vertices = 0x00000008;

typedef struct WGPUBiteyRayMeshImpl *WGPUBiteyRayMesh;
typedef struct WGPUBiteySceneImpl *WGPUBiteyScene;
typedef struct WGPUBiteyWorkImpl *WGPUBiteyWork;

typedef struct WGPUBiteyLimits {
    uint32_t maxRayMeshParts;
    uint32_t maxRayMeshPrimitives;
    uint32_t maxSceneInstances;
    uint32_t maxScenesPerShaderStage;
    uint32_t maxMeshOutputVertices;
    uint32_t maxMeshOutputPrimitives;
    uint32_t maxMeshInvocationsPerWorkgroup;
    uint32_t maxTaskPayloadSize;
    uint32_t maxTaskMeshWorkgroupsPerDimension;
    uint32_t maxTaskMeshWorkgroups;
} WGPUBiteyLimits;

typedef struct WGPUBiteySlot {
    uint32_t binding;
    WGPUBiteySlotKind kind;
    WGPUShaderStage visibility;
    WGPUTextureFormat format;
} WGPUBiteySlot;

typedef struct WGPUBiteySceneEntry {
    uint32_t binding;
    WGPUBiteyScene scene;
} WGPUBiteySceneEntry;

typedef struct WGPUBiteyRayPart {
    uint32_t vertexCount;
    uint32_t indexCount;
    WGPUBool opaque;
} WGPUBiteyRayPart;

typedef struct WGPUBiteyRayMeshDescriptor {
    WGPUStringView label;
    WGPUBiteyBuild flags;
    size_t partCount;
    WGPUBiteyRayPart const *parts;
} WGPUBiteyRayMeshDescriptor;

typedef struct WGPUBiteySceneDescriptor {
    WGPUStringView label;
    WGPUBiteyBuild flags;
    uint32_t maxInstances;
} WGPUBiteySceneDescriptor;

typedef struct WGPUBiteyRayGeometry {
    WGPUBuffer vertices;
    uint64_t vertexStride;
    WGPUBuffer indices;
    uint32_t firstVertex;
    uint32_t firstIndex;
} WGPUBiteyRayGeometry;

typedef struct WGPUBiteyRayInstance {
    WGPUBiteyRayMesh mesh;
    float transform[12];
    uint32_t custom;
    uint32_t mask;
} WGPUBiteyRayInstance;

#ifdef __cplusplus
extern "C" {
#endif

void wgpuBiteyAdapterGetLimits(WGPUAdapter adapter, WGPUBiteyLimits *limits);
uint32_t wgpuBiteyAdapterGetFormatFlags(WGPUAdapter adapter, WGPUTextureFormat format);

uint32_t wgpuBiteySurfaceGetColorSpaces(WGPUSurface surface, WGPUAdapter adapter);
void wgpuBiteySurfaceSetColorSpace(WGPUSurface surface, WGPUBiteyColorSpace space);

WGPUBindGroupLayout wgpuBiteyDeviceCreateBindGroupLayout(WGPUDevice device, WGPUBindGroupLayoutDescriptor const *descriptor, size_t slotCount, WGPUBiteySlot const *slots);
WGPUBindGroup wgpuBiteyDeviceCreateBindGroup(WGPUDevice device, WGPUBindGroupDescriptor const *descriptor, size_t sceneCount, WGPUBiteySceneEntry const *scenes);

WGPUBiteyRayMesh wgpuBiteyDeviceCreateRayMesh(WGPUDevice device, WGPUBiteyRayMeshDescriptor const *descriptor);
void wgpuBiteyRayMeshRelease(WGPUBiteyRayMesh mesh);
void wgpuBiteyRayMeshPrepareCompact(WGPUBiteyRayMesh mesh);
WGPUBool wgpuBiteyRayMeshCompact(WGPUBiteyRayMesh mesh, WGPUQueue queue);

WGPUBiteyScene wgpuBiteyDeviceCreateScene(WGPUDevice device, WGPUBiteySceneDescriptor const *descriptor);
void wgpuBiteySceneRelease(WGPUBiteyScene scene);

void wgpuBiteyCommandEncoderBuildRayMesh(WGPUCommandEncoder encoder, WGPUBiteyRayMesh mesh, size_t geometryCount, WGPUBiteyRayGeometry const *geometries);
void wgpuBiteyCommandEncoderBuildScene(WGPUCommandEncoder encoder, WGPUBiteyScene scene, size_t instanceCount, WGPUBiteyRayInstance const *instances);

WGPURenderPipeline wgpuBiteyDeviceCreateMeshPipeline(WGPUDevice device, WGPURenderPipelineDescriptor const *descriptor, WGPUStringView taskEntryPoint);
void wgpuBiteyRenderPassEncoderDrawMeshTasks(WGPURenderPassEncoder encoder, uint32_t x, uint32_t y, uint32_t z);
void wgpuBiteyRenderPassEncoderDrawMeshTasksIndirect(WGPURenderPassEncoder encoder, WGPUBuffer buffer, uint64_t offset, uint32_t count);
void wgpuBiteyRenderPassEncoderDrawMeshTasksIndirectCount(WGPURenderPassEncoder encoder, WGPUBuffer buffer, uint64_t offset, WGPUBuffer countBuffer, uint64_t countOffset, uint32_t maxCount);

WGPUBiteyWork wgpuBiteyDeviceBeginRenderPipeline(WGPUDevice device, WGPURenderPipelineDescriptor const *descriptor, WGPUBool later);
WGPUBiteyWork wgpuBiteyDeviceBeginComputePipeline(WGPUDevice device, WGPUComputePipelineDescriptor const *descriptor, WGPUBool later);
WGPUBool wgpuBiteyWorkIsDone(WGPUBiteyWork work);
WGPURenderPipeline wgpuBiteyWorkTakeRenderPipeline(WGPUBiteyWork work);
WGPUComputePipeline wgpuBiteyWorkTakeComputePipeline(WGPUBiteyWork work);
void wgpuBiteyWorkRelease(WGPUBiteyWork work);
void wgpuBiteyWaitForWork(void);

#ifdef __cplusplus
}
#endif

#endif
