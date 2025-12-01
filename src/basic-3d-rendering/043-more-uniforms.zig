// Lesson 043: More Uniforms
//
// This lesson demonstrates how to organize multiple uniform values into a single struct,
// showing proper alignment, struct usage in shaders, and efficient uniform updates.
//
// Learning goals:
//   - Create uniform structs with multiple fields
//   - Understand struct alignment and padding requirements
//   - Use structs in both vertex and fragment shaders
//   - Update individual struct fields using offsets
//   - Share uniforms across shader stages
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/shader-uniforms/multiple-uniforms.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// WGSL shader source code with uniform struct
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
    \\// NEW: Uniform struct with multiple fields
    \\// IMPORTANT: Field order matters for alignment!
    \\// vec4f requires 16-byte alignment, so it must come first
    \\struct MyUniforms {
    \\    color: vec4f,  // 16 bytes, must be first
    \\    time: f32,     // 4 bytes
    \\    // Implicit padding: 12 bytes to align struct to 16 bytes
    \\}
    \\
    \\@group(0) @binding(0) var<uniform> uMyUniforms: MyUniforms;
    \\
    \\@vertex
    \\fn vs_main(in: VertexInput) -> VertexOutput {
    \\    var out: VertexOutput;
    \\
    \\    // Animate using time from the uniform struct
    \\    var offset = vec2f(0.0);
    \\    offset += 0.3 * vec2f(cos(uMyUniforms.time), sin(uMyUniforms.time));
    \\
    \\    out.position = vec4f(in.position + offset, 0.0, 1.0);
    \\    out.color = in.color;
    \\    return out;
    \\}
    \\
    \\@fragment
    \\fn fs_main(in: VertexOutput) -> @location(0) vec4f {
    \\    // Modulate vertex color with uniform color
    \\    let color = in.color * uMyUniforms.color.rgb;
    \\    return vec4f(color, 1.0);
    \\}
;

// Uniform structure (CPU-side)
// Must match the shader struct layout exactly!
const MyUniforms = extern struct {
    color: [4]f32, // vec4f in WGSL = 16 bytes
    time: f32, // f32 in WGSL = 4 bytes
    _pad: [3]f32, // Padding to align to 16 bytes (total: 32 bytes)

    // Verify alignment at compile time
    comptime {
        // Total size must be 32 bytes (16 for color + 4 for time + 12 for padding)
        if (@sizeOf(MyUniforms) != 32) {
            @compileError("MyUniforms size mismatch! Expected 32 bytes, got " ++ std.fmt.comptimePrint("{}", .{@sizeOf(MyUniforms)}));
        }
        // Must be aligned to 16 bytes
        if (@sizeOf(MyUniforms) % 16 != 0) {
            @compileError("MyUniforms must be aligned to 16 bytes!");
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

    // Uniform buffer and bind group
    uniform_buffer: ?c.WGPUBuffer = null,
    bind_group: ?c.WGPUBindGroup = null,

    // Initialize the application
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
            "Lesson 043: More Uniforms",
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

        // Create instance
        const instance = try wgpu.createInstance();
        self.instance = instance;

        // Create surface
        std.debug.print("Creating surface...\n", .{});
        const surface = try wgpu.createSurfaceForWindow(instance, window);
        self.surface = surface;
        std.debug.print("✓ Surface created!\n\n", .{});

        // Request adapter
        std.debug.print("Requesting adapter...\n", .{});
        const adapter = try wgpu.requestAdapter(instance, surface, c.WGPUPowerPreference_HighPerformance);
        self.adapter = adapter;
        std.debug.print("✓ Adapter acquired!\n\n", .{});

        // Request device
        std.debug.print("Requesting device...\n", .{});
        const device = try wgpu.requestDevice(adapter, "My Device");
        self.device = device;
        std.debug.print("✓ Device acquired!\n\n", .{});

        // Get the queue
        const queue = c.wgpuDeviceGetQueue(device);
        if (queue == null) {
            return error.QueueCreationFailed;
        }
        self.queue = queue;

        // ===================================================================
        // SURFACE CONFIGURATION
        // ===================================================================

        std.debug.print("Configuring surface...\n", .{});

        // Configure the surface and store the format
        const surface_format = try wgpu.configureSurface(surface, adapter, device, .{ .width = 640, .height = 480 });
        self.surface_format = surface_format;

        std.debug.print("  Using format: {}\n", .{surface_format});
        std.debug.print("✓ Surface configured!\n\n", .{});

        // ===================================================================
        // VERTEX & INDEX BUFFER CREATION
        // ===================================================================

        std.debug.print("Creating vertex and index buffers...\n\n", .{});

        // Define the 4 unique vertices of a square (position + color)
        const vertex_data = [_]f32{
            // x,     y,    r,    g,    b
            -0.5, -0.5, 1.0, 0.0, 0.0, // Vertex 0: Bottom-left, Red
            0.5, -0.5, 0.0, 1.0, 0.0, // Vertex 1: Bottom-right, Green
            0.5, 0.5, 0.0, 0.0, 1.0, // Vertex 2: Top-right, Blue
            -0.5, 0.5, 1.0, 1.0, 0.0, // Vertex 3: Top-left, Yellow
        };

        // Define the indices that form the 2 triangles
        const index_data = [_]u16{
            0, 1, 2, // First triangle
            0, 2, 3, // Second triangle
        };

        // Create and upload vertex buffer using utility function
        const vertex_buffer = try wgpu.createVertexBuffer(device, queue, &vertex_data, "Vertex Buffer");
        self.vertex_buffer = vertex_buffer;

        std.debug.print("✓ Vertex buffer created and uploaded! (size: {} bytes)\n", .{vertex_data.len * @sizeOf(f32)});

        // Create and upload index buffer using utility function
        const index_buffer = try wgpu.createIndexBuffer(device, queue, &index_data, "Index Buffer");
        self.index_buffer = index_buffer;
        self.index_count = index_data.len;

        std.debug.print("✓ Index buffer created and uploaded! (count: {})\n\n", .{self.index_count});

        // ===================================================================
        // UNIFORM BUFFER CREATION (MODIFIED!)
        // ===================================================================

        std.debug.print("Creating uniform buffer with struct...\n", .{});

        // Create a uniform buffer sized for our struct
        const uniform_buffer_desc = c.WGPUBufferDescriptor{
            .nextInChain = null,
            .label = "Uniform Buffer",
            .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Uniform,
            .size = @sizeOf(MyUniforms), // 32 bytes
            .mappedAtCreation = 0,
        };

        const uniform_buffer = c.wgpuDeviceCreateBuffer(device, &uniform_buffer_desc);
        if (uniform_buffer == null) {
            return error.UniformBufferCreationFailed;
        }
        self.uniform_buffer = uniform_buffer;

        std.debug.print("  Size: {} bytes (color: 16, time: 4, padding: 12)\n", .{@sizeOf(MyUniforms)});
        std.debug.print("  Color offset: {} bytes\n", .{@offsetOf(MyUniforms, "color")});
        std.debug.print("  Time offset: {} bytes\n", .{@offsetOf(MyUniforms, "time")});
        std.debug.print("✓ Uniform buffer created!\n\n", .{});

        // Initialize uniform data
        std.debug.print("Initializing uniform data...\n", .{});

        const initial_uniforms = MyUniforms{
            .color = [4]f32{ 1.0, 1.0, 1.0, 1.0 }, // White (no color modulation initially)
            .time = 0.0,
            ._pad = [3]f32{ 0.0, 0.0, 0.0 },
        };

        c.wgpuQueueWriteBuffer(
            queue,
            uniform_buffer,
            0,
            &initial_uniforms,
            @sizeOf(MyUniforms),
        );

        std.debug.print("✓ Uniform data initialized!\n\n", .{});

        // ===================================================================
        // BIND GROUP CREATION
        // ===================================================================

        std.debug.print("Creating bind group...\n", .{});

        // Step 1: Create the bind group layout
        const bind_group_layout = try self.createBindGroupLayout(device);
        defer c.wgpuBindGroupLayoutRelease(bind_group_layout);

        std.debug.print("  ✓ Bind group layout created\n", .{});

        // Step 2: Create the bind group
        const bind_group = try self.createBindGroup(device, bind_group_layout);
        self.bind_group = bind_group;

        std.debug.print("✓ Bind group created!\n\n", .{});

        // ===================================================================
        // RENDER PIPELINE CREATION
        // ===================================================================

        std.debug.print("Creating render pipeline...\n", .{});

        // Step 1: Create shader module from WGSL source
        const shader_module = try self.createShaderModule(device);
        defer c.wgpuShaderModuleRelease(shader_module);

        std.debug.print("  ✓ Shader module created\n", .{});

        // Step 2: Configure the render pipeline
        const pipeline = try self.createRenderPipeline(device, shader_module, bind_group_layout);
        self.pipeline = pipeline;

        std.debug.print("✓ Render pipeline created!\n\n", .{});
    }

    // Create a bind group layout (MODIFIED: now visible to both vertex and fragment shaders!)
    fn createBindGroupLayout(self: *Application, device: c.WGPUDevice) !c.WGPUBindGroupLayout {
        _ = self;

        // Define the layout for our uniform buffer
        const binding_layout = c.WGPUBindGroupLayoutEntry{
            .nextInChain = null,
            .binding = 0,
            // NEW: Visible to BOTH vertex and fragment shaders!
            .visibility = c.WGPUShaderStage_Vertex | c.WGPUShaderStage_Fragment,
            .buffer = .{
                .nextInChain = null,
                .type = c.WGPUBufferBindingType_Uniform,
                .hasDynamicOffset = 0,
                .minBindingSize = @sizeOf(MyUniforms), // Size of our struct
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
            .label = "Uniform Bind Group Layout",
            .entryCount = 1,
            .entries = &binding_layout,
        };

        const layout = c.wgpuDeviceCreateBindGroupLayout(device, &layout_desc);
        if (layout == null) {
            return error.BindGroupLayoutCreationFailed;
        }

        return layout.?;
    }

    // Create a bind group
    fn createBindGroup(self: *Application, device: c.WGPUDevice, layout: c.WGPUBindGroupLayout) !c.WGPUBindGroup {
        // Define the actual binding to our uniform buffer
        const binding = c.WGPUBindGroupEntry{
            .nextInChain = null,
            .binding = 0,
            .buffer = self.uniform_buffer.?,
            .offset = 0,
            .size = @sizeOf(MyUniforms), // Full struct size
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

    // Create a shader module from WGSL source
    fn createShaderModule(self: *Application, device: c.WGPUDevice) !c.WGPUShaderModule {
        _ = self;
        return wgpu.createShaderModule(device, shader_source, "Uniform Struct Shader");
    }

    // Create the render pipeline with uniform support
    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule, bind_group_layout: c.WGPUBindGroupLayout) !c.WGPURenderPipeline {
        // ===================================================================
        // VERTEX STATE
        // ===================================================================

        // Define vertex attributes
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

        // ===================================================================
        // PRIMITIVE STATE
        // ===================================================================

        const primitive_state = c.WGPUPrimitiveState{
            .nextInChain = null,
            .topology = c.WGPUPrimitiveTopology_TriangleList,
            .stripIndexFormat = c.WGPUIndexFormat_Undefined,
            .frontFace = c.WGPUFrontFace_CCW,
            .cullMode = c.WGPUCullMode_None,
        };

        // ===================================================================
        // FRAGMENT STATE
        // ===================================================================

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

        // ===================================================================
        // MULTISAMPLE STATE
        // ===================================================================

        const multisample_state = c.WGPUMultisampleState{
            .nextInChain = null,
            .count = 1,
            .mask = ~@as(u32, 0),
            .alphaToCoverageEnabled = 0,
        };

        // ===================================================================
        // PIPELINE LAYOUT
        // ===================================================================

        const pipeline_layout_desc = c.WGPUPipelineLayoutDescriptor{
            .nextInChain = null,
            .label = "Square Pipeline Layout",
            .bindGroupLayoutCount = 1,
            .bindGroupLayouts = &bind_group_layout,
        };

        const pipeline_layout = c.wgpuDeviceCreatePipelineLayout(device, &pipeline_layout_desc);
        if (pipeline_layout == null) {
            return error.PipelineLayoutCreationFailed;
        }
        defer c.wgpuPipelineLayoutRelease(pipeline_layout);

        // ===================================================================
        // RENDER PIPELINE DESCRIPTOR
        // ===================================================================

        const pipeline_desc = c.WGPURenderPipelineDescriptor{
            .nextInChain = null,
            .label = "Square Render Pipeline",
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

    // Get the next surface texture view for rendering
    fn getNextSurfaceTextureView(self: *Application) !c.WGPUTextureView {
        return wgpu.getNextSurfaceTextureView(self.surface.?);
    }

    // Main application loop
    fn mainLoop(self: *Application) !void {
        std.debug.print("Entering main loop...\n", .{});
        std.debug.print("(Close the window to exit)\n\n", .{});
        std.debug.print("Watch the animated square with color modulation!\n\n", .{});

        while (c.glfwWindowShouldClose(self.window) == 0) {
            c.glfwPollEvents();

            // ===================================================================
            // UPDATE UNIFORM BUFFER (MODIFIED!)
            // ===================================================================

            // Get current time
            const time = @as(f32, @floatCast(c.glfwGetTime()));

            // Option 1: Update just the time field using offset
            // This is more efficient than updating the entire struct!
            const time_offset = @offsetOf(MyUniforms, "time");
            c.wgpuQueueWriteBuffer(
                self.queue.?,
                self.uniform_buffer.?,
                time_offset, // Write at the time field offset (16 bytes)
                &time,
                @sizeOf(f32), // Only 4 bytes
            );

            // Option 2: Update color field periodically (example - normally you'd do this less often)
            // Pulsating color effect: oscillate between white and a tinted color
            const color_phase = @sin(time * 0.5); // -1.0 to 1.0
            const color = [4]f32{
                1.0,
                0.5 + color_phase * 0.5, // Oscillate green channel
                0.5 + color_phase * 0.5, // Oscillate blue channel
                1.0,
            };

            const color_offset = @offsetOf(MyUniforms, "color");
            c.wgpuQueueWriteBuffer(
                self.queue.?,
                self.uniform_buffer.?,
                color_offset, // Write at the color field offset (0 bytes)
                &color,
                @sizeOf([4]f32), // 16 bytes
            );

            // Get the next target texture view
            const target_view = self.getNextSurfaceTextureView() catch |err| {
                std.debug.print("Error getting surface texture view: {}\n", .{err});
                continue;
            };
            defer c.wgpuTextureViewRelease(target_view);

            // Create a command encoder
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

            // ===================================================================
            // RENDER PASS
            // ===================================================================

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

            // Set the pipeline
            c.wgpuRenderPassEncoderSetPipeline(render_pass, self.pipeline.?);

            // Bind the uniform buffer via the bind group
            c.wgpuRenderPassEncoderSetBindGroup(
                render_pass,
                0,
                self.bind_group.?,
                0,
                null,
            );

            // Bind vertex buffer
            c.wgpuRenderPassEncoderSetVertexBuffer(
                render_pass,
                0,
                self.vertex_buffer.?,
                0,
                4 * 5 * @sizeOf(f32),
            );

            // Set the index buffer
            c.wgpuRenderPassEncoderSetIndexBuffer(
                render_pass,
                self.index_buffer.?,
                c.WGPUIndexFormat_Uint16,
                0,
                6 * @sizeOf(u16),
            );

            // Draw indexed
            c.wgpuRenderPassEncoderDrawIndexed(render_pass, self.index_count, 1, 0, 0, 0);

            c.wgpuRenderPassEncoderEnd(render_pass);
            c.wgpuRenderPassEncoderRelease(render_pass);

            // Submit commands to GPU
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

            // Present the result
            c.wgpuSurfacePresent(self.surface.?);
        }

        std.debug.print("\nWindow closed by user.\n", .{});
    }

    // Cleanup resources
    fn terminate(self: *Application) void {
        std.debug.print("Cleaning up...\n", .{});

        // Release bind group
        if (self.bind_group) |bind_group| {
            c.wgpuBindGroupRelease(bind_group);
        }

        // Release uniform buffer
        if (self.uniform_buffer) |buffer| {
            c.wgpuBufferRelease(buffer);
        }

        // Release index buffer
        if (self.index_buffer) |buffer| {
            c.wgpuBufferRelease(buffer);
        }

        // Release vertex buffer
        if (self.vertex_buffer) |buffer| {
            c.wgpuBufferRelease(buffer);
        }

        // Release pipeline
        if (self.pipeline) |pipeline| {
            c.wgpuRenderPipelineRelease(pipeline);
        }

        // Release WebGPU resources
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

        // Destroy the window
        if (self.window) |window| {
            c.glfwDestroyWindow(window);
        }

        // Terminate GLFW
        c.glfwTerminate();

        std.debug.print("✓ Cleanup complete!\n", .{});
    }
};

pub fn main() !void {
    std.debug.print("Lesson 043: More Uniforms\n", .{});
    std.debug.print("==========================\n\n", .{});

    // ===================================================================
    // WHAT'S NEW IN THIS LESSON
    // ===================================================================

    // This lesson shows how to organize multiple uniform values into a STRUCT!
    //
    // Key concepts:
    //
    // 1. UNIFORM STRUCTS
    //    - Bundle related uniform values together
    //    - Single binding for multiple values
    //    - More organized than separate uniforms
    //    - Matches how data is organized in shaders
    //
    // 2. ALIGNMENT AND PADDING
    //    - Struct fields must be aligned to their size
    //    - vec4f (16 bytes) requires 16-byte alignment → must come first!
    //    - f32 (4 bytes) requires 4-byte alignment
    //    - Total struct size must be multiple of 16 bytes
    //    - Add explicit padding to meet alignment requirements
    //
    // 3. STRUCT LAYOUT (CPU vs GPU)
    //    - CPU struct must EXACTLY match GPU struct layout
    //    - Use 'extern struct' in Zig to match C layout
    //    - Verify size/alignment at compile time with comptime checks
    //    - Use @offsetOf() to find field offsets
    //
    // 4. PARTIAL UPDATES
    //    - Can update individual struct fields using offsets
    //    - More efficient than updating entire struct
    //    - Use @offsetOf(MyUniforms, "field_name") to get offset
    //    - Write only the bytes that changed
    //
    // 5. SHADER STAGE VISIBILITY
    //    - Uniforms can be visible to multiple shader stages
    //    - Use bitwise OR: Vertex | Fragment
    //    - Share data across vertex and fragment shaders
    //    - Reduces redundant uniform definitions
    //
    // Memory layout example:
    //   Offset 0-15:  color (vec4f) = 16 bytes
    //   Offset 16-19: time (f32)    = 4 bytes
    //   Offset 20-31: padding       = 12 bytes
    //   Total:                        32 bytes (aligned to 16)
    //
    // Update strategies:
    //   1. Update entire struct: writeBuffer(0, &struct, sizeof(struct))
    //   2. Update single field:  writeBuffer(offset, &field, sizeof(field))
    //   3. Update multiple fields individually (shown in this example)
    //
    // Shader struct:
    //   struct MyUniforms {
    //       color: vec4f,  // Must be first (largest alignment)
    //       time: f32,
    //   }

    var app = Application{};

    // Initialize everything
    app.init() catch |err| {
        std.debug.print("Error during initialization: {}\n", .{err});
        app.terminate();
        return err;
    };

    // Run the main loop
    app.mainLoop() catch |err| {
        std.debug.print("Error in main loop: {}\n", .{err});
        app.terminate();
        return err;
    };

    // Clean up
    app.terminate();

    // ===================================================================
    // WHAT WE LEARNED
    // ===================================================================

    std.debug.print("\n========================\n", .{});
    std.debug.print("Summary: What We Learned\n", .{});
    std.debug.print("========================\n\n", .{});

    std.debug.print("Uniform Structs:\n", .{});
    std.debug.print("  - Organize multiple uniforms together\n", .{});
    std.debug.print("  - Single binding for related data\n", .{});
    std.debug.print("  - Cleaner shader code\n", .{});
    std.debug.print("  - More maintainable\n\n", .{});

    std.debug.print("Alignment Requirements:\n", .{});
    std.debug.print("  - vec4f (16 bytes) → 16-byte alignment\n", .{});
    std.debug.print("  - f32 (4 bytes) → 4-byte alignment\n", .{});
    std.debug.print("  - Order fields by size (largest first)\n", .{});
    std.debug.print("  - Total size must be multiple of 16\n\n", .{});

    std.debug.print("CPU-GPU Struct Matching:\n", .{});
    std.debug.print("  - Use 'extern struct' in Zig\n", .{});
    std.debug.print("  - Add explicit padding fields\n", .{});
    std.debug.print("  - Verify with comptime checks\n", .{});
    std.debug.print("  - Use @offsetOf() for field access\n\n", .{});

    std.debug.print("Partial Updates:\n", .{});
    std.debug.print("  - Update only changed fields\n", .{});
    std.debug.print("  - Use @offsetOf() to find field position\n", .{});
    std.debug.print("  - More efficient than full struct updates\n", .{});
    std.debug.print("  - Good for frequently changing values\n\n", .{});

    std.debug.print("Shader Visibility:\n", .{});
    std.debug.print("  - Vertex | Fragment for both stages\n", .{});
    std.debug.print("  - Share uniforms across shaders\n", .{});
    std.debug.print("  - Reduces redundant definitions\n", .{});
    std.debug.print("  - Access same data in VS and FS\n\n", .{});

    std.debug.print("Next Steps:\n", .{});
    std.debug.print("  - Add more complex struct hierarchies\n", .{});
    std.debug.print("  - Use arrays in uniform structs\n", .{});
    std.debug.print("  - Implement transformation matrices\n", .{});
    std.debug.print("  - Move to 3D rendering!\n\n", .{});
}
