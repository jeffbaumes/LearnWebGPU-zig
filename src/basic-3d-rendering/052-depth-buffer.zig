// Lesson 052: Depth Buffer
//
// This lesson introduces the Z-buffer (depth buffer) for proper 3D rendering.
// The depth buffer ensures that only the closest fragments are visible, solving
// the visibility problem in 3D scenes.
//
// Learning goals:
//   - Understand the Z-buffer algorithm for visibility testing
//   - Create a depth texture with Depth24Plus format
//   - Configure depth/stencil attachment in render pass
//   - Enable depth testing and writing in the pipeline
//   - Observe correct triangle ordering with depth testing
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/3d-meshes/depth-buffer.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// WGSL shader source code with 3D transformation
const shader_source =
    \\struct VertexInput {
    \\    @location(0) position: vec3f,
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
    \\
    \\    // Rotation around X axis
    \\    let angle = uMyUniforms.time;
    \\    let alpha = cos(angle);
    \\    let beta = sin(angle);
    \\
    \\    // Apply rotation: mix Y and Z coordinates
    \\    var position = vec3f(
    \\        in.position.x,
    \\        alpha * in.position.y + beta * in.position.z,
    \\        alpha * in.position.z - beta * in.position.y
    \\    );
    \\
    \\    // Apply aspect ratio correction and convert to clip space
    \\    let ratio = 640.0 / 480.0;
    \\    out.position = vec4f(position.x, position.y * ratio, position.z * 0.5 + 0.5, 1.0);
    \\    out.color = in.color;
    \\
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

// Uniform structure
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
    uniform_buffer: ?c.WGPUBuffer = null,
    bind_group: ?c.WGPUBindGroup = null,
    depth_texture: ?c.WGPUTexture = null, // NEW: Depth texture
    depth_texture_view: ?c.WGPUTextureView = null, // NEW: Depth texture view

    fn init(self: *Application, allocator: std.mem.Allocator) !void {
        std.debug.print("Initializing application...\n\n", .{});

        // GLFW & Window
        if (c.glfwInit() == 0) return error.GLFWInitFailed;
        std.debug.print("✓ GLFW initialized!\n\n", .{});

        c.glfwWindowHint(c.GLFW_CLIENT_API, c.GLFW_NO_API);
        c.glfwWindowHint(c.GLFW_RESIZABLE, c.GLFW_FALSE);

        const window = c.glfwCreateWindow(640, 480, "Lesson 052: Depth Buffer", null, null);
        if (window == null) return error.WindowCreationFailed;
        self.window = window;
        std.debug.print("✓ Window created!\n\n", .{});

        // WebGPU initialization
        const instance = try wgpu.createInstance();
        self.instance = instance;

        const surface = try wgpu.createSurfaceForWindow(instance, window);
        self.surface = surface;

        const adapter = try wgpu.requestAdapter(instance, surface, c.WGPUPowerPreference_HighPerformance);
        self.adapter = adapter;

        const device = try wgpu.requestDevice(adapter, "My Device");
        self.device = device;

        const queue = c.wgpuDeviceGetQueue(device);
        if (queue == null) return error.QueueCreationFailed;
        self.queue = queue;

        // Surface configuration
        const surface_format = try wgpu.configureSurface(surface, adapter, device, .{ .width = 640, .height = 480 });
        self.surface_format = surface_format;

        std.debug.print("✓ WebGPU initialized!\n\n", .{});

        // ===================================================================
        // CREATE DEPTH TEXTURE (NEW!)
        // ===================================================================

        std.debug.print("Creating depth texture...\n", .{});

        const depth_format: c.WGPUTextureFormat = c.WGPUTextureFormat_Depth24Plus;

        const depth_texture_desc = c.WGPUTextureDescriptor{
            .nextInChain = null,
            .label = "Depth Texture",
            .usage = c.WGPUTextureUsage_RenderAttachment,
            .dimension = c.WGPUTextureDimension_2D,
            .size = .{
                .width = 640,
                .height = 480,
                .depthOrArrayLayers = 1,
            },
            .format = depth_format,
            .mipLevelCount = 1,
            .sampleCount = 1,
            .viewFormatCount = 0, // Set to 0 to avoid viewFormats entirely
            .viewFormats = null,
        };

        const depth_texture = c.wgpuDeviceCreateTexture(device, &depth_texture_desc);
        if (depth_texture == null) return error.DepthTextureCreationFailed;
        self.depth_texture = depth_texture;

        // Create depth texture view
        const depth_texture_view_desc = c.WGPUTextureViewDescriptor{
            .nextInChain = null,
            .label = "Depth Texture View",
            .format = depth_format,
            .dimension = c.WGPUTextureViewDimension_2D,
            .baseMipLevel = 0,
            .mipLevelCount = 1,
            .baseArrayLayer = 0,
            .arrayLayerCount = 1,
            .aspect = c.WGPUTextureAspect_DepthOnly,
        };

        const depth_texture_view = c.wgpuTextureCreateView(depth_texture.?, &depth_texture_view_desc);
        if (depth_texture_view == null) return error.DepthTextureViewCreationFailed;
        self.depth_texture_view = depth_texture_view;

        std.debug.print("✓ Depth texture created!\n\n", .{});

        // ===================================================================
        // LOAD 3D MESH DATA
        // ===================================================================

        std.debug.print("Loading pyramid mesh...\n", .{});

        const mesh_data = try self.loadPyramidMesh(allocator);
        defer allocator.free(mesh_data.vertices);
        defer allocator.free(mesh_data.indices);

        std.debug.print("  Vertices: {}\n", .{mesh_data.vertices.len / 6});
        std.debug.print("  Indices: {} ({} triangles)\n", .{ mesh_data.indices.len, mesh_data.indices.len / 3 });
        std.debug.print("✓ Mesh loaded!\n\n", .{});

        // Create buffers
        const vertex_buffer = try wgpu.createVertexBuffer(device, queue, mesh_data.vertices, "Pyramid Vertex Buffer");
        self.vertex_buffer = vertex_buffer;

        const index_buffer = try wgpu.createIndexBuffer(device, queue, mesh_data.indices, "Pyramid Index Buffer");
        self.index_buffer = index_buffer;
        self.index_count = @intCast(mesh_data.indices.len);

        std.debug.print("✓ Buffers created!\n\n", .{});

        // ===================================================================
        // UNIFORM BUFFER
        // ===================================================================

        const uniform_buffer_desc = c.WGPUBufferDescriptor{
            .nextInChain = null,
            .label = "Uniform Buffer",
            .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Uniform,
            .size = @sizeOf(MyUniforms),
            .mappedAtCreation = 0,
        };

        const uniform_buffer = c.wgpuDeviceCreateBuffer(device, &uniform_buffer_desc);
        if (uniform_buffer == null) return error.UniformBufferCreationFailed;
        self.uniform_buffer = uniform_buffer;

        // Initialize uniforms
        const initial_uniforms = MyUniforms{
            .color = [4]f32{ 1.0, 1.0, 1.0, 1.0 },
            .time = 0.0,
            ._pad = [3]f32{ 0.0, 0.0, 0.0 },
        };

        c.wgpuQueueWriteBuffer(queue, uniform_buffer, 0, &initial_uniforms, @sizeOf(MyUniforms));

        // ===================================================================
        // BIND GROUP
        // ===================================================================

        const bind_group_layout = try self.createBindGroupLayout(device);
        defer c.wgpuBindGroupLayoutRelease(bind_group_layout);

        const bind_group = try self.createBindGroup(device, bind_group_layout);
        self.bind_group = bind_group;

        // ===================================================================
        // PIPELINE (with depth/stencil state)
        // ===================================================================

        const shader_module = try self.createShaderModule(device);
        defer c.wgpuShaderModuleRelease(shader_module);

        const pipeline = try self.createRenderPipeline(device, shader_module, bind_group_layout);
        self.pipeline = pipeline;

        std.debug.print("✓ Pipeline created with depth testing!\n\n", .{});
    }

    // Load pyramid mesh from embedded data
    fn loadPyramidMesh(self: *Application, allocator: std.mem.Allocator) !struct { vertices: []f32, indices: []u16 } {
        _ = self;

        // Pyramid vertices: position (x, y, z) + color (r, g, b)
        const vertices = try allocator.dupe(f32, &[_]f32{
            // Base vertices (white)
            -0.5, -0.5, -0.3, 1.0, 1.0, 1.0,
            0.5,  -0.5, -0.3, 1.0, 1.0, 1.0,
            0.5,  0.5,  -0.3, 1.0, 1.0, 1.0,
            -0.5, 0.5,  -0.3, 1.0, 1.0, 1.0,
            // Apex (gray)
            0.0, 0.0, 0.5, 0.5, 0.5, 0.5,
        });

        // Indices: base (2 triangles) + sides (4 triangles)
        const indices = try allocator.dupe(u16, &[_]u16{
            // Base
            0, 1, 2,
            0, 2, 3,
            // Sides
            0, 1, 4,
            1, 2, 4,
            2, 3, 4,
            3, 0, 4,
        });

        return .{ .vertices = vertices, .indices = indices };
    }

    fn createBindGroupLayout(self: *Application, device: c.WGPUDevice) !c.WGPUBindGroupLayout {
        _ = self;

        const binding_layout = c.WGPUBindGroupLayoutEntry{
            .nextInChain = null,
            .binding = 0,
            .visibility = c.WGPUShaderStage_Vertex | c.WGPUShaderStage_Fragment,
            .buffer = .{
                .nextInChain = null,
                .type = c.WGPUBufferBindingType_Uniform,
                .hasDynamicOffset = 0,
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
            .label = "Bind Group Layout",
            .entryCount = 1,
            .entries = &binding_layout,
        };

        const layout = c.wgpuDeviceCreateBindGroupLayout(device, &layout_desc);
        if (layout == null) return error.BindGroupLayoutCreationFailed;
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
            .label = "Bind Group",
            .layout = layout,
            .entryCount = 1,
            .entries = &binding,
        };

        const bind_group = c.wgpuDeviceCreateBindGroup(device, &bind_group_desc);
        if (bind_group == null) return error.BindGroupCreationFailed;
        return bind_group.?;
    }

    fn createShaderModule(self: *Application, device: c.WGPUDevice) !c.WGPUShaderModule {
        _ = self;
        return wgpu.createShaderModule(device, shader_source, "3D Shader");
    }

    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule, bind_group_layout: c.WGPUBindGroupLayout) !c.WGPURenderPipeline {
        // Vertex attributes: position (Float32x3) + color (Float32x3)
        const position_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 0,
            .format = c.WGPUVertexFormat_Float32x3,
            .offset = 0,
        };

        const color_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 1,
            .format = c.WGPUVertexFormat_Float32x3,
            .offset = 3 * @sizeOf(f32),
        };

        const vertex_attributes = [_]c.WGPUVertexAttribute{ position_attrib, color_attrib };

        const vertex_buffer_layout = c.WGPUVertexBufferLayout{
            .arrayStride = 6 * @sizeOf(f32),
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

        // ===================================================================
        // DEPTH/STENCIL STATE (NEW!)
        // ===================================================================

        const depth_stencil_state = c.WGPUDepthStencilState{
            .nextInChain = null,
            .format = c.WGPUTextureFormat_Depth24Plus,
            .depthWriteEnabled = 1, // Enable depth writes
            .depthCompare = c.WGPUCompareFunction_Less, // Fragment passes if depth < stored depth
            .stencilFront = .{
                .compare = c.WGPUCompareFunction_Always,
                .failOp = c.WGPUStencilOperation_Keep,
                .depthFailOp = c.WGPUStencilOperation_Keep,
                .passOp = c.WGPUStencilOperation_Keep,
            },
            .stencilBack = .{
                .compare = c.WGPUCompareFunction_Always,
                .failOp = c.WGPUStencilOperation_Keep,
                .depthFailOp = c.WGPUStencilOperation_Keep,
                .passOp = c.WGPUStencilOperation_Keep,
            },
            .stencilReadMask = 0,
            .stencilWriteMask = 0,
            .depthBias = 0,
            .depthBiasSlopeScale = 0.0,
            .depthBiasClamp = 0.0,
        };

        const pipeline_layout_desc = c.WGPUPipelineLayoutDescriptor{
            .nextInChain = null,
            .label = "Pipeline Layout",
            .bindGroupLayoutCount = 1,
            .bindGroupLayouts = &bind_group_layout,
        };

        const pipeline_layout = c.wgpuDeviceCreatePipelineLayout(device, &pipeline_layout_desc);
        if (pipeline_layout == null) return error.PipelineLayoutCreationFailed;
        defer c.wgpuPipelineLayoutRelease(pipeline_layout);

        const pipeline_desc = c.WGPURenderPipelineDescriptor{
            .nextInChain = null,
            .label = "Render Pipeline",
            .layout = pipeline_layout,
            .vertex = vertex_state,
            .primitive = primitive_state,
            .depthStencil = &depth_stencil_state, // Attach depth/stencil state!
            .multisample = multisample_state,
            .fragment = &fragment_state,
        };

        const pipeline = c.wgpuDeviceCreateRenderPipeline(device, &pipeline_desc);
        if (pipeline == null) return error.RenderPipelineCreationFailed;
        return pipeline.?;
    }

    fn getNextSurfaceTextureView(self: *Application) !c.WGPUTextureView {
        return wgpu.getNextSurfaceTextureView(self.surface.?);
    }

    fn mainLoop(self: *Application) !void {
        std.debug.print("Entering main loop...\n", .{});
        std.debug.print("Watch the rotating 3D pyramid with correct depth ordering!\n\n", .{});

        while (c.glfwWindowShouldClose(self.window) == 0) {
            c.glfwPollEvents();

            // Update time uniform
            const time = @as(f32, @floatCast(c.glfwGetTime()));
            const time_offset = @offsetOf(MyUniforms, "time");
            c.wgpuQueueWriteBuffer(self.queue.?, self.uniform_buffer.?, time_offset, &time, @sizeOf(f32));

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

            const clear_color = c.WGPUColor{ .r = 0.05, .g = 0.05, .b = 0.05, .a = 1.0 };

            const color_attachment = c.WGPURenderPassColorAttachment{
                .nextInChain = null,
                .view = target_view,
                .depthSlice = c.WGPU_DEPTH_SLICE_UNDEFINED,
                .resolveTarget = null,
                .loadOp = c.WGPULoadOp_Clear,
                .storeOp = c.WGPUStoreOp_Store,
                .clearValue = clear_color,
            };

            // ===================================================================
            // DEPTH/STENCIL ATTACHMENT (NEW!)
            // ===================================================================

            const depth_stencil_attachment = c.WGPURenderPassDepthStencilAttachment{
                .view = self.depth_texture_view.?,
                .depthLoadOp = c.WGPULoadOp_Clear,
                .depthStoreOp = c.WGPUStoreOp_Store,
                .depthClearValue = 1.0, // Clear to maximum depth
                .depthReadOnly = 0, // Allow depth writes
                .stencilLoadOp = c.WGPULoadOp_Undefined,
                .stencilStoreOp = c.WGPUStoreOp_Undefined,
                .stencilClearValue = 0,
                .stencilReadOnly = 1, // Stencil unused
            };

            const render_pass_desc = c.WGPURenderPassDescriptor{
                .nextInChain = null,
                .label = "Render Pass",
                .colorAttachmentCount = 1,
                .colorAttachments = &color_attachment,
                .depthStencilAttachment = &depth_stencil_attachment, // Attach depth!
                .occlusionQuerySet = null,
                .timestampWrites = null,
            };

            const render_pass = c.wgpuCommandEncoderBeginRenderPass(encoder, &render_pass_desc);
            if (render_pass == null) {
                std.debug.print("Error: Failed to begin render pass!\n", .{});
                continue;
            }

            c.wgpuRenderPassEncoderSetPipeline(render_pass, self.pipeline.?);
            c.wgpuRenderPassEncoderSetBindGroup(render_pass, 0, self.bind_group.?, 0, null);

            c.wgpuRenderPassEncoderSetVertexBuffer(
                render_pass,
                0,
                self.vertex_buffer.?,
                0,
                5 * 6 * @sizeOf(f32),
            );

            c.wgpuRenderPassEncoderSetIndexBuffer(
                render_pass,
                self.index_buffer.?,
                c.WGPUIndexFormat_Uint16,
                0,
                18 * @sizeOf(u16),
            );

            c.wgpuRenderPassEncoderDrawIndexed(render_pass, self.index_count, 1, 0, 0, 0);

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

        if (self.depth_texture_view) |v| c.wgpuTextureViewRelease(v);
        if (self.depth_texture) |t| c.wgpuTextureRelease(t);
        if (self.bind_group) |bg| c.wgpuBindGroupRelease(bg);
        if (self.uniform_buffer) |buf| c.wgpuBufferRelease(buf);
        if (self.index_buffer) |buf| c.wgpuBufferRelease(buf);
        if (self.vertex_buffer) |buf| c.wgpuBufferRelease(buf);
        if (self.pipeline) |p| c.wgpuRenderPipelineRelease(p);
        if (self.queue) |q| c.wgpuQueueRelease(q);
        if (self.device) |d| c.wgpuDeviceRelease(d);
        if (self.adapter) |a| c.wgpuAdapterRelease(a);
        if (self.surface) |s| c.wgpuSurfaceRelease(s);
        if (self.instance) |i| c.wgpuInstanceRelease(i);
        if (self.window) |w| c.glfwDestroyWindow(w);

        c.glfwTerminate();
        std.debug.print("✓ Cleanup complete!\n", .{});
    }
};

pub fn main() !void {
    std.debug.print("Lesson 052: Depth Buffer\n", .{});
    std.debug.print("=========================\n\n", .{});

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var app = Application{};

    app.init(allocator) catch |err| {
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

    std.debug.print("\n=========================\n", .{});
    std.debug.print("Summary: What We Learned\n", .{});
    std.debug.print("=========================\n\n", .{});

    std.debug.print("Z-Buffer Algorithm:\n", .{});
    std.debug.print("  - Depth buffer tracks closest fragment per pixel\n", .{});
    std.debug.print("  - Fragments only render if depth < stored depth\n", .{});
    std.debug.print("  - Solves visibility problem in 3D rendering\n\n", .{});

    std.debug.print("Depth Texture:\n", .{});
    std.debug.print("  - Format: Depth24Plus (depth-specific format)\n", .{});
    std.debug.print("  - Size: Matches render target (640x480)\n", .{});
    std.debug.print("  - Usage: RenderAttachment\n", .{});
    std.debug.print("  - Aspect: DepthOnly (not color!)\n\n", .{});

    std.debug.print("Pipeline Configuration:\n", .{});
    std.debug.print("  - depthWriteEnabled: true\n", .{});
    std.debug.print("  - depthCompare: Less (closer fragments win)\n", .{});
    std.debug.print("  - Stencil disabled (masks = 0)\n\n", .{});

    std.debug.print("Render Pass:\n", .{});
    std.debug.print("  - depthClearValue: 1.0 (maximum distance)\n", .{});
    std.debug.print("  - depthLoadOp: Clear (reset each frame)\n", .{});
    std.debug.print("  - depthStoreOp: Store (save results)\n\n", .{});

    std.debug.print("Result:\n", .{});
    std.debug.print("  - ✓ Triangles now render in correct depth order!\n", .{});
    std.debug.print("  - ✓ No more visual artifacts from z-fighting\n\n", .{});

    std.debug.print("Next: Add transformation matrices for better 3D control!\n", .{});
}
