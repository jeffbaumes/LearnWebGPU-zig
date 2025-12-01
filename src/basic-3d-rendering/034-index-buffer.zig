// Lesson 05: Index Buffer
//
// Use index buffers to reuse vertices efficiently, reducing memory usage and duplication.
// This lesson demonstrates how to draw a square (2 triangles) with only 4 vertices.
//
// Learning goals:
//   - Understand the problem: vertex duplication in triangle lists
//   - Create index buffers with Index usage flag
//   - Define vertex indices to build geometry from reusable vertices
//   - Use drawIndexed() instead of draw()
//   - Understand memory savings from vertex reuse
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/input-geometry/index-buffer.html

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
    index_buffer: ?c.WGPUBuffer = null, // NEW: Index buffer
    index_count: u32 = 0, // NEW: Number of indices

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
            "Lesson 05: Index Buffer",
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
        // VERTEX & INDEX BUFFER CREATION (MODIFIED!)
        // ===================================================================

        std.debug.print("Creating vertex and index buffers...\n\n", .{});

        // THE PROBLEM:
        // To draw a square (2 triangles) without indices, we need 6 vertices:
        //   Triangle 1: [v0, v1, v2]
        //   Triangle 2: [v0, v2, v3]
        // But v0 and v2 are DUPLICATED! This wastes memory.
        //
        // THE SOLUTION:
        // Store only the 4 UNIQUE vertices, then use an INDEX BUFFER
        // to tell the GPU which vertices form each triangle.

        // Define the 4 unique vertices of a square (position + color)
        const vertex_data = [_]f32{
            // x,     y,    r,    g,    b
            -0.5, -0.5, 1.0, 0.0, 0.0, // Vertex 0: Bottom-left, Red
            0.5, -0.5, 0.0, 1.0, 0.0, // Vertex 1: Bottom-right, Green
            0.5, 0.5, 0.0, 0.0, 1.0, // Vertex 2: Top-right, Blue
            -0.5, 0.5, 1.0, 1.0, 0.0, // Vertex 3: Top-left, Yellow
        };

        std.debug.print("  Vertex data (4 unique vertices):\n", .{});
        std.debug.print("    Vertex 0: pos=({d}, {d}), color=({d}, {d}, {d}) [Red]\n", .{ vertex_data[0], vertex_data[1], vertex_data[2], vertex_data[3], vertex_data[4] });
        std.debug.print("    Vertex 1: pos=({d}, {d}), color=({d}, {d}, {d}) [Green]\n", .{ vertex_data[5], vertex_data[6], vertex_data[7], vertex_data[8], vertex_data[9] });
        std.debug.print("    Vertex 2: pos=({d}, {d}), color=({d}, {d}, {d}) [Blue]\n", .{ vertex_data[10], vertex_data[11], vertex_data[12], vertex_data[13], vertex_data[14] });
        std.debug.print("    Vertex 3: pos=({d}, {d}), color=({d}, {d}, {d}) [Yellow]\n\n", .{ vertex_data[15], vertex_data[16], vertex_data[17], vertex_data[18], vertex_data[19] });

        // Define the indices that form the 2 triangles
        // Triangle 1: vertices 0, 1, 2 (bottom-left, bottom-right, top-right)
        // Triangle 2: vertices 0, 2, 3 (bottom-left, top-right, top-left)
        const index_data = [_]u16{
            0, 1, 2, // First triangle
            0, 2, 3, // Second triangle
        };

        std.debug.print("  Index data (defines 2 triangles):\n", .{});
        std.debug.print("    Triangle 1: indices [{d}, {d}, {d}]\n", .{ index_data[0], index_data[1], index_data[2] });
        std.debug.print("    Triangle 2: indices [{d}, {d}, {d}]\n\n", .{ index_data[3], index_data[4], index_data[5] });

        // Memory comparison:
        // WITHOUT indices: 6 vertices * 5 floats * 4 bytes = 120 bytes
        // WITH indices: 4 vertices * 5 floats * 4 bytes + 6 indices * 2 bytes = 80 + 12 = 92 bytes
        // SAVED: 28 bytes (23% reduction)
        std.debug.print("  Memory usage:\n", .{});
        std.debug.print("    Without indices: {} bytes (6 vertices)\n", .{6 * 5 * @sizeOf(f32)});
        std.debug.print("    With indices: {} bytes (4 vertices + 6 indices)\n", .{4 * 5 * @sizeOf(f32) + 6 * @sizeOf(u16)});
        std.debug.print("    Memory saved: {} bytes\n\n", .{6 * 5 * @sizeOf(f32) - (4 * 5 * @sizeOf(f32) + 6 * @sizeOf(u16))});

        // Create and upload vertex buffer using utility function
        const vertex_buffer = try wgpu.createVertexBuffer(device, queue, &vertex_data, "Vertex Buffer");
        self.vertex_buffer = vertex_buffer;

        std.debug.print("✓ Vertex buffer created and uploaded! (size: {} bytes)\n", .{vertex_data.len * @sizeOf(f32)});

        // Create and upload index buffer using utility function
        // The utility automatically handles the 4-byte alignment requirement!
        const index_buffer = try wgpu.createIndexBuffer(device, queue, &index_data, "Index Buffer");
        self.index_buffer = index_buffer;
        self.index_count = index_data.len;

        std.debug.print("✓ Index buffer created and uploaded! (count: {})\n\n", .{self.index_count});

        // ===================================================================
        // RENDER PIPELINE CREATION
        // ===================================================================

        std.debug.print("Creating render pipeline...\n", .{});

        // Step 1: Create shader module from WGSL source
        const shader_module = try self.createShaderModule(device);
        defer c.wgpuShaderModuleRelease(shader_module);

        std.debug.print("  ✓ Shader module created\n", .{});

        // Step 2: Configure the render pipeline
        const pipeline = try self.createRenderPipeline(device, shader_module);
        self.pipeline = pipeline;

        std.debug.print("✓ Render pipeline created!\n\n", .{});
    }

    // Create a shader module from WGSL source
    fn createShaderModule(self: *Application, device: c.WGPUDevice) !c.WGPUShaderModule {
        _ = self;
        return wgpu.createShaderModule(device, shader_source, "Square Shader");
    }

    // Create the render pipeline with vertex attributes
    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule) !c.WGPURenderPipeline {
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
            // RENDER PASS WITH INDEXED DRAWING (MODIFIED!)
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

            // Bind vertex buffer
            c.wgpuRenderPassEncoderSetVertexBuffer(
                render_pass,
                0,
                self.vertex_buffer.?,
                0,
                4 * 5 * @sizeOf(f32), // 4 vertices * 5 floats each
            );

            // ===================================================================
            // BIND INDEX BUFFER (NEW!)
            // ===================================================================

            // Set the index buffer
            // This tells the GPU to use indices to look up vertices
            c.wgpuRenderPassEncoderSetIndexBuffer(
                render_pass,
                self.index_buffer.?,
                c.WGPUIndexFormat_Uint16, // Using 16-bit indices (u16)
                0, // offset
                6 * @sizeOf(u16), // size (6 indices)
            );

            // ===================================================================
            // DRAW INDEXED (NEW!)
            // ===================================================================

            // Use drawIndexed instead of draw!
            // This reads indices from the index buffer and uses them to
            // look up vertices from the vertex buffer.
            //
            // Parameters:
            //   indexCount: number of indices to draw (6 = 2 triangles * 3 vertices)
            //   instanceCount: number of instances (1 = no instancing)
            //   firstIndex: offset into index buffer (0 = start at beginning)
            //   baseVertex: added to each index value (0 = no offset)
            //   firstInstance: offset for instance ID (0 = no instancing)
            c.wgpuRenderPassEncoderDrawIndexed(render_pass, self.index_count, 1, 0, 0, 0);

            // ===================================================================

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

        // Release index buffer (NEW!)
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
    std.debug.print("Lesson 05: Index Buffer\n", .{});
    std.debug.print("========================\n\n", .{});

    // ===================================================================
    // WHAT'S NEW IN THIS LESSON
    // ===================================================================

    // This lesson introduces INDEX BUFFERS - a way to reuse vertices efficiently!
    //
    // Key concepts:
    //
    // 1. THE PROBLEM: VERTEX DUPLICATION
    //    - Drawing 2 triangles for a square requires 6 vertices
    //    - But a square only has 4 unique corners!
    //    - Vertices get duplicated: [v0,v1,v2] and [v0,v2,v3] share v0 and v2
    //    - More complex meshes waste LOTS of memory this way
    //
    // 2. THE SOLUTION: INDEX BUFFERS
    //    - Store only UNIQUE vertices (4 for a square)
    //    - Create a separate INDEX buffer that references vertices
    //    - Indices: [0,1,2, 0,2,3] define the two triangles
    //    - GPU looks up vertices using the indices
    //
    // 3. INDEX BUFFER CREATION
    //    - Create buffer with BufferUsage_Index flag (not Vertex!)
    //    - Use u16 (uint16) or u32 (uint32) for indices
    //    - u16 supports up to 65,536 vertices (good for most meshes)
    //    - Buffer size must be padded to multiple of 4 bytes
    //
    // 4. USING INDEX BUFFERS
    //    - Call setIndexBuffer() to bind the index buffer
    //    - Specify index format (Uint16 or Uint32)
    //    - Use drawIndexed() instead of draw()
    //    - Pass index count (not vertex count!)
    //
    // Data flow:
    //   1. Vertex buffer contains 4 unique vertices
    //   2. Index buffer contains 6 indices: [0,1,2, 0,2,3]
    //   3. GPU reads index 0 → fetches vertex 0
    //   4. GPU reads index 1 → fetches vertex 1
    //   5. GPU reads index 2 → fetches vertex 2
    //   6. First triangle drawn! Repeat for second triangle.
    //
    // Benefits:
    //   - Less memory usage (especially for complex meshes)
    //   - Better cache performance (vertex reuse)
    //   - Standard practice in 3D graphics
    //   - Essential for loading mesh files (.obj, .gltf, etc.)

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

    std.debug.print("Index Buffers:\n", .{});
    std.debug.print("  - Separate vertex data from topology\n", .{});
    std.debug.print("  - Store only unique vertices\n", .{});
    std.debug.print("  - Use indices to reference vertices\n", .{});
    std.debug.print("  - Created with BufferUsage_Index flag\n\n", .{});

    std.debug.print("Index Format:\n", .{});
    std.debug.print("  - u16 (Uint16): supports up to 65,536 vertices\n", .{});
    std.debug.print("  - u32 (Uint32): supports billions of vertices\n", .{});
    std.debug.print("  - Choose u16 for most meshes (saves memory)\n\n", .{});

    std.debug.print("Drawing with Indices:\n", .{});
    std.debug.print("  - setIndexBuffer() to bind index buffer\n", .{});
    std.debug.print("  - drawIndexed() instead of draw()\n", .{});
    std.debug.print("  - Pass index count, not vertex count\n\n", .{});

    std.debug.print("Memory Efficiency:\n", .{});
    std.debug.print("  - Simple square: 23% memory reduction\n", .{});
    std.debug.print("  - Complex meshes: 50%+ reduction typical\n", .{});
    std.debug.print("  - Better GPU cache performance\n", .{});
    std.debug.print("  - Essential for real-world 3D models\n\n", .{});

    std.debug.print("Buffer Size Alignment:\n", .{});
    std.debug.print("  - Index buffer size must be multiple of 4 bytes\n", .{});
    std.debug.print("  - Use: (size + 3) & ~3 to round up\n", .{});
    std.debug.print("  - Required by GPU hardware constraints\n\n", .{});

    std.debug.print("Next Steps:\n", .{});
    std.debug.print("  - Load mesh data from files (.obj, .gltf)\n", .{});
    std.debug.print("  - Use uniforms to transform geometry\n", .{});
    std.debug.print("  - Learn about 3D coordinates and projection\n\n", .{});

    std.debug.print("Next: Loading from file in 035-loading-from-file.zig\n", .{});
}
