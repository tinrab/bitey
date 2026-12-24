use std::{
    borrow::Cow,
    cell::RefCell,
    collections::VecDeque,
    panic::{catch_unwind, AssertUnwindSafe},
    sync::{Arc, OnceLock},
};

use parking_lot::{Condvar, Mutex};

use crate::{
    conv::{self, from_u64_bits, map_bind_group_entry, map_bind_group_layout_entry, map_primitive_state},
    follow_chain, handle_error, native,
    utils::{make_slice, string_view_into_label},
    Context, ErrorSink, WGPUBindGroupImpl, WGPUBindGroupLayoutImpl, WGPUComputePipelineImpl, WGPUPipelineLayoutImpl,
    WGPURenderPipelineImpl, WGPUShaderModuleImpl,
};
use wgc::{
    binding_model::{BindGroupDescriptor, BindGroupEntry, BindGroupLayoutDescriptor, BindingResource},
    id,
    pipeline::{
        ComputePipelineDescriptor, CreateComputePipelineError, CreateRenderPipelineError, FragmentState, MeshPipelineDescriptor, MeshState,
        ProgrammableStageDescriptor, RenderPipelineDescriptor, TaskState, VertexBufferLayout, VertexState,
    },
    ray_tracing::{BlasBuildEntry, BlasGeometries, BlasTriangleGeometry, TlasInstance, TlasPackage},
};

pub struct WGPUBiteyRayMeshImpl {
    context: Arc<Context>,
    id: Mutex<id::BlasId>,
    parts: Vec<wgt::BlasTriangleGeometrySizeDescriptor>,
    error_sink: ErrorSink,
}

impl Drop for WGPUBiteyRayMeshImpl {
    fn drop(&mut self) {
        if !std::thread::panicking() {
            self.context.blas_drop(*self.id.lock());
        }
    }
}

pub struct WGPUBiteySceneImpl {
    context: Arc<Context>,
    id: id::TlasId,
}

impl Drop for WGPUBiteySceneImpl {
    fn drop(&mut self) {
        if !std::thread::panicking() {
            self.context.tlas_drop(self.id);
        }
    }
}

pub fn feature(value: native::WGPUFeatureName) -> Option<wgt::Features> {
    match value {
        native::WGPUBiteyFeature_MeshShader => Some(wgt::Features::EXPERIMENTAL_MESH_SHADER),
        native::WGPUBiteyFeature_RayHitVertexReturn => Some(wgt::Features::EXPERIMENTAL_RAY_HIT_VERTEX_RETURN),
        native::WGPUBiteyFeature_PassthroughShaders => Some(wgt::Features::PASSTHROUGH_SHADERS),
        _ => None,
    }
}

pub fn texture_format(value: native::WGPUTextureFormat) -> Option<wgt::TextureFormat> {
    match value {
        native::WGPUBiteyTextureFormat_R64Uint => Some(wgt::TextureFormat::R64Uint),
        _ => panic!("unknown texture format {value}"),
    }
}

pub fn device_limits(base: wgt::Limits, adapter: &wgt::Limits) -> wgt::Limits {
    wgt::Limits {
        max_task_mesh_workgroup_total_count: adapter.max_task_mesh_workgroup_total_count,
        max_task_mesh_workgroups_per_dimension: adapter.max_task_mesh_workgroups_per_dimension,
        max_task_invocations_per_workgroup: adapter.max_task_invocations_per_workgroup,
        max_task_invocations_per_dimension: adapter.max_task_invocations_per_dimension,
        max_mesh_invocations_per_workgroup: adapter.max_mesh_invocations_per_workgroup,
        max_mesh_invocations_per_dimension: adapter.max_mesh_invocations_per_dimension,
        max_task_payload_size: adapter.max_task_payload_size,
        max_mesh_output_vertices: adapter.max_mesh_output_vertices,
        max_mesh_output_primitives: adapter.max_mesh_output_primitives,
        max_mesh_output_layers: adapter.max_mesh_output_layers,
        max_mesh_multiview_view_count: adapter.max_mesh_multiview_view_count,
        max_blas_primitive_count: adapter.max_blas_primitive_count,
        max_blas_geometry_count: adapter.max_blas_geometry_count,
        max_tlas_instance_count: adapter.max_tlas_instance_count,
        max_acceleration_structures_per_shader_stage: adapter.max_acceleration_structures_per_shader_stage,
        ..base
    }
}

fn build_flags(flags: native::WGPUBiteyBuild) -> wgt::AccelerationStructureFlags {
    let mut out = wgt::AccelerationStructureFlags::empty();
    out.set(wgt::AccelerationStructureFlags::ALLOW_UPDATE, flags & native::WGPUBiteyBuild_Updates != 0);
    out.set(wgt::AccelerationStructureFlags::ALLOW_COMPACTION, flags & native::WGPUBiteyBuild_Compact != 0);
    let quick = flags & native::WGPUBiteyBuild_Quick != 0;
    out.set(wgt::AccelerationStructureFlags::PREFER_FAST_BUILD, quick);
    out.set(wgt::AccelerationStructureFlags::PREFER_FAST_TRACE, !quick);
    out.set(wgt::AccelerationStructureFlags::ALLOW_RAY_HIT_VERTEX_RETURN, flags & native::WGPUBiteyBuild_Vertices != 0);
    out
}

fn update_mode(flags: native::WGPUBiteyBuild) -> wgt::AccelerationStructureUpdateMode {
    if flags & native::WGPUBiteyBuild_Updates != 0 {
        wgt::AccelerationStructureUpdateMode::PreferUpdate
    } else {
        wgt::AccelerationStructureUpdateMode::Build
    }
}

macro_rules! on_surface {
    ($context:expr, $id:expr, |$surface:ident, $api:ident| $body:expr) => {
        #[cfg(any(windows, target_os = "linux", target_os = "android"))]
        {
            type $api = hal::api::Vulkan;
            if let Some($surface) = $context.surface_as_hal::<$api>($id) {
                $body
            }
        }
        #[cfg(windows)]
        {
            type $api = hal::api::Dx12;
            if let Some($surface) = $context.surface_as_hal::<$api>($id) {
                $body
            }
        }
        #[cfg(target_vendor = "apple")]
        {
            type $api = hal::api::Metal;
            if let Some($surface) = $context.surface_as_hal::<$api>($id) {
                $body
            }
        }
    };
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteySurfaceGetColorSpaces(surface: native::WGPUSurface, adapter: native::WGPUAdapter) -> u32 {
    let surface = surface.as_ref().expect("invalid surface");
    let adapter = adapter.as_ref().expect("invalid adapter");
    let mut out = 0;
    on_surface!(surface.context, surface.id, |raw, Api| {
        if let Some(adapter) = adapter.context.adapter_as_hal::<Api>(adapter.id) {
            out |= raw.bitey_spaces(&adapter);
        }
    });
    out
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteySurfaceSetColorSpace(surface: native::WGPUSurface, space: native::WGPUBiteyColorSpace) {
    let surface = surface.as_ref().expect("invalid surface");
    on_surface!(surface.context, surface.id, |raw, Api| raw.set_bitey_space(space as u32));
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyAdapterGetLimits(adapter: native::WGPUAdapter, limits: Option<&mut native::WGPUBiteyLimits>) {
    let adapter = adapter.as_ref().expect("invalid adapter");
    let all = adapter.context.adapter_limits(adapter.id);
    *limits.expect("invalid limits") = native::WGPUBiteyLimits {
        maxRayMeshParts: all.max_blas_geometry_count,
        maxRayMeshPrimitives: all.max_blas_primitive_count,
        maxSceneInstances: all.max_tlas_instance_count,
        maxScenesPerShaderStage: all.max_acceleration_structures_per_shader_stage,
        maxMeshOutputVertices: all.max_mesh_output_vertices,
        maxMeshOutputPrimitives: all.max_mesh_output_primitives,
        maxMeshInvocationsPerWorkgroup: all.max_mesh_invocations_per_workgroup,
        maxTaskPayloadSize: all.max_task_payload_size,
        maxTaskMeshWorkgroupsPerDimension: all.max_task_mesh_workgroups_per_dimension,
        maxTaskMeshWorkgroups: all.max_task_mesh_workgroup_total_count,
    };
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyAdapterGetFormatFlags(adapter: native::WGPUAdapter, format: native::WGPUTextureFormat) -> u32 {
    let adapter = adapter.as_ref().expect("invalid adapter");
    match conv::map_texture_format(format) {
        Some(format) => adapter.context.adapter_get_texture_format_features(adapter.id, format).flags.bits(),
        None => 0,
    }
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyDeviceCreateBindGroupLayout(
    device: native::WGPUDevice,
    descriptor: Option<&native::WGPUBindGroupLayoutDescriptor>,
    slot_count: usize,
    slots: *const native::WGPUBiteySlot,
) -> native::WGPUBindGroupLayout {
    let device = device.as_ref().expect("invalid device");
    let descriptor = descriptor.expect("invalid descriptor");
    let mut entries = make_slice(descriptor.entries, descriptor.entryCount)
        .iter()
        .map(|entry| {
            follow_chain!(map_bind_group_layout_entry((entry),
                WGPUSType_BindGroupLayoutEntryExtras => native::WGPUBindGroupLayoutEntryExtras)
            )
        })
        .collect::<Vec<_>>();
    for slot in make_slice(slots, slot_count) {
        let ty = match slot.kind {
            native::WGPUBiteySlotKind_Scene => wgt::BindingType::AccelerationStructure { vertex_return: false },
            native::WGPUBiteySlotKind_SceneWithVertices => wgt::BindingType::AccelerationStructure { vertex_return: true },
            native::WGPUBiteySlotKind_AtomicTexture => wgt::BindingType::StorageTexture {
                access: wgt::StorageTextureAccess::Atomic,
                format: conv::map_texture_format(slot.format).expect("invalid format for an atomic texture"),
                view_dimension: wgt::TextureViewDimension::D2,
            },
            _ => panic!("invalid slot kind {}", slot.kind),
        };
        entries.push(wgt::BindGroupLayoutEntry {
            binding: slot.binding,
            visibility: from_u64_bits(slot.visibility).expect("invalid visibility"),
            ty,
            count: None,
        });
    }
    let desc = BindGroupLayoutDescriptor {
        label: string_view_into_label(descriptor.label),
        entries: Cow::Owned(entries),
    };
    let (id, error) = device.context.device_create_bind_group_layout(device.id, &desc, None);
    if let Some(cause) = error {
        handle_error(&device.error_sink, cause, desc.label, "wgpuBiteyDeviceCreateBindGroupLayout");
    }
    Arc::into_raw(Arc::new(WGPUBindGroupLayoutImpl { context: device.context.clone(), id }))
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyDeviceCreateBindGroup(
    device: native::WGPUDevice,
    descriptor: Option<&native::WGPUBindGroupDescriptor>,
    scene_count: usize,
    scenes: *const native::WGPUBiteySceneEntry,
) -> native::WGPUBindGroup {
    let device = device.as_ref().expect("invalid device");
    let descriptor = descriptor.expect("invalid descriptor");
    let mut entries = make_slice(descriptor.entries, descriptor.entryCount)
        .iter()
        .map(|entry| {
            follow_chain!(map_bind_group_entry((entry),
                WGPUSType_BindGroupEntryExtras => native::WGPUBindGroupEntryExtras)
            )
        })
        .collect::<Vec<_>>();
    for entry in make_slice(scenes, scene_count) {
        entries.push(BindGroupEntry {
            binding: entry.binding,
            resource: BindingResource::AccelerationStructure(entry.scene.as_ref().expect("invalid scene").id),
        });
    }
    let desc = BindGroupDescriptor {
        label: string_view_into_label(descriptor.label),
        layout: descriptor.layout.as_ref().expect("invalid bind group layout").id,
        entries: Cow::Owned(entries),
    };
    let (id, error) = device.context.device_create_bind_group(device.id, &desc, None);
    if let Some(cause) = error {
        handle_error(&device.error_sink, cause, desc.label, "wgpuBiteyDeviceCreateBindGroup");
    }
    Arc::into_raw(Arc::new(WGPUBindGroupImpl { context: device.context.clone(), id }))
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyDeviceCreateRayMesh(
    device: native::WGPUDevice,
    descriptor: Option<&native::WGPUBiteyRayMeshDescriptor>,
) -> native::WGPUBiteyRayMesh {
    let device = device.as_ref().expect("invalid device");
    let descriptor = descriptor.expect("invalid descriptor");
    let parts = make_slice(descriptor.parts, descriptor.partCount)
        .iter()
        .map(|part| wgt::BlasTriangleGeometrySizeDescriptor {
            vertex_format: wgt::VertexFormat::Float32x3,
            vertex_count: part.vertexCount,
            index_format: (part.indexCount > 0).then_some(wgt::IndexFormat::Uint32),
            index_count: (part.indexCount > 0).then_some(part.indexCount),
            flags: if part.opaque != 0 {
                wgt::AccelerationStructureGeometryFlags::OPAQUE
            } else {
                wgt::AccelerationStructureGeometryFlags::empty()
            },
        })
        .collect::<Vec<_>>();
    let desc = wgt::CreateBlasDescriptor {
        label: string_view_into_label(descriptor.label),
        flags: build_flags(descriptor.flags),
        update_mode: update_mode(descriptor.flags),
    };
    let sizes = wgt::BlasGeometrySizeDescriptors::Triangles { descriptors: parts.clone() };
    let (id, _, error) = device.context.device_create_blas(device.id, &desc, sizes, None);
    if let Some(cause) = error {
        handle_error(&device.error_sink, cause, desc.label, "wgpuBiteyDeviceCreateRayMesh");
    }
    Arc::into_raw(Arc::new(WGPUBiteyRayMeshImpl {
        context: device.context.clone(),
        id: Mutex::new(id),
        parts,
        error_sink: device.error_sink.clone(),
    }))
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyRayMeshRelease(mesh: native::WGPUBiteyRayMesh) {
    assert!(!mesh.is_null(), "invalid ray mesh");
    Arc::decrement_strong_count(mesh);
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyRayMeshPrepareCompact(mesh: native::WGPUBiteyRayMesh) {
    let mesh = mesh.as_ref().expect("invalid ray mesh");
    if let Err(cause) = mesh.context.blas_prepare_compact_async(*mesh.id.lock(), None) {
        handle_error(&mesh.error_sink, cause, None, "wgpuBiteyRayMeshPrepareCompact");
    }
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyRayMeshCompact(mesh: native::WGPUBiteyRayMesh, queue: native::WGPUQueue) -> native::WGPUBool {
    let mesh = mesh.as_ref().expect("invalid ray mesh");
    let queue = queue.as_ref().expect("invalid queue");
    let mut held = mesh.id.lock();
    if !matches!(mesh.context.ready_for_compaction(*held), Ok(true)) {
        return 0;
    }
    let (id, _, error) = mesh.context.queue_compact_blas(queue.queue.id, *held, None);
    if let Some(cause) = error {
        mesh.context.blas_drop(id);
        handle_error(&mesh.error_sink, cause, None, "wgpuBiteyRayMeshCompact");
        return 0;
    }
    mesh.context.blas_drop(*held);
    *held = id;
    1
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyDeviceCreateScene(
    device: native::WGPUDevice,
    descriptor: Option<&native::WGPUBiteySceneDescriptor>,
) -> native::WGPUBiteyScene {
    let device = device.as_ref().expect("invalid device");
    let descriptor = descriptor.expect("invalid descriptor");
    let desc = wgt::CreateTlasDescriptor {
        label: string_view_into_label(descriptor.label),
        max_instances: descriptor.maxInstances,
        flags: build_flags(descriptor.flags),
        update_mode: wgt::AccelerationStructureUpdateMode::Build,
    };
    let (id, error) = device.context.device_create_tlas(device.id, &desc, None);
    if let Some(cause) = error {
        handle_error(&device.error_sink, cause, desc.label, "wgpuBiteyDeviceCreateScene");
    }
    Arc::into_raw(Arc::new(WGPUBiteySceneImpl { context: device.context.clone(), id }))
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteySceneRelease(scene: native::WGPUBiteyScene) {
    assert!(!scene.is_null(), "invalid scene");
    Arc::decrement_strong_count(scene);
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyCommandEncoderBuildRayMesh(
    encoder: native::WGPUCommandEncoder,
    mesh: native::WGPUBiteyRayMesh,
    geometry_count: usize,
    geometries: *const native::WGPUBiteyRayGeometry,
) {
    let encoder = encoder.as_ref().expect("invalid command encoder");
    let mesh = mesh.as_ref().expect("invalid ray mesh");
    let geometries = make_slice(geometries, geometry_count);
    let parts = mesh.parts.iter().zip(geometries).map(|(size, geometry)| BlasTriangleGeometry {
        size,
        vertex_buffer: geometry.vertices.as_ref().expect("invalid vertex buffer").id,
        index_buffer: size.index_count.map(|_| geometry.indices.as_ref().expect("invalid index buffer").id),
        transform_buffer: None,
        first_vertex: geometry.firstVertex,
        vertex_stride: geometry.vertexStride,
        first_index: size.index_count.map(|_| geometry.firstIndex),
        transform_buffer_offset: None,
    });
    let entry = BlasBuildEntry {
        blas_id: *mesh.id.lock(),
        geometries: BlasGeometries::TriangleGeometries(Box::new(parts)),
    };
    if let Err(cause) = encoder
        .context
        .command_encoder_build_acceleration_structures(encoder.id, std::iter::once(entry), std::iter::empty())
    {
        handle_error(&encoder.error_sink, cause, None, "wgpuBiteyCommandEncoderBuildRayMesh");
    }
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyCommandEncoderBuildScene(
    encoder: native::WGPUCommandEncoder,
    scene: native::WGPUBiteyScene,
    instance_count: usize,
    instances: *const native::WGPUBiteyRayInstance,
) {
    let encoder = encoder.as_ref().expect("invalid command encoder");
    let scene = scene.as_ref().expect("invalid scene");
    let instances = make_slice(instances, instance_count);
    let package = TlasPackage {
        tlas_id: scene.id,
        instances: Box::new(instances.iter().map(|instance| {
            Some(TlasInstance {
                blas_id: *instance.mesh.as_ref().expect("invalid ray mesh").id.lock(),
                transform: &instance.transform,
                custom_data: instance.custom,
                mask: instance.mask as u8,
            })
        })),
        lowest_unmodified: instance_count as u32,
    };
    if let Err(cause) = encoder
        .context
        .command_encoder_build_acceleration_structures(encoder.id, std::iter::empty(), std::iter::once(package))
    {
        handle_error(&encoder.error_sink, cause, None, "wgpuBiteyCommandEncoderBuildScene");
    }
}

unsafe fn stage<'a>(module: native::WGPUShaderModule, entry: native::WGPUStringView) -> ProgrammableStageDescriptor<'a> {
    ProgrammableStageDescriptor {
        module: module.as_ref().and_then(|module| module.id).expect("invalid shader module"),
        entry_point: string_view_into_label(entry),
        constants: Default::default(),
        zero_initialize_workgroup_memory: false,
    }
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyDeviceCreateMeshPipeline(
    device: native::WGPUDevice,
    descriptor: Option<&native::WGPURenderPipelineDescriptor>,
    task_entry_point: native::WGPUStringView,
) -> native::WGPURenderPipeline {
    let device = device.as_ref().expect("invalid device");
    let descriptor = descriptor.expect("invalid descriptor");
    let module = descriptor.vertex.module;
    let depth_stencil = descriptor.depthStencil.as_ref().map(|state| wgt::DepthStencilState {
        format: conv::map_texture_format(state.format).expect("invalid depth format"),
        depth_write_enabled: Some(state.depthWriteEnabled == native::WGPUOptionalBool_True),
        depth_compare: Some(
            conv::map_compare_function(state.depthCompare)
                .expect("invalid depth compare function")
                .unwrap_or(wgt::CompareFunction::Always),
        ),
        stencil: Default::default(),
        bias: wgt::DepthBiasState {
            constant: state.depthBias,
            slope_scale: state.depthBiasSlopeScale,
            clamp: state.depthBiasClamp,
        },
    });
    let fragment = descriptor.fragment.as_ref().map(|state| FragmentState {
        stage: stage(state.module, state.entryPoint),
        targets: Cow::Owned(
            make_slice(state.targets, state.targetCount)
                .iter()
                .map(|target| {
                    conv::map_texture_format(target.format).map(|format| wgt::ColorTargetState {
                        format,
                        blend: target.blend.as_ref().map(|blend| wgt::BlendState {
                            color: conv::map_blend_component(blend.color),
                            alpha: conv::map_blend_component(blend.alpha),
                        }),
                        write_mask: from_u64_bits(target.writeMask).expect("invalid write mask"),
                    })
                })
                .collect(),
        ),
    });
    let desc = MeshPipelineDescriptor {
        label: string_view_into_label(descriptor.label),
        layout: descriptor.layout.as_ref().map(|layout| layout.id),
        task: (task_entry_point.length > 0 && !task_entry_point.data.is_null()).then(|| TaskState { stage: stage(module, task_entry_point) }),
        mesh: MeshState { stage: stage(module, descriptor.vertex.entryPoint) },
        primitive: map_primitive_state(descriptor.primitive, None),
        depth_stencil,
        multisample: wgt::MultisampleState {
            count: descriptor.multisample.count,
            mask: descriptor.multisample.mask as u64,
            alpha_to_coverage_enabled: descriptor.multisample.alphaToCoverageEnabled != 0,
        },
        fragment,
        multiview: None,
        cache: None,
    };
    let (id, error) = device.context.device_create_mesh_pipeline(device.id, &desc, None);
    if let Some(cause) = error {
        handle_error(&device.error_sink, cause, desc.label, "wgpuBiteyDeviceCreateMeshPipeline");
    }
    Arc::into_raw(Arc::new(WGPURenderPipelineImpl {
        context: device.context.clone(),
        id,
        error_sink: device.error_sink.clone(),
    }))
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyRenderPassEncoderDrawMeshTasks(encoder: native::WGPURenderPassEncoder, x: u32, y: u32, z: u32) {
    let pass = encoder.as_ref().expect("invalid render pass");
    let raw = pass.encoder.as_mut().expect("invalid render pass");
    if let Err(cause) = pass.context.render_pass_draw_mesh_tasks(raw, x, y, z) {
        handle_error(&pass.error_sink, cause, None, "wgpuBiteyRenderPassEncoderDrawMeshTasks");
    }
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyRenderPassEncoderDrawMeshTasksIndirect(
    encoder: native::WGPURenderPassEncoder,
    buffer: native::WGPUBuffer,
    offset: u64,
    count: u32,
) {
    let pass = encoder.as_ref().expect("invalid render pass");
    let raw = pass.encoder.as_mut().expect("invalid render pass");
    let buffer = buffer.as_ref().expect("invalid buffer").id;
    if let Err(cause) = pass.context.render_pass_multi_draw_mesh_tasks_indirect(raw, buffer, offset, count) {
        handle_error(&pass.error_sink, cause, None, "wgpuBiteyRenderPassEncoderDrawMeshTasksIndirect");
    }
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyRenderPassEncoderDrawMeshTasksIndirectCount(
    encoder: native::WGPURenderPassEncoder,
    buffer: native::WGPUBuffer,
    offset: u64,
    count_buffer: native::WGPUBuffer,
    count_offset: u64,
    max_count: u32,
) {
    let pass = encoder.as_ref().expect("invalid render pass");
    let raw = pass.encoder.as_mut().expect("invalid render pass");
    let buffer = buffer.as_ref().expect("invalid buffer").id;
    let count_buffer = count_buffer.as_ref().expect("invalid buffer").id;
    if let Err(cause) = pass
        .context
        .render_pass_multi_draw_mesh_tasks_indirect_count(raw, buffer, offset, count_buffer, count_offset, max_count)
    {
        handle_error(&pass.error_sink, cause, None, "wgpuBiteyRenderPassEncoderDrawMeshTasksIndirectCount");
    }
}

enum Plan {
    Render(RenderPipelineDescriptor<'static>),
    Compute(ComputePipelineDescriptor<'static>),
}

enum Made {
    Render(id::RenderPipelineId, Option<CreateRenderPipelineError>),
    Compute(id::ComputePipelineId, Option<CreateComputePipelineError>),
}

enum Stage {
    Planned(Plan),
    Running,
    Done(Made),
    Gone,
}

struct Task {
    context: Arc<Context>,
    device: id::DeviceId,
    label: Option<String>,
    stage: Mutex<Stage>,
    bell: Condvar,
    _modules: Vec<Arc<WGPUShaderModuleImpl>>,
    _layout: Option<Arc<WGPUPipelineLayoutImpl>>,
}

impl Task {
    fn run(&self) {
        let plan = {
            let mut stage = self.stage.lock();
            if !matches!(*stage, Stage::Planned(_)) {
                return;
            }
            match std::mem::replace(&mut *stage, Stage::Running) {
                Stage::Planned(plan) => plan,
                _ => return,
            }
        };
        let made = catch_unwind(AssertUnwindSafe(|| match &plan {
            Plan::Render(desc) => {
                let (id, error) = self.context.device_create_render_pipeline(self.device, desc, None);
                Made::Render(id, error)
            }
            Plan::Compute(desc) => {
                let (id, error) = self.context.device_create_compute_pipeline(self.device, desc, None);
                Made::Compute(id, error)
            }
        }));
        *self.stage.lock() = made.map_or(Stage::Gone, Stage::Done);
        self.bell.notify_all();
    }

    fn wait(&self) {
        let mut stage = self.stage.lock();
        while matches!(*stage, Stage::Running) {
            self.bell.wait(&mut stage);
        }
    }

    fn take(&self) -> Option<Made> {
        self.run();
        self.wait();
        match std::mem::replace(&mut *self.stage.lock(), Stage::Gone) {
            Stage::Done(made) => Some(made),
            _ => None,
        }
    }
}

impl Drop for Task {
    fn drop(&mut self) {
        match std::mem::replace(self.stage.get_mut(), Stage::Gone) {
            Stage::Done(Made::Render(id, _)) => self.context.render_pipeline_drop(id),
            Stage::Done(Made::Compute(id, _)) => self.context.compute_pipeline_drop(id),
            _ => {}
        }
    }
}

#[derive(Default)]
struct Line {
    soon: VecDeque<Arc<Task>>,
    later: VecDeque<Arc<Task>>,
    running: usize,
    idle: usize,
    workers: usize,
}

#[derive(Default)]
struct Workshop {
    line: Mutex<Line>,
    work: Condvar,
    quiet: Condvar,
}

fn workshop() -> &'static Workshop {
    static SHARED: OnceLock<Workshop> = OnceLock::new();
    SHARED.get_or_init(Workshop::default)
}

fn most_workers() -> usize {
    std::thread::available_parallelism().map_or(2, |count| count.get().saturating_sub(1).clamp(1, 8))
}

fn labor(shop: &'static Workshop) {
    let mut line = shop.line.lock();
    loop {
        let next = line.soon.pop_front().or_else(|| line.later.pop_front());
        if let Some(task) = next {
            line.running += 1;
            drop(line);
            task.run();
            drop(task);
            line = shop.line.lock();
            line.running -= 1;
            shop.quiet.notify_all();
        } else {
            line.idle += 1;
            shop.work.wait(&mut line);
            line.idle -= 1;
        }
    }
}

fn queue(task: Arc<Task>, later: bool) {
    let shop = workshop();
    let mut line = shop.line.lock();
    if later {
        line.later.push_back(task);
    } else {
        line.soon.push_back(task);
    }
    if line.idle < line.soon.len() + line.later.len() && line.workers < most_workers() {
        let spawned = std::thread::Builder::new().name("pipelines".into()).stack_size(8 << 20).spawn(move || labor(shop));
        if spawned.is_ok() {
            line.workers += 1;
        }
    }
    shop.work.notify_one();
}

thread_local! {
    static PLANNED: RefCell<Option<Option<Plan>>> = const { RefCell::new(None) };
}

fn owned_label(label: &Option<Cow<'_, str>>) -> Option<Cow<'static, str>> {
    label.as_ref().map(|text| Cow::Owned(text.to_string()))
}

fn owned_stage(stage: &ProgrammableStageDescriptor<'_>) -> ProgrammableStageDescriptor<'static> {
    ProgrammableStageDescriptor {
        module: stage.module,
        entry_point: owned_label(&stage.entry_point),
        constants: stage.constants.clone(),
        zero_initialize_workgroup_memory: stage.zero_initialize_workgroup_memory,
    }
}

fn plan(make: impl FnOnce() -> Plan) -> bool {
    PLANNED.with_borrow_mut(|slot| match slot {
        Some(planned) => {
            *planned = Some(make());
            true
        }
        None => false,
    })
}

pub fn plans_render(desc: &RenderPipelineDescriptor<'_>) -> bool {
    plan(|| {
        Plan::Render(RenderPipelineDescriptor {
            label: owned_label(&desc.label),
            layout: desc.layout,
            vertex: VertexState {
                stage: owned_stage(&desc.vertex.stage),
                buffers: desc
                    .vertex
                    .buffers
                    .iter()
                    .map(|buffer| VertexBufferLayout {
                        array_stride: buffer.array_stride,
                        step_mode: buffer.step_mode,
                        attributes: Cow::Owned(buffer.attributes.to_vec()),
                    })
                    .collect(),
            },
            primitive: desc.primitive,
            depth_stencil: desc.depth_stencil.clone(),
            multisample: desc.multisample,
            fragment: desc.fragment.as_ref().map(|fragment| FragmentState {
                stage: owned_stage(&fragment.stage),
                targets: Cow::Owned(fragment.targets.to_vec()),
            }),
            multiview_mask: desc.multiview_mask,
            cache: desc.cache,
        })
    })
}

pub fn plans_compute(desc: &ComputePipelineDescriptor<'_>) -> bool {
    plan(|| {
        Plan::Compute(ComputePipelineDescriptor {
            label: owned_label(&desc.label),
            layout: desc.layout,
            stage: owned_stage(&desc.stage),
            cache: desc.cache,
        })
    })
}

unsafe fn share<T>(raw: *const T) -> Option<Arc<T>> {
    if raw.is_null() {
        return None;
    }
    Arc::increment_strong_count(raw);
    Some(Arc::from_raw(raw))
}

pub struct WGPUBiteyWorkImpl {
    task: Arc<Task>,
    error_sink: ErrorSink,
}

unsafe fn begin(
    device: native::WGPUDevice,
    layout: native::WGPUPipelineLayout,
    modules: &[native::WGPUShaderModule],
    later: bool,
    describe: impl FnOnce(),
) -> native::WGPUBiteyWork {
    let device = device.as_ref().expect("invalid device");
    PLANNED.set(Some(None));
    describe();
    let Some(plan) = PLANNED.take().flatten() else {
        return std::ptr::null();
    };
    let label = match &plan {
        Plan::Render(desc) => &desc.label,
        Plan::Compute(desc) => &desc.label,
    };
    let task = Arc::new(Task {
        context: device.context.clone(),
        device: device.id,
        label: label.as_ref().map(|text| text.to_string()),
        stage: Mutex::new(Stage::Planned(plan)),
        bell: Condvar::new(),
        _modules: modules.iter().filter_map(|module| share(*module)).collect(),
        _layout: share(layout),
    });
    queue(task.clone(), later);
    Arc::into_raw(Arc::new(WGPUBiteyWorkImpl { task, error_sink: device.error_sink.clone() }))
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyDeviceBeginRenderPipeline(
    device: native::WGPUDevice,
    descriptor: Option<&native::WGPURenderPipelineDescriptor>,
    later: native::WGPUBool,
) -> native::WGPUBiteyWork {
    let desc = descriptor.expect("invalid descriptor");
    let fragment = desc.fragment.as_ref().map_or(std::ptr::null(), |fragment| fragment.module);
    begin(device, desc.layout, &[desc.vertex.module, fragment], later != 0, || {
        crate::wgpuDeviceCreateRenderPipeline(device, descriptor);
    })
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyDeviceBeginComputePipeline(
    device: native::WGPUDevice,
    descriptor: Option<&native::WGPUComputePipelineDescriptor>,
    later: native::WGPUBool,
) -> native::WGPUBiteyWork {
    let desc = descriptor.expect("invalid descriptor");
    begin(device, desc.layout, &[desc.compute.module], later != 0, || {
        crate::wgpuDeviceCreateComputePipeline(device, descriptor);
    })
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyWorkIsDone(work: native::WGPUBiteyWork) -> native::WGPUBool {
    let work = work.as_ref().expect("invalid work");
    let stage = work.task.stage.lock();
    matches!(*stage, Stage::Done(_) | Stage::Gone) as native::WGPUBool
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyWorkTakeRenderPipeline(work: native::WGPUBiteyWork) -> native::WGPURenderPipeline {
    let work = work.as_ref().expect("invalid work");
    let Some(Made::Render(id, error)) = work.task.take() else {
        return std::ptr::null();
    };
    if let Some(cause) = error {
        let label = work.task.label.as_deref().map(Cow::Borrowed);
        handle_error(&work.error_sink, cause, label, "wgpuBiteyWorkTakeRenderPipeline");
    }
    Arc::into_raw(Arc::new(WGPURenderPipelineImpl {
        context: work.task.context.clone(),
        id,
        error_sink: work.error_sink.clone(),
    }))
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyWorkTakeComputePipeline(work: native::WGPUBiteyWork) -> native::WGPUComputePipeline {
    let work = work.as_ref().expect("invalid work");
    let Some(Made::Compute(id, error)) = work.task.take() else {
        return std::ptr::null();
    };
    if let Some(cause) = error {
        let label = work.task.label.as_deref().map(Cow::Borrowed);
        handle_error(&work.error_sink, cause, label, "wgpuBiteyWorkTakeComputePipeline");
    }
    Arc::into_raw(Arc::new(WGPUComputePipelineImpl {
        context: work.task.context.clone(),
        id,
        error_sink: work.error_sink.clone(),
    }))
}

#[no_mangle]
pub unsafe extern "C" fn wgpuBiteyWorkRelease(work: native::WGPUBiteyWork) {
    let work = Arc::from_raw(work);
    let mut stage = work.task.stage.lock();
    if matches!(*stage, Stage::Planned(_)) {
        *stage = Stage::Gone;
    }
    drop(stage);
}

#[no_mangle]
pub extern "C" fn wgpuBiteyWaitForWork() {
    let shop = workshop();
    let mut line = shop.line.lock();
    while line.running > 0 {
        shop.quiet.wait(&mut line);
    }
}
