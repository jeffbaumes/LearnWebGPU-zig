// Lesson 039: A First Uniform
//
// This lesson adds a uniform buffer to pass dynamic data (time) to the shader,
// demonstrating how to create uniform buffers, bind groups, and update uniforms each frame.
//
// Learning goals:
//   - Create uniform buffers with Uniform usage flag
//   - Understand alignment requirements for uniforms
//   - Create bind group layouts to declare shader resources
//   - Create bind groups to bind actual resources
//   - Update uniform data each frame using writeBuffer
//   - Use uniforms in shaders for animation
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/shader-uniforms/a-first-uniform.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// WGSL shader source code with uniform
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
    \\// NEW: Uniform variable for animation
    \\@group(0) @binding(0) var<uniform> uTime: f32;
    \\
    \\@vertex
    \\fn vs_main(in: VertexInput) -> VertexOutput {
    \\    var out: VertexOutput;
    \\
    \\    // NEW: Animate the geometry using the time uniform
    \\    var offset = vec2f(0.0);
    \\    offset += 0.3 * vec2f(cos(uTime), sin(uTime));
    \\
    \\    out.position = vec4f(in.position + offset, 0.0, 1.0);
    \\    out.color = in.color;
    \\    return out;
    \\}
    \\
    \\@fragment
    \\fn fs_main(in: VertexOutput) -> @location(0) vec4f {
    \\    return vec4f(in.color, 1.0);
    \\}
;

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

    // NEW: Uniform buffer and bind group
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
            "Lesson 039: A First Uniform",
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
        // UNIFORM BUFFER CREATION (NEW!)
        // ===================================================================

        std.debug.print("Creating uniform buffer...\n", .{});

        // IMPORTANT: Uniform buffers have alignment requirements!
        // Even though we only need 1 float (4 bytes), we must allocate 4 floats (16 bytes)
        // because WebGPU requires uniform buffer bindings to be aligned to 16 bytes.
        //
        // The buffer will contain:
        //   [0]: uTime (our actual data)
        //   [1-3]: padding (required for alignment)

        const uniform_buffer_desc = c.WGPUBufferDescriptor{
            .nextInChain = null,
            .label = "Uniform Buffer",
            .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Uniform,
            .size = 4 * @sizeOf(f32), // 16 bytes (1 float + 3 padding)
            .mappedAtCreation = 0,
        };

        const uniform_buffer = c.wgpuDeviceCreateBuffer(device, &uniform_buffer_desc);
        if (uniform_buffer == null) {
            return error.UniformBufferCreationFailed;
        }
        self.uniform_buffer = uniform_buffer;

        std.debug.print("  Size: {} bytes (1 float + 3 padding for alignment)\n", .{4 * @sizeOf(f32)});
        std.debug.print("✓ Uniform buffer created!\n\n", .{});

        // ===================================================================
        // BIND GROUP CREATION (NEW!)
        // ===================================================================

        std.debug.print("Creating bind group...\n", .{});

        // Step 1: Create the bind group layout
        // This describes what resources the shader expects
        const bind_group_layout = try self.createBindGroupLayout(device);
        defer c.wgpuBindGroupLayoutRelease(bind_group_layout);

        std.debug.print("  ✓ Bind group layout created\n", .{});

        // Step 2: Create the bind group
        // This binds the actual uniform buffer to the layout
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

        // Step 2: Configure the render pipeline (now includes bind group layout)
        const pipeline = try self.createRenderPipeline(device, shader_module, bind_group_layout);
        self.pipeline = pipeline;

        std.debug.print("✓ Render pipeline created!\n\n", .{});
    }

    // Create a bind group layout (NEW!)
    fn createBindGroupLayout(self: *Application, device: c.WGPUDevice) !c.WGPUBindGroupLayout {
        _ = self;

        // Define the layout for our uniform buffer
        const binding_layout = c.WGPUBindGroupLayoutEntry{
            .nextInChain = null,
            .binding = 0, // Matches @binding(0) in shader
            .visibility = c.WGPUShaderStage_Vertex, // Used in vertex shader
            .buffer = .{
                .nextInChain = null,
                .type = c.WGPUBufferBindingType_Uniform,
                .hasDynamicOffset = 0,
                .minBindingSize = 4 * @sizeOf(f32), // Size of our uniform data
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

    // Create a bind group (NEW!)
    fn createBindGroup(self: *Application, device: c.WGPUDevice, layout: c.WGPUBindGroupLayout) !c.WGPUBindGroup {
        // Define the actual binding to our uniform buffer
        const binding = c.WGPUBindGroupEntry{
            .nextInChain = null,
            .binding = 0, // Matches @binding(0) in shader
            .buffer = self.uniform_buffer.?,
            .offset = 0,
            .size = 4 * @sizeOf(f32),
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
        return wgpu.createShaderModule(device, shader_source, "Animated Square Shader");
    }

    // Create the render pipeline with uniform support (MODIFIED!)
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
        // PIPELINE LAYOUT (MODIFIED!)
        // ===================================================================

        // Now we include the bind group layout for our uniform!
        const pipeline_layout_desc = c.WGPUPipelineLayoutDescriptor{
            .nextInChain = null,
            .label = "Square Pipeline Layout",
            .bindGroupLayoutCount = 1, // NEW: We have 1 bind group layout
            .bindGroupLayouts = &bind_group_layout, // NEW: Pass the layout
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
        std.debug.print("Watch the animated square move in a circle!\n\n", .{});

        while (c.glfwWindowShouldClose(self.window) == 0) {
            c.glfwPollEvents();

            // ===================================================================
            // UPDATE UNIFORM BUFFER (NEW!)
            // ===================================================================

            // Get current time and write it to the uniform buffer
            const time = @as(f32, @floatCast(c.glfwGetTime()));

            // Write the time value to the uniform buffer
            // Only writing 1 float (4 bytes), the rest stays as padding
            c.wgpuQueueWriteBuffer(
                self.queue.?,
                self.uniform_buffer.?,
                0, // offset
                &time, // data
                @sizeOf(f32), // size (just 1 float)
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
            // RENDER PASS WITH UNIFORM BINDING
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

            // ===================================================================
            // BIND THE UNIFORM (NEW!)
            // ===================================================================

            // Bind the uniform buffer via the bind group
            // Group 0 matches @group(0) in the shader
            c.wgpuRenderPassEncoderSetBindGroup(
                render_pass,
                0, // group index (matches @group(0))
                self.bind_group.?,
                0, // dynamic offset count
                null, // dynamic offsets
            );

            // Bind vertex buffer
            c.wgpuRenderPassEncoderSetVertexBuffer(
                render_pass,
                0,
                self.vertex_buffer.?,
                0,
                4 * 5 * @sizeOf(f32), // 4 vertices * 5 floats each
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

        // Release bind group (NEW!)
        if (self.bind_group) |bind_group| {
            c.wgpuBindGroupRelease(bind_group);
        }

        // Release uniform buffer (NEW!)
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
    std.debug.print("Lesson 039: A First Uniform\n", .{});
    std.debug.print("==========================\n\n", .{});

    // ===================================================================
    // WHAT'S NEW IN THIS LESSON
    // ===================================================================

    // This lesson introduces UNIFORM BUFFERS - a way to pass data from CPU to GPU!
    //
    // Key concepts:
    //
    // 1. UNIFORM BUFFERS
    //    - Special GPU buffers for read-only shader data
    //    - Created with BufferUsage_Uniform flag
    //    - Can be updated each frame with writeBuffer()
    //    - Accessed in shaders via var<uniform>
    //
    // 2. ALIGNMENT REQUIREMENTS
    //    - Uniform buffers must be aligned to 16 bytes
    //    - Even if we only need 1 float (4 bytes), we allocate 16 bytes
    //    - This is a hardware requirement for efficient GPU access
    //    - Extra space is just padding (unused but necessary)
    //
    // 3. BIND GROUP LAYOUTS
    //    - Describe what resources the shader expects
    //    - Specify binding indices (@binding(0))
    //    - Specify shader stages (Vertex, Fragment, or both)
    //    - Specify resource types (Uniform, Storage, Texture, etc.)
    //    - Created once, used when creating pipeline
    //
    // 4. BIND GROUPS
    //    - Connect actual resources to the layout
    //    - Bind the uniform buffer to binding 0
    //    - Can be updated per frame (different data)
    //    - Set via setBindGroup() during rendering
    //
    // 5. UPDATING UNIFORMS
    //    - Use writeBuffer() to update uniform data
    //    - Can be done every frame for animation
    //    - Very efficient - no need to recreate buffers
    //    - GPU reads the latest data each draw call
    //
    // Data flow:
    //   1. CPU: Get current time
    //   2. CPU: writeBuffer() to update uniform
    //   3. CPU: Begin render pass
    //   4. CPU: setBindGroup() to bind uniform
    //   5. GPU: Read uTime in vertex shader
    //   6. GPU: Calculate animated position
    //   7. GPU: Render frame
    //   8. Repeat!
    //
    // Shader usage:
    //   @group(0) @binding(0) var<uniform> uTime: f32;
    //
    //   This declares:
    //     - Group 0 (first bind group)
    //     - Binding 0 (first binding in that group)
    //     - Uniform variable (read-only from GPU)
    //     - Type f32 (single float)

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

    std.debug.print("Uniform Buffers:\n", .{});
    std.debug.print("  - Read-only GPU buffers for shader data\n", .{});
    std.debug.print("  - Created with BufferUsage_Uniform flag\n", .{});
    std.debug.print("  - Must be aligned to 16 bytes\n", .{});
    std.debug.print("  - Updated with writeBuffer()\n\n", .{});

    std.debug.print("Bind Group Layouts:\n", .{});
    std.debug.print("  - Describe shader resource requirements\n", .{});
    std.debug.print("  - Specify binding indices and types\n", .{});
    std.debug.print("  - Specify shader stage visibility\n", .{});
    std.debug.print("  - Used when creating pipeline\n\n", .{});

    std.debug.print("Bind Groups:\n", .{});
    std.debug.print("  - Connect actual resources to layouts\n", .{});
    std.debug.print("  - Bind buffers, textures, samplers\n", .{});
    std.debug.print("  - Set with setBindGroup() during rendering\n", .{});
    std.debug.print("  - Can be swapped per frame\n\n", .{});

    std.debug.print("Alignment:\n", .{});
    std.debug.print("  - Uniform buffers: 16-byte alignment\n", .{});
    std.debug.print("  - Padding required even if not used\n", .{});
    std.debug.print("  - Hardware requirement for performance\n", .{});
    std.debug.print("  - 1 float → 16 bytes (4 floats)\n\n", .{});

    std.debug.print("Animation Pattern:\n", .{});
    std.debug.print("  - Update uniform each frame\n", .{});
    std.debug.print("  - Shader reads uniform value\n", .{});
    std.debug.print("  - Calculate dynamic positions\n", .{});
    std.debug.print("  - Creates smooth animation\n\n", .{});

    std.debug.print("Next Steps:\n", .{});
    std.debug.print("  - Add more complex uniform structures\n", .{});
    std.debug.print("  - Use multiple bind groups\n", .{});
    std.debug.print("  - Pass transformation matrices\n", .{});
    std.debug.print("  - Implement 3D transformations\n\n", .{});
}
