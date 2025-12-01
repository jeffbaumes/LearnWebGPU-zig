// Lesson 04: Multiple Attributes
//
// Add multiple vertex attributes (position AND color) to make more interesting geometry.
// This lesson demonstrates interleaved vertex data and attribute interpolation.
//
// Learning goals:
//   - Define multiple vertex attributes in a single buffer
//   - Use interleaved data layout (position, color, position, color, ...)
//   - Configure attribute offsets and formats
//   - Pass data from vertex shader to fragment shader via structs
//   - Understand how the rasterizer interpolates attributes across triangles
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/input-geometry/multiple-attributes.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// WGSL shader source code
// Note: We now use STRUCTS for vertex input/output to handle multiple attributes!
// The vertex shader receives position AND color, then passes color to fragment shader.
// The rasterizer automatically INTERPOLATES the color across the triangle.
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
    \\@vertex
    \\fn vs_main(in: VertexInput) -> VertexOutput {
    \\    var out: VertexOutput;
    \\    out.position = vec4f(in.position, 0.0, 1.0);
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
            "Lesson 04: Multiple Attributes",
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
        // VERTEX BUFFER CREATION (MODIFIED! - INTERLEAVED DATA)
        // ===================================================================

        std.debug.print("Creating vertex buffer with interleaved attributes...\n", .{});

        // Define vertex data with INTERLEAVED position and color
        // Layout: [x, y, r, g, b,  x, y, r, g, b,  x, y, r, g, b, ...]
        //         └─position─┘└─color──┘  per vertex
        //
        // This creates two triangles with different colors at each vertex.
        // The GPU will automatically interpolate colors across the triangle!
        const vertex_data = [_]f32{
            // Triangle 1
            // x,     y,    r,    g,    b
            -0.5, -0.5, 1.0, 0.0, 0.0, // Vertex 0: Red
            0.5, -0.5, 0.0, 1.0, 0.0, // Vertex 1: Green
            0.0, 0.5, 0.0, 0.0, 1.0, // Vertex 2: Blue

            // Triangle 2
            // x,     y,    r,    g,    b
            -0.5, -1.0, 1.0, 1.0, 0.0, // Vertex 3: Yellow
            0.5, -1.0, 1.0, 0.0, 1.0, // Vertex 4: Magenta
            0.0, 0.0, 0.0, 1.0, 1.0, // Vertex 5: Cyan
        };

        std.debug.print("  Vertex data (interleaved position + color):\n", .{});
        std.debug.print("    Vertex 0: pos=({d}, {d}), color=({d}, {d}, {d}) [Red]\n", .{ vertex_data[0], vertex_data[1], vertex_data[2], vertex_data[3], vertex_data[4] });
        std.debug.print("    Vertex 1: pos=({d}, {d}), color=({d}, {d}, {d}) [Green]\n", .{ vertex_data[5], vertex_data[6], vertex_data[7], vertex_data[8], vertex_data[9] });
        std.debug.print("    Vertex 2: pos=({d}, {d}), color=({d}, {d}, {d}) [Blue]\n", .{ vertex_data[10], vertex_data[11], vertex_data[12], vertex_data[13], vertex_data[14] });
        std.debug.print("    Vertex 3: pos=({d}, {d}), color=({d}, {d}, {d}) [Yellow]\n", .{ vertex_data[15], vertex_data[16], vertex_data[17], vertex_data[18], vertex_data[19] });
        std.debug.print("    Vertex 4: pos=({d}, {d}), color=({d}, {d}, {d}) [Magenta]\n", .{ vertex_data[20], vertex_data[21], vertex_data[22], vertex_data[23], vertex_data[24] });
        std.debug.print("    Vertex 5: pos=({d}, {d}), color=({d}, {d}, {d}) [Cyan]\n", .{ vertex_data[25], vertex_data[26], vertex_data[27], vertex_data[28], vertex_data[29] });

        // Create and upload vertex buffer using utility function
        const vertex_buffer = try wgpu.createVertexBuffer(device, queue, &vertex_data, "Vertex Buffer (Position + Color)");
        self.vertex_buffer = vertex_buffer;

        std.debug.print("✓ Vertex buffer created and uploaded! (size: {} bytes)\n\n", .{vertex_data.len * @sizeOf(f32)});

        // ===================================================================
        // RENDER PIPELINE CREATION (MODIFIED! - TWO ATTRIBUTES)
        // ===================================================================

        std.debug.print("Creating render pipeline...\n", .{});

        // Step 1: Create shader module from WGSL source
        const shader_module = try self.createShaderModule(device);
        defer c.wgpuShaderModuleRelease(shader_module);

        std.debug.print("  ✓ Shader module created\n", .{});

        // Step 2: Configure the render pipeline with TWO vertex attributes
        const pipeline = try self.createRenderPipeline(device, shader_module);
        self.pipeline = pipeline;

        std.debug.print("✓ Render pipeline created!\n\n", .{});
    }

    // Create a shader module from WGSL source
    fn createShaderModule(self: *Application, device: c.WGPUDevice) !c.WGPUShaderModule {
        _ = self;
        return wgpu.createShaderModule(device, shader_source, "Triangle Shader");
    }

    // Create the render pipeline with multiple vertex attributes
    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule) !c.WGPURenderPipeline {
        // ===================================================================
        // VERTEX STATE (MODIFIED! - TWO ATTRIBUTES)
        // ===================================================================

        // Define TWO vertex attributes: position AND color
        // Both are in the SAME buffer, but at different offsets

        // Attribute 0: Position (vec2f)
        const position_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 0, // Matches @location(0) in shader
            .format = c.WGPUVertexFormat_Float32x2, // vec2f = 2 floats
            .offset = 0, // Position starts at byte 0 in each vertex
        };

        // Attribute 1: Color (vec3f)
        const color_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 1, // Matches @location(1) in shader
            .format = c.WGPUVertexFormat_Float32x3, // vec3f = 3 floats
            .offset = 2 * @sizeOf(f32), // Color starts after position (2 floats = 8 bytes)
        };

        // Array of both attributes
        const vertex_attributes = [_]c.WGPUVertexAttribute{ position_attrib, color_attrib };

        // Define the vertex buffer layout
        // arrayStride is now 5 floats: 2 for position + 3 for color = 20 bytes
        const vertex_buffer_layout = c.WGPUVertexBufferLayout{
            .arrayStride = 5 * @sizeOf(f32), // 5 floats per vertex (x, y, r, g, b)
            .stepMode = c.WGPUVertexStepMode_Vertex, // Advance per vertex
            .attributeCount = 2, // We now have 2 attributes!
            .attributes = &vertex_attributes,
        };

        std.debug.print("  Vertex buffer layout:\n", .{});
        std.debug.print("    arrayStride: {} bytes (5 floats)\n", .{vertex_buffer_layout.arrayStride});
        std.debug.print("    stepMode: Vertex\n", .{});
        std.debug.print("    attributeCount: 2\n", .{});
        std.debug.print("  Vertex attribute 0 (Position):\n", .{});
        std.debug.print("    shaderLocation: 0\n", .{});
        std.debug.print("    format: Float32x2 (vec2f)\n", .{});
        std.debug.print("    offset: 0 bytes\n", .{});
        std.debug.print("  Vertex attribute 1 (Color):\n", .{});
        std.debug.print("    shaderLocation: 1\n", .{});
        std.debug.print("    format: Float32x3 (vec3f)\n", .{});
        std.debug.print("    offset: 8 bytes\n", .{});

        const vertex_state = c.WGPUVertexState{
            .nextInChain = null,
            .module = shader_module,
            .entryPoint = "vs_main",
            .constantCount = 0,
            .constants = null,
            .bufferCount = 1, // Still 1 buffer (interleaved data)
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

            // Bind our vertex buffer to slot 0
            c.wgpuRenderPassEncoderSetVertexBuffer(
                render_pass,
                0, // slot index
                self.vertex_buffer.?,
                0, // offset in buffer
                6 * 5 * @sizeOf(f32), // size (6 vertices * 5 floats each)
            );

            // Draw 6 vertices (2 triangles)
            // The vertex shader receives position AND color from the buffer!
            // The fragment shader receives INTERPOLATED color values!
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
    std.debug.print("Lesson 04: Multiple Attributes\n", .{});
    std.debug.print("===============================\n\n", .{});

    // ===================================================================
    // WHAT'S NEW IN THIS LESSON
    // ===================================================================

    // This lesson adds MULTIPLE VERTEX ATTRIBUTES to create colorful geometry!
    //
    // Key concepts:
    //
    // 1. INTERLEAVED DATA LAYOUT
    //    - Store multiple attributes in the same buffer
    //    - Layout: [pos, color, pos, color, ...] per vertex
    //    - arrayStride = size of ALL attributes per vertex
    //
    // 2. MULTIPLE VERTEX ATTRIBUTES
    //    - Each attribute has its own:
    //      * shaderLocation (matches @location in shader)
    //      * format (Float32x2, Float32x3, etc.)
    //      * offset (where it starts within each vertex)
    //
    // 3. SHADER STRUCTS
    //    - Use structs for vertex input/output (cleaner than many parameters)
    //    - VertexInput: receives data from vertex attributes
    //    - VertexOutput: passes data to fragment shader
    //    - @location annotations connect pipeline to shader
    //
    // 4. AUTOMATIC INTERPOLATION
    //    - The GPU automatically interpolates vertex attributes across triangles!
    //    - Each vertex has a color (red, green, blue)
    //    - Pixels in between get blended colors
    //    - This is called "perspective-correct interpolation"
    //
    // Data flow:
    //   1. Vertex buffer contains interleaved position + color
    //   2. Pipeline defines how to extract each attribute
    //   3. Vertex shader receives both attributes via struct
    //   4. Vertex shader passes color to fragment shader
    //   5. Rasterizer INTERPOLATES color across triangle
    //   6. Fragment shader receives interpolated color
    //   7. Beautiful gradient triangles!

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

    std.debug.print("\n===============================\n", .{});
    std.debug.print("Summary: What We Learned\n", .{});
    std.debug.print("===============================\n\n", .{});

    std.debug.print("Multiple Attributes:\n", .{});
    std.debug.print("  - Store multiple attributes per vertex (position, color, etc.)\n", .{});
    std.debug.print("  - Each attribute has format, location, and offset\n", .{});
    std.debug.print("  - arrayStride = total size of all attributes per vertex\n\n", .{});

    std.debug.print("Interleaved Data Layout:\n", .{});
    std.debug.print("  - All attributes for one vertex stored together\n", .{});
    std.debug.print("  - Layout: [x, y, r, g, b,  x, y, r, g, b, ...]\n", .{});
    std.debug.print("  - More cache-friendly than separate buffers\n\n", .{});

    std.debug.print("Shader Structs:\n", .{});
    std.debug.print("  - Use structs instead of many function parameters\n", .{});
    std.debug.print("  - @location annotations connect to pipeline\n", .{});
    std.debug.print("  - VertexOutput becomes input to fragment shader\n\n", .{});

    std.debug.print("Automatic Interpolation:\n", .{});
    std.debug.print("  - GPU interpolates attributes across triangles\n", .{});
    std.debug.print("  - Red vertex + Blue vertex = Purple pixels!\n", .{});
    std.debug.print("  - Happens automatically for all vertex outputs\n", .{});
    std.debug.print("  - Perspective-correct for 3D rendering\n\n", .{});

    std.debug.print("Attribute Configuration:\n", .{});
    std.debug.print("  - shaderLocation: matches @location(N) in shader\n", .{});
    std.debug.print("  - format: Float32x2 (vec2f), Float32x3 (vec3f), etc.\n", .{});
    std.debug.print("  - offset: byte position within each vertex\n\n", .{});

    std.debug.print("Next Steps:\n", .{});
    std.debug.print("  - Use index buffers to reuse vertices\n", .{});
    std.debug.print("  - Add more attributes (normals, texture coords)\n", .{});
    std.debug.print("  - Learn about separate vertex buffers (non-interleaved)\n\n", .{});

    std.debug.print("Next: Index buffers in 034-index-buffer.zig\n", .{});
}
