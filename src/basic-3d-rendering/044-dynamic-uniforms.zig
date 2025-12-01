// Lesson 044: Dynamic Uniforms
//
// This lesson demonstrates dynamic uniform buffer offsets, allowing multiple draw calls
// to use different uniform data from the same buffer without recreating bind groups.
//
// Learning goals:
//   - Understand the problem: asynchronous command buffer execution
//   - Enable dynamic uniform buffers in device limits
//   - Calculate uniform buffer stride with alignment
//   - Upload multiple uniform values to a single buffer
//   - Use setBindGroup with dynamic offsets
//   - Draw multiple objects with different uniform data efficiently
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/shader-uniforms/dynamic-uniforms.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// WGSL shader source code
const shader_source =
    \\struct VertexInput {
    \\    @location(0) position: vec2f,
    \\    @location(1) color: vec3f,
    \\}
    \\
    \\struct VertexOutput {
    \\    @builtin(position) position: vec4f,
    \\    @location(0) color: vec3f,
    \\}
    \\
    \\struct MyUniforms {
    \\    color: vec4f,
    \\    time: f32,
    \\}
    \\
    \\@group(0) @binding(0) var<uniform> uMyUniforms: MyUniforms;
    \\
    \\@vertex
    \\fn vs_main(in: VertexInput) -> VertexOutput {
    \\    var out: VertexOutput;
    \\    let ratio = 640.0 / 480.0;
    \\    var offset = vec2f(-0.6875, -0.463);
    \\    offset += 0.3 * vec2f(cos(uMyUniforms.time), sin(uMyUniforms.time));
    \\    out.position = vec4f(in.position.x + offset.x, (in.position.y + offset.y) * ratio, 0.0, 1.0);
    \\    out.color = in.color;
    \\    return out;
    \\}
    \\
    \\@fragment
    \\fn fs_main(in: VertexOutput) -> @location(0) vec4f {
    \\    let color = in.color * uMyUniforms.color.rgb;
    \\    let corrected_color = pow(color, vec3f(2.2));
    \\    return vec4f(corrected_color, uMyUniforms.color.a);
    \\}
;

// Uniform structure (CPU-side)
const MyUniforms = extern struct {
    color: [4]f32,
    time: f32,
    _pad: [3]f32,

    comptime {
        if (@sizeOf(MyUniforms) != 32) {
            @compileError("MyUniforms size mismatch!");
        }
    }
};

// Helper function to round up to next multiple
fn ceilToNextMultiple(value: u64, step: u64) u64 {
    const divide_and_ceil = (value + step - 1) / step;
    return step * divide_and_ceil;
}

// Application structure
const Application = struct {
    window: ?*c.GLFWwindow = null,
    instance: ?c.WGPUInstance = null,
    surface: ?c.WGPUSurface = null,
    adapter: ?c.WGPUAdapter = null,
    device: ?c.WGPUDevice = null,
    queue: ?c.WGPUQueue = null,
    surface_format: c.WGPUTextureFormat = c.WGPUTextureFormat_Undefined,
    pipeline: ?c.WGPURenderPipeline = null,
    vertex_buffer: ?c.WGPUBuffer = null,
    index_buffer: ?c.WGPUBuffer = null,
    index_count: u32 = 0,

    // NEW: Dynamic uniform buffer support
    uniform_buffer: ?c.WGPUBuffer = null,
    bind_group: ?c.WGPUBindGroup = null,
    uniform_stride: u32 = 0, // Stride between uniform sets in buffer

    fn init(self: *Application) !void {
        std.debug.print("Initializing application...\n\n", .{});

        // ===================================================================
        // GLFW & WINDOW CREATION
        // ===================================================================

        std.debug.print("Initializing GLFW...\n", .{});

        if (c.glfwInit() == 0) {
            return error.GLFWInitFailed;
        }

        std.debug.print("✓ GLFW initialized!\n\n", .{});

        std.debug.print("Creating window...\n", .{});

        c.glfwWindowHint(c.GLFW_CLIENT_API, c.GLFW_NO_API);
        c.glfwWindowHint(c.GLFW_RESIZABLE, c.GLFW_FALSE);

        const window = c.glfwCreateWindow(
            640,
            480,
            "Lesson 044: Dynamic Uniforms",
            null,
            null,
        );

        if (window == null) {
            return error.WindowCreationFailed;
        }

        self.window = window;
        std.debug.print("✓ Window created (640x480)!\n\n", .{});

        // ===================================================================
        // WEBGPU INITIALIZATION
        // ===================================================================

        std.debug.print("Initializing WebGPU...\n", .{});

        const instance = try wgpu.createInstance();
        self.instance = instance;

        std.debug.print("Creating surface...\n", .{});
        const surface = try wgpu.createSurfaceForWindow(instance, window);
        self.surface = surface;
        std.debug.print("✓ Surface created!\n\n", .{});

        std.debug.print("Requesting adapter...\n", .{});
        const adapter = try wgpu.requestAdapter(instance, surface, c.WGPUPowerPreference_HighPerformance);
        self.adapter = adapter;
        std.debug.print("✓ Adapter acquired!\n\n", .{});

        // ===================================================================
        // DEVICE REQUEST WITH REQUIRED LIMITS (NEW!)
        // ===================================================================

        std.debug.print("Requesting device with dynamic uniform support...\n", .{});

        // Get adapter limits to query minUniformBufferOffsetAlignment
        var adapter_limits: c.WGPUSupportedLimits = undefined;
        adapter_limits.nextInChain = null;
        _ = c.wgpuAdapterGetLimits(adapter, &adapter_limits);

        std.debug.print("  Adapter limits:\n", .{});
        std.debug.print("    minUniformBufferOffsetAlignment: {}\n", .{adapter_limits.limits.minUniformBufferOffsetAlignment});
        std.debug.print("    maxUniformBuffersPerShaderStage: {}\n", .{adapter_limits.limits.maxUniformBuffersPerShaderStage});

        // Request device with required limits for dynamic uniforms
        const device = try wgpu.requestDevice(adapter, "My Device");
        self.device = device;
        std.debug.print("✓ Device acquired!\n\n", .{});

        // Get device limits
        var device_limits: c.WGPUSupportedLimits = undefined;
        device_limits.nextInChain = null;
        _ = c.wgpuDeviceGetLimits(device, &device_limits);

        std.debug.print("  Device limits:\n", .{});
        std.debug.print("    minUniformBufferOffsetAlignment: {}\n", .{device_limits.limits.minUniformBufferOffsetAlignment});

        // Calculate uniform stride (must be multiple of minUniformBufferOffsetAlignment)
        const uniform_stride = ceilToNextMultiple(
            @sizeOf(MyUniforms),
            device_limits.limits.minUniformBufferOffsetAlignment,
        );
        self.uniform_stride = @intCast(uniform_stride);

        std.debug.print("  Uniform buffer stride: {} bytes (struct size: {}, alignment: {})\n", .{
            uniform_stride,
            @sizeOf(MyUniforms),
            device_limits.limits.minUniformBufferOffsetAlignment,
        });

        const queue = c.wgpuDeviceGetQueue(device);
        if (queue == null) {
            return error.QueueCreationFailed;
        }
        self.queue = queue;

        // ===================================================================
        // SURFACE CONFIGURATION
        // ===================================================================

        std.debug.print("\nConfiguring surface...\n", .{});

        const surface_format = try wgpu.configureSurface(surface, adapter, device, .{ .width = 640, .height = 480 });
        self.surface_format = surface_format;

        std.debug.print("  Using format: {}\n", .{surface_format});
        std.debug.print("✓ Surface configured!\n\n", .{});

        // ===================================================================
        // VERTEX & INDEX BUFFER CREATION
        // ===================================================================

        std.debug.print("Creating vertex and index buffers...\n\n", .{});

        const vertex_data = [_]f32{
            // x,     y,    r,    g,    b
            -0.5, -0.5, 1.0, 0.0, 0.0,
            0.5, -0.5, 0.0, 1.0, 0.0,
            0.5, 0.5, 0.0, 0.0, 1.0,
            -0.5, 0.5, 1.0, 1.0, 0.0,
        };

        const index_data = [_]u16{
            0, 1, 2,
            0, 2, 3,
        };

        const vertex_buffer = try wgpu.createVertexBuffer(device, queue, &vertex_data, "Vertex Buffer");
        self.vertex_buffer = vertex_buffer;

        std.debug.print("✓ Vertex buffer created and uploaded!\n", .{});

        const index_buffer = try wgpu.createIndexBuffer(device, queue, &index_data, "Index Buffer");
        self.index_buffer = index_buffer;
        self.index_count = index_data.len;

        std.debug.print("✓ Index buffer created and uploaded!\n\n", .{});

        // ===================================================================
        // DYNAMIC UNIFORM BUFFER CREATION (NEW!)
        // ===================================================================

        std.debug.print("Creating dynamic uniform buffer...\n", .{});

        // We'll store 2 sets of uniforms in the same buffer
        const uniform_count = 2;
        const buffer_size = uniform_stride * uniform_count;

        std.debug.print("  Buffer size: {} bytes ({} uniforms * {} stride)\n", .{ buffer_size, uniform_count, uniform_stride });

        const uniform_buffer_desc = c.WGPUBufferDescriptor{
            .nextInChain = null,
            .label = "Dynamic Uniform Buffer",
            .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Uniform,
            .size = buffer_size,
            .mappedAtCreation = 0,
        };

        const uniform_buffer = c.wgpuDeviceCreateBuffer(device, &uniform_buffer_desc);
        if (uniform_buffer == null) {
            return error.UniformBufferCreationFailed;
        }
        self.uniform_buffer = uniform_buffer;

        std.debug.print("✓ Uniform buffer created!\n\n", .{});

        // Upload two different uniform sets to the buffer
        std.debug.print("Uploading uniform data...\n", .{});

        // First uniform set (at offset 0)
        const uniforms1 = MyUniforms{
            .color = [4]f32{ 0.0, 1.0, 0.4, 1.0 }, // Greenish tint
            .time = 1.0,
            ._pad = [3]f32{ 0.0, 0.0, 0.0 },
        };

        c.wgpuQueueWriteBuffer(
            queue,
            uniform_buffer,
            0, // offset 0
            &uniforms1,
            @sizeOf(MyUniforms),
        );

        std.debug.print("  Uniform set 0: color=({d:.1}, {d:.1}, {d:.1}, {d:.1}), time={d:.1}\n", .{
            uniforms1.color[0],
            uniforms1.color[1],
            uniforms1.color[2],
            uniforms1.color[3],
            uniforms1.time,
        });

        // Second uniform set (at offset = uniform_stride)
        const uniforms2 = MyUniforms{
            .color = [4]f32{ 1.0, 1.0, 1.0, 0.7 }, // White with transparency
            .time = -1.0,
            ._pad = [3]f32{ 0.0, 0.0, 0.0 },
        };

        c.wgpuQueueWriteBuffer(
            queue,
            uniform_buffer,
            uniform_stride, // offset = stride
            &uniforms2,
            @sizeOf(MyUniforms),
        );

        std.debug.print("  Uniform set 1: color=({d:.1}, {d:.1}, {d:.1}, {d:.1}), time={d:.1}\n", .{
            uniforms2.color[0],
            uniforms2.color[1],
            uniforms2.color[2],
            uniforms2.color[3],
            uniforms2.time,
        });

        std.debug.print("✓ Uniform data uploaded!\n\n", .{});

        // ===================================================================
        // BIND GROUP CREATION
        // ===================================================================

        std.debug.print("Creating bind group with dynamic offset support...\n", .{});

        const bind_group_layout = try self.createBindGroupLayout(device);
        defer c.wgpuBindGroupLayoutRelease(bind_group_layout);

        std.debug.print("  ✓ Bind group layout created (with dynamic offset)\n", .{});

        const bind_group = try self.createBindGroup(device, bind_group_layout);
        self.bind_group = bind_group;

        std.debug.print("✓ Bind group created!\n\n", .{});

        // ===================================================================
        // RENDER PIPELINE CREATION
        // ===================================================================

        std.debug.print("Creating render pipeline...\n", .{});

        const shader_module = try self.createShaderModule(device);
        defer c.wgpuShaderModuleRelease(shader_module);

        std.debug.print("  ✓ Shader module created\n", .{});

        const pipeline = try self.createRenderPipeline(device, shader_module, bind_group_layout);
        self.pipeline = pipeline;

        std.debug.print("✓ Render pipeline created!\n\n", .{});
    }

    // Create bind group layout with dynamic offset support (NEW!)
    fn createBindGroupLayout(self: *Application, device: c.WGPUDevice) !c.WGPUBindGroupLayout {
        _ = self;

        const binding_layout = c.WGPUBindGroupLayoutEntry{
            .nextInChain = null,
            .binding = 0,
            .visibility = c.WGPUShaderStage_Vertex | c.WGPUShaderStage_Fragment,
            .buffer = .{
                .nextInChain = null,
                .type = c.WGPUBufferBindingType_Uniform,
                .hasDynamicOffset = 1, // NEW: Enable dynamic offset!
                .minBindingSize = @sizeOf(MyUniforms),
            },
            .sampler = .{
                .nextInChain = null,
                .type = c.WGPUSamplerBindingType_Undefined,
            },
            .texture = .{
                .nextInChain = null,
                .sampleType = c.WGPUTextureSampleType_Undefined,
                .viewDimension = c.WGPUTextureViewDimension_Undefined,
                .multisampled = 0,
            },
            .storageTexture = .{
                .nextInChain = null,
                .access = c.WGPUStorageTextureAccess_Undefined,
                .format = c.WGPUTextureFormat_Undefined,
                .viewDimension = c.WGPUTextureViewDimension_Undefined,
            },
        };

        const layout_desc = c.WGPUBindGroupLayoutDescriptor{
            .nextInChain = null,
            .label = "Dynamic Uniform Bind Group Layout",
            .entryCount = 1,
            .entries = &binding_layout,
        };

        const layout = c.wgpuDeviceCreateBindGroupLayout(device, &layout_desc);
        if (layout == null) {
            return error.BindGroupLayoutCreationFailed;
        }

        return layout.?;
    }

    fn createBindGroup(self: *Application, device: c.WGPUDevice, layout: c.WGPUBindGroupLayout) !c.WGPUBindGroup {
        const binding = c.WGPUBindGroupEntry{
            .nextInChain = null,
            .binding = 0,
            .buffer = self.uniform_buffer.?,
            .offset = 0,
            .size = @sizeOf(MyUniforms),
            .sampler = null,
            .textureView = null,
        };

        const bind_group_desc = c.WGPUBindGroupDescriptor{
            .nextInChain = null,
            .label = "Uniform Bind Group",
            .layout = layout,
            .entryCount = 1,
            .entries = &binding,
        };

        const bind_group = c.wgpuDeviceCreateBindGroup(device, &bind_group_desc);
        if (bind_group == null) {
            return error.BindGroupCreationFailed;
        }

        return bind_group.?;
    }

    fn createShaderModule(self: *Application, device: c.WGPUDevice) !c.WGPUShaderModule {
        _ = self;
        return wgpu.createShaderModule(device, shader_source, "Dynamic Uniforms Shader");
    }

    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule, bind_group_layout: c.WGPUBindGroupLayout) !c.WGPURenderPipeline {
        const position_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 0,
            .format = c.WGPUVertexFormat_Float32x2,
            .offset = 0,
        };

        const color_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 1,
            .format = c.WGPUVertexFormat_Float32x3,
            .offset = 2 * @sizeOf(f32),
        };

        const vertex_attributes = [_]c.WGPUVertexAttribute{ position_attrib, color_attrib };

        const vertex_buffer_layout = c.WGPUVertexBufferLayout{
            .arrayStride = 5 * @sizeOf(f32),
            .stepMode = c.WGPUVertexStepMode_Vertex,
            .attributeCount = 2,
            .attributes = &vertex_attributes,
        };

        const vertex_state = c.WGPUVertexState{
            .nextInChain = null,
            .module = shader_module,
            .entryPoint = "vs_main",
            .constantCount = 0,
            .constants = null,
            .bufferCount = 1,
            .buffers = &vertex_buffer_layout,
        };

        const primitive_state = c.WGPUPrimitiveState{
            .nextInChain = null,
            .topology = c.WGPUPrimitiveTopology_TriangleList,
            .stripIndexFormat = c.WGPUIndexFormat_Undefined,
            .frontFace = c.WGPUFrontFace_CCW,
            .cullMode = c.WGPUCullMode_None,
        };

        const blend_state = c.WGPUBlendState{
            .color = .{
                .srcFactor = c.WGPUBlendFactor_SrcAlpha,
                .dstFactor = c.WGPUBlendFactor_OneMinusSrcAlpha,
                .operation = c.WGPUBlendOperation_Add,
            },
            .alpha = .{
                .srcFactor = c.WGPUBlendFactor_Zero,
                .dstFactor = c.WGPUBlendFactor_One,
                .operation = c.WGPUBlendOperation_Add,
            },
        };

        const color_target = c.WGPUColorTargetState{
            .nextInChain = null,
            .format = self.surface_format,
            .blend = &blend_state,
            .writeMask = c.WGPUColorWriteMask_All,
        };

        const fragment_state = c.WGPUFragmentState{
            .nextInChain = null,
            .module = shader_module,
            .entryPoint = "fs_main",
            .constantCount = 0,
            .constants = null,
            .targetCount = 1,
            .targets = &color_target,
        };

        const multisample_state = c.WGPUMultisampleState{
            .nextInChain = null,
            .count = 1,
            .mask = ~@as(u32, 0),
            .alphaToCoverageEnabled = 0,
        };

        const pipeline_layout_desc = c.WGPUPipelineLayoutDescriptor{
            .nextInChain = null,
            .label = "Pipeline Layout",
            .bindGroupLayoutCount = 1,
            .bindGroupLayouts = &bind_group_layout,
        };

        const pipeline_layout = c.wgpuDeviceCreatePipelineLayout(device, &pipeline_layout_desc);
        if (pipeline_layout == null) {
            return error.PipelineLayoutCreationFailed;
        }
        defer c.wgpuPipelineLayoutRelease(pipeline_layout);

        const pipeline_desc = c.WGPURenderPipelineDescriptor{
            .nextInChain = null,
            .label = "Render Pipeline",
            .layout = pipeline_layout,
            .vertex = vertex_state,
            .primitive = primitive_state,
            .depthStencil = null,
            .multisample = multisample_state,
            .fragment = &fragment_state,
        };

        const pipeline = c.wgpuDeviceCreateRenderPipeline(device, &pipeline_desc);
        if (pipeline == null) {
            return error.RenderPipelineCreationFailed;
        }

        return pipeline.?;
    }

    fn getNextSurfaceTextureView(self: *Application) !c.WGPUTextureView {
        return wgpu.getNextSurfaceTextureView(self.surface.?);
    }

    fn mainLoop(self: *Application) !void {
        std.debug.print("Entering main loop...\n", .{});
        std.debug.print("(Close the window to exit)\n\n", .{});
        std.debug.print("Watch TWO animated squares with different colors!\n\n", .{});

        while (c.glfwWindowShouldClose(self.window) == 0) {
            c.glfwPollEvents();

            const target_view = self.getNextSurfaceTextureView() catch |err| {
                std.debug.print("Error getting surface texture view: {}\n", .{err});
                continue;
            };
            defer c.wgpuTextureViewRelease(target_view);

            const encoder_desc = c.WGPUCommandEncoderDescriptor{
                .nextInChain = null,
                .label = "Command Encoder",
            };
            const encoder = c.wgpuDeviceCreateCommandEncoder(self.device.?, &encoder_desc);
            if (encoder == null) {
                std.debug.print("Error: Failed to create command encoder!\n", .{});
                continue;
            }
            defer c.wgpuCommandEncoderRelease(encoder);

            const clear_color = c.WGPUColor{
                .r = 0.05,
                .g = 0.05,
                .b = 0.05,
                .a = 1.0,
            };

            const color_attachment = c.WGPURenderPassColorAttachment{
                .nextInChain = null,
                .view = target_view,
                .depthSlice = c.WGPU_DEPTH_SLICE_UNDEFINED,
                .resolveTarget = null,
                .loadOp = c.WGPULoadOp_Clear,
                .storeOp = c.WGPUStoreOp_Store,
                .clearValue = clear_color,
            };

            const render_pass_desc = c.WGPURenderPassDescriptor{
                .nextInChain = null,
                .label = "Render Pass",
                .colorAttachmentCount = 1,
                .colorAttachments = &color_attachment,
                .depthStencilAttachment = null,
                .occlusionQuerySet = null,
                .timestampWrites = null,
            };

            const render_pass = c.wgpuCommandEncoderBeginRenderPass(encoder, &render_pass_desc);
            if (render_pass == null) {
                std.debug.print("Error: Failed to begin render pass!\n", .{});
                continue;
            }

            c.wgpuRenderPassEncoderSetPipeline(render_pass, self.pipeline.?);

            c.wgpuRenderPassEncoderSetVertexBuffer(
                render_pass,
                0,
                self.vertex_buffer.?,
                0,
                4 * 5 * @sizeOf(f32),
            );

            c.wgpuRenderPassEncoderSetIndexBuffer(
                render_pass,
                self.index_buffer.?,
                c.WGPUIndexFormat_Uint16,
                0,
                6 * @sizeOf(u16),
            );

            // ===================================================================
            // DRAW WITH DYNAMIC OFFSETS (NEW!)
            // ===================================================================

            // First draw: use uniform set 0
            var dynamic_offset: u32 = 0 * self.uniform_stride;
            c.wgpuRenderPassEncoderSetBindGroup(
                render_pass,
                0, // group index
                self.bind_group.?,
                1, // dynamic offset count
                &dynamic_offset, // array of dynamic offsets
            );
            c.wgpuRenderPassEncoderDrawIndexed(render_pass, self.index_count, 1, 0, 0, 0);

            // Second draw: use uniform set 1
            dynamic_offset = 1 * self.uniform_stride;
            c.wgpuRenderPassEncoderSetBindGroup(
                render_pass,
                0,
                self.bind_group.?,
                1,
                &dynamic_offset,
            );
            c.wgpuRenderPassEncoderDrawIndexed(render_pass, self.index_count, 1, 0, 0, 0);

            // ===================================================================

            c.wgpuRenderPassEncoderEnd(render_pass);
            c.wgpuRenderPassEncoderRelease(render_pass);

            const cmd_buffer_desc = c.WGPUCommandBufferDescriptor{
                .nextInChain = null,
                .label = "Command Buffer",
            };
            const cmd_buffer = c.wgpuCommandEncoderFinish(encoder, &cmd_buffer_desc);
            if (cmd_buffer == null) {
                std.debug.print("Error: Failed to finish command encoder!\n", .{});
                continue;
            }
            defer c.wgpuCommandBufferRelease(cmd_buffer);

            c.wgpuQueueSubmit(self.queue.?, 1, &cmd_buffer);
            c.wgpuSurfacePresent(self.surface.?);
        }

        std.debug.print("\nWindow closed by user.\n", .{});
    }

    fn terminate(self: *Application) void {
        std.debug.print("Cleaning up...\n", .{});

        if (self.bind_group) |bind_group| {
            c.wgpuBindGroupRelease(bind_group);
        }
        if (self.uniform_buffer) |buffer| {
            c.wgpuBufferRelease(buffer);
        }
        if (self.index_buffer) |buffer| {
            c.wgpuBufferRelease(buffer);
        }
        if (self.vertex_buffer) |buffer| {
            c.wgpuBufferRelease(buffer);
        }
        if (self.pipeline) |pipeline| {
            c.wgpuRenderPipelineRelease(pipeline);
        }
        if (self.queue) |queue| {
            c.wgpuQueueRelease(queue);
        }
        if (self.device) |device| {
            c.wgpuDeviceRelease(device);
        }
        if (self.adapter) |adapter| {
            c.wgpuAdapterRelease(adapter);
        }
        if (self.surface) |surface| {
            c.wgpuSurfaceRelease(surface);
        }
        if (self.instance) |instance| {
            c.wgpuInstanceRelease(instance);
        }
        if (self.window) |window| {
            c.glfwDestroyWindow(window);
        }

        c.glfwTerminate();

        std.debug.print("✓ Cleanup complete!\n", .{});
    }
};

pub fn main() !void {
    std.debug.print("Lesson 044: Dynamic Uniforms\n", .{});
    std.debug.print("=============================\n\n", .{});

    std.debug.print("This lesson demonstrates DYNAMIC UNIFORM BUFFER OFFSETS!\n\n", .{});
    std.debug.print("Key concepts:\n", .{});
    std.debug.print("  - Multiple uniform values in a single buffer\n", .{});
    std.debug.print("  - Dynamic offset when binding\n", .{});
    std.debug.print("  - Multiple draw calls with different uniforms\n", .{});
    std.debug.print("  - Efficient rendering without recreating bind groups\n\n", .{});

    var app = Application{};

    app.init() catch |err| {
        std.debug.print("Error during initialization: {}\n", .{err});
        app.terminate();
        return err;
    };

    app.mainLoop() catch |err| {
        std.debug.print("Error in main loop: {}\n", .{err});
        app.terminate();
        return err;
    };

    app.terminate();

    std.debug.print("\n=============================\n", .{});
    std.debug.print("Summary: What We Learned\n", .{});
    std.debug.print("=============================\n\n", .{});

    std.debug.print("Dynamic Uniforms:\n", .{});
    std.debug.print("  - Store multiple uniform sets in one buffer\n", .{});
    std.debug.print("  - Use hasDynamicOffset = true in bind group layout\n", .{});
    std.debug.print("  - Calculate stride with alignment requirements\n", .{});
    std.debug.print("  - Set different offsets per draw call\n\n", .{});

    std.debug.print("Alignment:\n", .{});
    std.debug.print("  - Uniform stride must be multiple of minUniformBufferOffsetAlignment\n", .{});
    std.debug.print("  - Typically 256 bytes on most devices\n", .{});
    std.debug.print("  - Use ceilToNextMultiple() helper\n\n", .{});

    std.debug.print("Performance:\n", .{});
    std.debug.print("  - Scales better than separate bind groups\n", .{});
    std.debug.print("  - Reduces CPU overhead\n", .{});
    std.debug.print("  - Essential for instanced rendering\n\n", .{});

    std.debug.print("Next: Move to 3D meshes and transformations!\n", .{});
}
