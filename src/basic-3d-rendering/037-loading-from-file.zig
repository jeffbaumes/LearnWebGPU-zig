// Lesson 037: Loading from File
//
// Load geometric data from an external file instead of hard-coding it.
// This demonstrates basic resource management and file I/O in Zig.
//
// Learning goals:
//   - Read geometry data from external files
//   - Parse custom file formats with section markers
//   - Handle resource paths and file I/O errors
//   - Apply gamma correction for proper color display
//   - Understand sRGB vs linear color spaces
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/input-geometry/loading-from-file.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// WGSL shader source code with gamma correction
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
    \\    // Center the geometry by offsetting positions
    \\    let offset = vec2f(-0.6875, -0.463);
    \\    let ratio = 640.0 / 480.0;
    \\    out.position = vec4f((in.position.x + offset.x) / ratio, in.position.y + offset.y, 0.0, 1.0);
    \\    out.color = in.color;
    \\    return out;
    \\}
    \\
    \\@fragment
    \\fn fs_main(in: VertexOutput) -> @location(0) vec4f {
    \\    // Apply gamma correction: convert sRGB to linear color space
    \\    // This approximates the sRGB to linear conversion
    \\    let linear_color = pow(in.color, vec3f(2.2));
    \\    return vec4f(linear_color, 1.0);
    \\}
;

// Geometry data loaded from file
const GeometryData = struct {
    vertex_data: std.ArrayList(f32),
    index_data: std.ArrayList(u16),
};

// Load geometry from a custom text format
// Format:
//   [points]
//   x y r g b
//   ...
//   [indices]
//   i0 i1 i2
//   ...
fn loadGeometry(allocator: std.mem.Allocator, path: []const u8) !GeometryData {
    std.debug.print("Loading geometry from: {s}\n", .{path});

    // Read entire file into memory
    const file_contents = try std.fs.cwd().readFileAlloc(allocator, path, 1024 * 1024); // Max 1MB
    defer allocator.free(file_contents);

    var vertex_data = std.ArrayList(f32).initCapacity(allocator, 0) catch return error.OutOfMemory;
    errdefer vertex_data.deinit(allocator);

    var index_data = std.ArrayList(u16).initCapacity(allocator, 0) catch return error.OutOfMemory;
    errdefer index_data.deinit(allocator);

    // Current parsing section
    const Section = enum { none, points, indices };
    var current_section = Section.none;

    var line_num: usize = 0;

    // Split file contents by newlines
    var lines = std.mem.splitScalar(u8, file_contents, '\n');
    while (lines.next()) |line| {
        line_num += 1;

        // Trim whitespace and handle CRLF
        const trimmed = std.mem.trim(u8, line, " \t\r\n");

        // Skip empty lines and comments
        if (trimmed.len == 0 or trimmed[0] == '#') {
            continue;
        }

        // Check for section headers
        if (std.mem.eql(u8, trimmed, "[points]")) {
            current_section = .points;
            std.debug.print("  Parsing [points] section...\n", .{});
            continue;
        } else if (std.mem.eql(u8, trimmed, "[indices]")) {
            current_section = .indices;
            std.debug.print("  Parsing [indices] section...\n", .{});
            continue;
        }

        // Parse data based on current section
        switch (current_section) {
            .points => {
                // Parse 5 floats: x y r g b
                var it = std.mem.tokenizeAny(u8, trimmed, " \t");
                var count: usize = 0;
                while (it.next()) |token| {
                    const value = std.fmt.parseFloat(f32, token) catch |err| {
                        std.debug.print("Error parsing float on line {}: {}\n", .{ line_num, err });
                        return err;
                    };
                    try vertex_data.append(allocator, value);
                    count += 1;
                }
                if (count != 5) {
                    std.debug.print("Warning: Expected 5 values per point, got {} on line {}\n", .{ count, line_num });
                }
            },
            .indices => {
                // Parse 3 integers: i0 i1 i2
                var it = std.mem.tokenizeAny(u8, trimmed, " \t");
                var count: usize = 0;
                while (it.next()) |token| {
                    const value = std.fmt.parseInt(u16, token, 10) catch |err| {
                        std.debug.print("Error parsing int on line {}: {}\n", .{ line_num, err });
                        return err;
                    };
                    try index_data.append(allocator, value);
                    count += 1;
                }
                if (count != 3) {
                    std.debug.print("Warning: Expected 3 indices per triangle, got {} on line {}\n", .{ count, line_num });
                }
            },
            .none => {
                std.debug.print("Warning: Data outside section on line {}\n", .{line_num});
            },
        }
    }

    const vertex_count = vertex_data.items.len / 5;
    const triangle_count = index_data.items.len / 3;

    std.debug.print("✓ Loaded {} vertices and {} triangles\n", .{ vertex_count, triangle_count });
    std.debug.print("  Vertex data: {} floats ({} bytes)\n", .{ vertex_data.items.len, vertex_data.items.len * @sizeOf(f32) });
    std.debug.print("  Index data: {} indices ({} bytes)\n\n", .{ index_data.items.len, index_data.items.len * @sizeOf(u16) });

    return GeometryData{
        .vertex_data = vertex_data,
        .index_data = index_data,
    };
}

// Application structure
const Application = struct {
    allocator: std.mem.Allocator,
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
    geometry_data: ?GeometryData = null,

    // Initialize the application
    fn init(self: *Application, resource_path: []const u8) !void {
        std.debug.print("Initializing application...\n\n", .{});

        // ===================================================================
        // LOAD GEOMETRY FROM FILE (NEW!)
        // ===================================================================

        std.debug.print("Loading geometry from file...\n", .{});
        const geometry = try loadGeometry(self.allocator, resource_path);
        self.geometry_data = geometry;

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
            "Lesson 037: Loading from File",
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

        std.debug.print("Creating vertex and index buffers from loaded data...\n", .{});

        const vertex_data = geometry.vertex_data.items;
        const index_data = geometry.index_data.items;

        // Create and upload vertex buffer using utility function
        const vertex_buffer = try wgpu.createVertexBuffer(device, queue, vertex_data, "Vertex Buffer");
        self.vertex_buffer = vertex_buffer;

        std.debug.print("✓ Vertex buffer created and uploaded! (size: {} bytes)\n", .{vertex_data.len * @sizeOf(f32)});

        // Create and upload index buffer using utility function
        // The utility automatically handles the 4-byte alignment requirement!
        const index_buffer = try wgpu.createIndexBuffer(device, queue, index_data, "Index Buffer");
        self.index_buffer = index_buffer;
        self.index_count = @intCast(index_data.len);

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
        return wgpu.createShaderModule(device, shader_source, "Geometry Shader");
    }

    // Create the render pipeline with vertex attributes
    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule) !c.WGPURenderPipeline {
        // ===================================================================
        // VERTEX STATE
        // ===================================================================

        // Define vertex attributes (position + color)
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
            .arrayStride = 5 * @sizeOf(f32), // x, y, r, g, b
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
            .label = "Geometry Pipeline Layout",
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
            .label = "Geometry Render Pipeline",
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
            // RENDER PASS WITH INDEXED DRAWING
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
            const vertex_buffer_size = self.geometry_data.?.vertex_data.items.len * @sizeOf(f32);
            c.wgpuRenderPassEncoderSetVertexBuffer(
                render_pass,
                0,
                self.vertex_buffer.?,
                0,
                vertex_buffer_size,
            );

            // Bind index buffer
            const index_buffer_size = self.geometry_data.?.index_data.items.len * @sizeOf(u16);
            c.wgpuRenderPassEncoderSetIndexBuffer(
                render_pass,
                self.index_buffer.?,
                c.WGPUIndexFormat_Uint16,
                0,
                index_buffer_size,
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

        // Free geometry data
        if (self.geometry_data) |*data| {
            data.vertex_data.deinit(self.allocator);
            data.index_data.deinit(self.allocator);
        }

        // Release buffers
        if (self.index_buffer) |buffer| {
            c.wgpuBufferRelease(buffer);
        }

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
    std.debug.print("Lesson 037: Loading from File\n", .{});
    std.debug.print("==============================\n\n", .{});

    // ===================================================================
    // WHAT'S NEW IN THIS LESSON
    // ===================================================================

    // This lesson introduces LOADING GEOMETRY FROM FILES!
    //
    // Key concepts:
    //
    // 1. FILE I/O IN ZIG
    //    - Use std.fs.cwd().openFile() to open files
    //    - file.reader() provides buffered reading
    //    - readUntilDelimiterOrEof() reads line by line
    //    - Automatic resource cleanup with defer
    //
    // 2. CUSTOM FILE FORMAT PARSING
    //    - Section-based format with [points] and [indices] headers
    //    - Comments starting with '#' are skipped
    //    - Empty lines are ignored
    //    - Handle CRLF line endings with trim()
    //
    // 3. DYNAMIC DATA STRUCTURES
    //    - std.ArrayList for growable arrays
    //    - Allocator-based memory management
    //    - errdefer for cleanup on errors
    //    - deinit() to free memory
    //
    // 4. RESOURCE PATH MANAGEMENT
    //    - Relative paths from working directory
    //    - In production: use absolute paths or bundled resources
    //    - Could also use command-line arguments
    //    - Cross-platform considerations
    //
    // 5. COLOR SPACE CORRECTION (sRGB vs Linear)
    //    - Many file formats use sRGB color encoding
    //    - WebGPU expects linear color space
    //    - Apply gamma correction in fragment shader
    //    - pow(color, 2.2) approximates sRGB to linear conversion
    //
    // 6. GEOMETRY TRANSFORMATION
    //    - Center geometry by applying offset in vertex shader
    //    - Adjust for aspect ratio to prevent distortion
    //    - Could also modify data after loading
    //
    // Benefits:
    //   - Separate data from code
    //   - Easy to modify geometry without recompiling
    //   - Foundation for loading standard formats (.obj, .gltf)
    //   - Better organization for larger projects

    const resource_path = "resources/webgpu.txt";

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var app = Application{
        .allocator = allocator,
    };

    // Initialize everything (including loading geometry)
    app.init(resource_path) catch |err| {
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

    std.debug.print("\n==============================\n", .{});
    std.debug.print("Summary: What We Learned\n", .{});
    std.debug.print("==============================\n\n", .{});

    std.debug.print("File I/O in Zig:\n", .{});
    std.debug.print("  - std.fs.cwd().openFile() to open files\n", .{});
    std.debug.print("  - file.reader() for buffered reading\n", .{});
    std.debug.print("  - readUntilDelimiterOrEof() for line-by-line parsing\n", .{});
    std.debug.print("  - defer for automatic cleanup\n\n", .{});

    std.debug.print("Custom File Format:\n", .{});
    std.debug.print("  - Section headers like [points] and [indices]\n", .{});
    std.debug.print("  - Comments with '#' prefix\n", .{});
    std.debug.print("  - Whitespace trimming and CRLF handling\n", .{});
    std.debug.print("  - Tokenization with std.mem.tokenizeAny()\n\n", .{});

    std.debug.print("Dynamic Memory Management:\n", .{});
    std.debug.print("  - std.ArrayList for growable arrays\n", .{});
    std.debug.print("  - Allocator-based memory management\n", .{});
    std.debug.print("  - errdefer for error-path cleanup\n", .{});
    std.debug.print("  - deinit() to free memory\n\n", .{});

    std.debug.print("Color Space Correction:\n", .{});
    std.debug.print("  - sRGB encoding in files vs linear in WebGPU\n", .{});
    std.debug.print("  - Gamma correction: pow(color, 2.2)\n", .{});
    std.debug.print("  - Applied in fragment shader\n", .{});
    std.debug.print("  - Ensures correct color display\n\n", .{});

    std.debug.print("Geometry Transformation:\n", .{});
    std.debug.print("  - Center geometry with offset in vertex shader\n", .{});
    std.debug.print("  - Aspect ratio correction\n", .{});
    std.debug.print("  - Could also transform during loading\n\n", .{});

    std.debug.print("Resource Management:\n", .{});
    std.debug.print("  - Relative paths from working directory\n", .{});
    std.debug.print("  - Consider absolute paths for production\n", .{});
    std.debug.print("  - Could use command-line arguments\n", .{});
    std.debug.print("  - Bundle resources for distribution\n\n", .{});

    std.debug.print("Next Steps:\n", .{});
    std.debug.print("  - Load standard formats (.obj, .gltf)\n", .{});
    std.debug.print("  - Add shader uniforms for transformations\n", .{});
    std.debug.print("  - Learn about dynamic uniforms and animation\n\n", .{});
}
