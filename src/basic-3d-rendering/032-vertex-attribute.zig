// Lesson 03: A First Vertex Attribute
//
// Replace hardcoded vertex positions with real vertex data stored in a GPU buffer.
// This lesson introduces vertex attributes and buffer layouts.
//
// Learning goals:
//   - Create vertex buffers with Vertex usage flag
//   - Define vertex buffer layouts (stride, step mode)
//   - Configure vertex attributes (location, format, offset)
//   - Pass vertex data from buffers to shaders via @location
//   - Understand the connection between buffer layout and shader inputs
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/input-geometry/a-first-vertex-attribute.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// WGSL shader source code
// Note: The vertex shader now takes position as an INPUT via @location(0)
// instead of using hardcoded positions with @builtin(vertex_index)
const shader_source =
    \\@vertex
    \\fn vs_main(@location(0) in_vertex_position: vec2f) -> @builtin(position) vec4f {
    \\    return vec4f(in_vertex_position, 0.0, 1.0);
    \\}
    \\
    \\@fragment
    \\fn fs_main() -> @location(0) vec4f {
    \\    return vec4f(0.0, 0.4, 1.0, 1.0);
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
            "Lesson 03: A First Vertex Attribute",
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

        std.debug.print("✓ Surface configured!\n\n", .{});

        // ===================================================================
        // VERTEX BUFFER CREATION (NEW!)
        // ===================================================================

        std.debug.print("Creating vertex buffer...\n", .{});

        // Define vertex data: triangle vertices as 2D positions
        const vertex_data = [_]f32{
            -0.5, -0.5, // Vertex 0
            0.5, -0.5, // Vertex 1
            0.0, 0.5, // Vertex 2
            -0.5, -1.0, // Vertex 0
            0.5, -1.0, // Vertex 1
            0.0, 0.0, // Vertex 2
        };

        std.debug.print("  Vertex data:\n", .{});
        std.debug.print("    Vertex 0: ({d}, {d})\n", .{ vertex_data[0], vertex_data[1] });
        std.debug.print("    Vertex 1: ({d}, {d})\n", .{ vertex_data[2], vertex_data[3] });
        std.debug.print("    Vertex 2: ({d}, {d})\n", .{ vertex_data[4], vertex_data[5] });

        // Create and upload vertex buffer using utility function
        const vertex_buffer = try wgpu.createVertexBuffer(device, queue, &vertex_data, "Vertex Buffer");
        self.vertex_buffer = vertex_buffer;

        std.debug.print("✓ Vertex buffer created and uploaded! (size: {} bytes)\n\n", .{vertex_data.len * @sizeOf(f32)});

        // ===================================================================
        // RENDER PIPELINE CREATION (MODIFIED!)
        // ===================================================================

        std.debug.print("Creating render pipeline...\n", .{});

        // Step 1: Create shader module from WGSL source
        const shader_module = try self.createShaderModule(device);
        defer c.wgpuShaderModuleRelease(shader_module);

        std.debug.print("  ✓ Shader module created\n", .{});

        // Step 2: Configure the render pipeline with vertex attribute layout
        const pipeline = try self.createRenderPipeline(device, shader_module);
        self.pipeline = pipeline;

        std.debug.print("✓ Render pipeline created!\n\n", .{});
    }

    // Create a shader module from WGSL source
    fn createShaderModule(self: *Application, device: c.WGPUDevice) !c.WGPUShaderModule {
        _ = self;
        return wgpu.createShaderModule(device, shader_source, "Triangle Shader");
    }

    // Create the render pipeline with vertex buffer layout
    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule) !c.WGPURenderPipeline {
        // ===================================================================
        // VERTEX STATE (MODIFIED!)
        // ===================================================================

        // Define the vertex attribute for position
        // This describes how to extract position data from the vertex buffer
        const position_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 0, // Matches @location(0) in shader
            .format = c.WGPUVertexFormat_Float32x2, // vec2f = 2 floats
            .offset = 0, // Position starts at byte 0
        };

        // Define the vertex buffer layout
        // This describes the structure of data in the vertex buffer
        const vertex_buffer_layout = c.WGPUVertexBufferLayout{
            .arrayStride = 2 * @sizeOf(f32), // 2 floats per vertex
            .stepMode = c.WGPUVertexStepMode_Vertex, // Advance per vertex (not per instance)
            .attributeCount = 1,
            .attributes = &position_attrib,
        };

        std.debug.print("  Vertex buffer layout:\n", .{});
        std.debug.print("    arrayStride: {} bytes\n", .{vertex_buffer_layout.arrayStride});
        std.debug.print("    stepMode: Vertex\n", .{});
        std.debug.print("    attributeCount: 1\n", .{});
        std.debug.print("  Vertex attribute 0:\n", .{});
        std.debug.print("    shaderLocation: 0\n", .{});
        std.debug.print("    format: Float32x2 (vec2f)\n", .{});
        std.debug.print("    offset: 0\n", .{});

        const vertex_state = c.WGPUVertexState{
            .nextInChain = null,
            .module = shader_module,
            .entryPoint = "vs_main",
            .constantCount = 0,
            .constants = null,
            .bufferCount = 1, // We now have 1 vertex buffer!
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
            .label = "Triangle Pipeline Layout",
            .bindGroupLayoutCount = 0,
            .bindGroupLayouts = null,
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
            .label = "Triangle Render Pipeline",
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

        while (c.glfwWindowShouldClose(self.window) == 0) {
            c.glfwPollEvents();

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
            // RENDER PASS WITH VERTEX BUFFER BINDING (MODIFIED!)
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
            // BIND THE VERTEX BUFFER (NEW!)
            // ===================================================================

            // Bind our vertex buffer to slot 0
            // This connects the buffer to the vertex buffer layout we defined
            c.wgpuRenderPassEncoderSetVertexBuffer(
                render_pass,
                0, // slot index (matches the buffer index in pipeline)
                self.vertex_buffer.?,
                0, // offset in buffer
                6 * 2 * @sizeOf(f32), // size (3 vertices * 2 floats each)
            );

            // ===================================================================

            // Draw 3 vertices
            // The vertex shader will now receive data from the vertex buffer!
            c.wgpuRenderPassEncoderDraw(render_pass, 6, 1, 0, 0);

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
    std.debug.print("Lesson 03: A First Vertex Attribute\n", .{});
    std.debug.print("====================================\n\n", .{});

    // ===================================================================
    // WHAT'S NEW IN THIS LESSON
    // ===================================================================

    // This lesson introduces VERTEX ATTRIBUTES - the proper way to pass
    // vertex data from CPU to GPU shaders.
    //
    // Key concepts:
    //
    // 1. VERTEX BUFFER
    //    - Created with BufferUsage_Vertex flag
    //    - Stores vertex data in GPU memory
    //    - Uploaded using queue.writeBuffer()
    //
    // 2. VERTEX ATTRIBUTE
    //    - Describes how to interpret data in the vertex buffer
    //    - shaderLocation: Matches @location(N) in shader
    //    - format: Data type (Float32x2 = vec2f, Float32x3 = vec3f, etc.)
    //    - offset: Where this attribute starts within each vertex
    //
    // 3. VERTEX BUFFER LAYOUT
    //    - arrayStride: Total bytes per vertex
    //    - stepMode: Vertex (advance per vertex) or Instance (per instance)
    //    - attributes: Array of vertex attribute descriptors
    //
    // 4. SHADER CONNECTION
    //    - Shader uses @location(N) to receive vertex attributes
    //    - The location must match the shaderLocation in the pipeline
    //    - Format must match (Float32x2 -> vec2f, Float32x3 -> vec3f, etc.)
    //
    // Instead of hardcoding vertex positions in the shader, we now:
    //   1. Store positions in a GPU buffer
    //   2. Define how to interpret the buffer (layout + attributes)
    //   3. Bind the buffer during rendering
    //   4. Shader receives data via @location(0)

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

    std.debug.print("\n====================================\n", .{});
    std.debug.print("Summary: What We Learned\n", .{});
    std.debug.print("====================================\n\n", .{});

    std.debug.print("Vertex Buffers:\n", .{});
    std.debug.print("  - Store vertex data in GPU memory\n", .{});
    std.debug.print("  - Created with BufferUsage_Vertex flag\n", .{});
    std.debug.print("  - Uploaded with queue.writeBuffer()\n", .{});
    std.debug.print("  - Bound with renderPass.setVertexBuffer()\n\n", .{});

    std.debug.print("Vertex Attributes:\n", .{});
    std.debug.print("  - Describe how to interpret buffer data\n", .{});
    std.debug.print("  - Connect to shader via shaderLocation and @location(N)\n", .{});
    std.debug.print("  - Format specifies data type (Float32x2, Float32x3, etc.)\n", .{});
    std.debug.print("  - Offset specifies where attribute starts in vertex\n\n", .{});

    std.debug.print("Vertex Buffer Layout:\n", .{});
    std.debug.print("  - arrayStride: bytes per vertex\n", .{});
    std.debug.print("  - stepMode: how to advance (Vertex or Instance)\n", .{});
    std.debug.print("  - attributes: array of attribute descriptors\n\n", .{});

    std.debug.print("The Pipeline:\n", .{});
    std.debug.print("  1. Define vertex data (CPU)\n", .{});
    std.debug.print("  2. Create buffer and upload data (GPU memory)\n", .{});
    std.debug.print("  3. Define buffer layout in pipeline\n", .{});
    std.debug.print("  4. Bind buffer during rendering\n", .{});
    std.debug.print("  5. Shader receives data via @location\n\n", .{});

    std.debug.print("Next Steps:\n", .{});
    std.debug.print("  - Add more attributes (colors, normals, texture coords)\n", .{});
    std.debug.print("  - Learn about multiple vertex buffers\n", .{});
    std.debug.print("  - Use index buffers for efficient geometry\n\n", .{});

    std.debug.print("Next: Multiple attributes in 04-multiple-attributes.zig\n", .{});
}
