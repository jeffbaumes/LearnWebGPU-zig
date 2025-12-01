// Lesson 01: Hello Triangle
//
// Our first rendered triangle! This lesson introduces the render pipeline,
// shaders written in WGSL, and the draw command.
//
// Learning goals:
//   - Create a render pipeline with vertex and fragment shaders
//   - Write WGSL shaders (WebGPU Shading Language)
//   - Use the draw command to render geometry
//   - Understand the rendering pipeline flow
//   - Set up pipeline states (topology, culling, blending)
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/hello-triangle.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// WGSL shader source code
// This shader has two entry points: vs_main for vertex shader, fs_main for fragment shader
const shader_source =
    \\@vertex
    \\fn vs_main(@builtin(vertex_index) in_vertex_index: u32) -> @builtin(position) vec4f {
    \\    var p = vec2f(0.0, 0.0);
    \\    if (in_vertex_index == 0u) {
    \\        p = vec2f(-0.5, -0.5);
    \\    } else if (in_vertex_index == 1u) {
    \\        p = vec2f(0.5, -0.5);
    \\    } else {
    \\        p = vec2f(0.0, 0.5);
    \\    }
    \\    return vec4f(p, 0.0, 1.0);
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

    // Initialize the application
    fn init(self: *Application) !void {
        std.debug.print("Initializing application...\n\n", .{});

        // ===================================================================
        // GLFW & WINDOW CREATION (same as lesson 06)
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
            "Lesson 01: Hello Triangle",
            null,
            null,
        );

        if (window == null) {
            return error.WindowCreationFailed;
        }

        self.window = window;
        std.debug.print("✓ Window created (640x480)!\n\n", .{});

        // ===================================================================
        // WEBGPU INITIALIZATION (same as lesson 06)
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
        // SURFACE CONFIGURATION (same as lesson 06)
        // ===================================================================

        std.debug.print("Configuring surface...\n", .{});

        // Configure the surface and store the format
        const surface_format = try wgpu.configureSurface(surface, adapter, device, .{ .width = 640, .height = 480 });
        self.surface_format = surface_format;

        std.debug.print("✓ Surface configured!\n\n", .{});

        // ===================================================================
        // RENDER PIPELINE CREATION (NEW!)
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

        // Create the shader module descriptor with WGSL code
        const shader_code_desc = c.WGPUShaderModuleWGSLDescriptor{
            .chain = .{
                .next = null,
                .sType = c.WGPUSType_ShaderModuleWGSLDescriptor,
            },
            .code = shader_source,
        };

        const shader_desc = c.WGPUShaderModuleDescriptor{
            .nextInChain = @ptrCast(&shader_code_desc.chain),
            .label = "Triangle Shader",
        };

        const shader_module = c.wgpuDeviceCreateShaderModule(device, &shader_desc);
        if (shader_module == null) {
            return error.ShaderModuleCreationFailed;
        }

        return shader_module.?;
    }

    // Create the render pipeline
    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule) !c.WGPURenderPipeline {
        // ===================================================================
        // VERTEX STATE
        // ===================================================================

        // We're not using vertex buffers yet - the triangle vertices are
        // hardcoded in the shader. So we set bufferCount to 0.
        const vertex_state = c.WGPUVertexState{
            .nextInChain = null,
            .module = shader_module,
            .entryPoint = "vs_main", // vertex shader entry point
            .constantCount = 0,
            .constants = null,
            .bufferCount = 0, // No vertex buffers yet
            .buffers = null,
        };

        // ===================================================================
        // PRIMITIVE STATE
        // ===================================================================

        // How to assemble vertices into primitives (triangles, lines, points)
        const primitive_state = c.WGPUPrimitiveState{
            .nextInChain = null,
            .topology = c.WGPUPrimitiveTopology_TriangleList, // Each 3 vertices = 1 triangle
            .stripIndexFormat = c.WGPUIndexFormat_Undefined, // Not using triangle strips
            .frontFace = c.WGPUFrontFace_CCW, // Counter-clockwise = front face
            .cullMode = c.WGPUCullMode_None, // Don't cull any faces (useful for learning)
        };

        // ===================================================================
        // FRAGMENT STATE
        // ===================================================================

        // Configure blending (how fragment color mixes with existing color)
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

        // Color target describes the output texture format
        const color_target = c.WGPUColorTargetState{
            .nextInChain = null,
            .format = self.surface_format, // Must match surface format!
            .blend = &blend_state,
            .writeMask = c.WGPUColorWriteMask_All, // Write all color channels
        };

        const fragment_state = c.WGPUFragmentState{
            .nextInChain = null,
            .module = shader_module,
            .entryPoint = "fs_main", // fragment shader entry point
            .constantCount = 0,
            .constants = null,
            .targetCount = 1,
            .targets = &color_target,
        };

        // ===================================================================
        // MULTISAMPLE STATE
        // ===================================================================

        // Anti-aliasing configuration (1 sample = no multisampling)
        const multisample_state = c.WGPUMultisampleState{
            .nextInChain = null,
            .count = 1,
            .mask = ~@as(u32, 0),
            .alphaToCoverageEnabled = 0,
        };

        // ===================================================================
        // PIPELINE LAYOUT
        // ===================================================================

        // For now, we use a null layout (no uniforms/bindings)
        // WebGPU will auto-generate a layout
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
            .depthStencil = null, // No depth testing yet
            .multisample = multisample_state,
            .fragment = &fragment_state,
        };

        const pipeline = c.wgpuDeviceCreateRenderPipeline(device, &pipeline_desc);
        if (pipeline == null) {
            return error.RenderPipelineCreationFailed;
        }

        return pipeline.?;
    }

    // Helper function to create and set a Metal layer for window (macOS only)
    fn getMetalLayer(window: *c.GLFWwindow) ?*anyopaque {
        const ns_window = c.glfwGetCocoaWindow(window);
        if (ns_window == null) return null;

        const objc_msgSend_id = @extern(*const fn (?*anyopaque, ?*anyopaque) callconv(.c) ?*anyopaque, .{ .name = "objc_msgSend" });
        const objc_msgSend_void = @extern(*const fn (?*anyopaque, ?*anyopaque, ?*anyopaque) callconv(.c) void, .{ .name = "objc_msgSend" });

        const ca_metal_layer_class = c.objc_getClass("CAMetalLayer");
        if (ca_metal_layer_class == null) return null;

        const sel_alloc = c.sel_getUid("alloc");
        const sel_init = c.sel_getUid("init");
        const metal_layer_alloc = objc_msgSend_id(ca_metal_layer_class, sel_alloc);
        const metal_layer = objc_msgSend_id(metal_layer_alloc, sel_init);
        if (metal_layer == null) return null;

        const sel_contentView = c.sel_getUid("contentView");
        const content_view = objc_msgSend_id(ns_window, sel_contentView);
        if (content_view == null) return null;

        const sel_setWantsLayer = c.sel_getUid("setWantsLayer:");
        const objc_msgSend_void_bool = @extern(*const fn (?*anyopaque, ?*anyopaque, bool) callconv(.c) void, .{ .name = "objc_msgSend" });
        objc_msgSend_void_bool(content_view, sel_setWantsLayer, true);

        const sel_setLayer = c.sel_getUid("setLayer:");
        objc_msgSend_void(content_view, sel_setLayer, metal_layer);

        return metal_layer;
    }

    // Platform-specific surface creation
    fn createSurfaceForWindow(self: *Application, instance: c.WGPUInstance, window: *c.GLFWwindow) !c.WGPUSurface {
        _ = self;

        if (@import("builtin").os.tag == .macos) {
            const layer = getMetalLayer(window) orelse {
                return error.MetalLayerNotAvailable;
            };

            const surface_desc = c.WGPUSurfaceDescriptorFromMetalLayer{
                .chain = .{
                    .next = null,
                    .sType = c.WGPUSType_SurfaceDescriptorFromMetalLayer,
                },
                .layer = layer,
            };

            const descriptor = c.WGPUSurfaceDescriptor{
                .nextInChain = @ptrCast(&surface_desc.chain),
                .label = "GLFW Surface",
            };

            const surface = c.wgpuInstanceCreateSurface(instance, &descriptor);
            if (surface == null) {
                return error.SurfaceCreationFailed;
            }

            return surface.?;
        } else if (@import("builtin").os.tag == .linux) {
            if (c.glfwGetX11Display() != null) {
                const surface_desc = c.WGPUSurfaceDescriptorFromXlibWindow{
                    .chain = .{
                        .next = null,
                        .sType = c.WGPUSType_SurfaceDescriptorFromXlibWindow,
                    },
                    .display = c.glfwGetX11Display(),
                    .window = @intCast(c.glfwGetX11Window(window)),
                };

                const descriptor = c.WGPUSurfaceDescriptor{
                    .nextInChain = @ptrCast(&surface_desc.chain),
                    .label = "GLFW Surface (X11)",
                };

                const surface = c.wgpuInstanceCreateSurface(instance, &descriptor);
                if (surface == null) {
                    return error.SurfaceCreationFailed;
                }

                return surface.?;
            } else if (c.glfwGetWaylandDisplay() != null) {
                const surface_desc = c.WGPUSurfaceDescriptorFromWaylandSurface{
                    .chain = .{
                        .next = null,
                        .sType = c.WGPUSType_SurfaceDescriptorFromWaylandSurface,
                    },
                    .display = c.glfwGetWaylandDisplay(),
                    .surface = c.glfwGetWaylandWindow(window),
                };

                const descriptor = c.WGPUSurfaceDescriptor{
                    .nextInChain = @ptrCast(&surface_desc.chain),
                    .label = "GLFW Surface (Wayland)",
                };

                const surface = c.wgpuInstanceCreateSurface(instance, &descriptor);
                if (surface == null) {
                    return error.SurfaceCreationFailed;
                }

                return surface.?;
            } else {
                return error.NoSupportedDisplayServer;
            }
        } else if (@import("builtin").os.tag == .windows) {
            const surface_desc = c.WGPUSurfaceDescriptorFromWindowsHWND{
                .chain = .{
                    .next = null,
                    .sType = c.WGPUSType_SurfaceDescriptorFromWindowsHWND,
                },
                .hinstance = c.GetModuleHandleW(null),
                .hwnd = c.glfwGetWin32Window(window),
            };

            const descriptor = c.WGPUSurfaceDescriptor{
                .nextInChain = @ptrCast(&surface_desc.chain),
                .label = "GLFW Surface (Win32)",
            };

            const surface = c.wgpuInstanceCreateSurface(instance, &descriptor);
            if (surface == null) {
                return error.SurfaceCreationFailed;
            }

            return surface.?;
        } else {
            return error.UnsupportedPlatform;
        }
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
            // RENDER PASS WITH TRIANGLE DRAWING (MODIFIED!)
            // ===================================================================

            // Clear color - a darker background to see the triangle better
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

            // ===================================================================
            // DRAW THE TRIANGLE! (NEW!)
            // ===================================================================

            // Set the pipeline - this tells the GPU how to process our vertices
            c.wgpuRenderPassEncoderSetPipeline(render_pass, self.pipeline.?);

            // Draw 3 vertices, 1 instance, starting at vertex 0, instance 0
            // The vertex shader will be called 3 times, once for each vertex
            c.wgpuRenderPassEncoderDraw(render_pass, 3, 1, 0, 0);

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
    std.debug.print("Lesson 01: Hello Triangle\n", .{});
    std.debug.print("==========================\n\n", .{});

    // ===================================================================
    // WHAT'S NEW IN THIS LESSON
    // ===================================================================

    // This lesson introduces the RENDER PIPELINE - the heart of GPU rendering!
    //
    // Key concepts:
    //
    // 1. SHADERS (WGSL)
    //    - Vertex shader: Runs once per vertex, outputs position
    //    - Fragment shader: Runs once per pixel, outputs color
    //    - Written in WGSL (WebGPU Shading Language)
    //
    // 2. RENDER PIPELINE
    //    - Vertex State: How to fetch and process vertices
    //    - Primitive State: How to assemble vertices into primitives
    //    - Fragment State: How to shade pixels
    //    - Multisample State: Anti-aliasing configuration
    //    - Pipeline Layout: Resource bindings (uniforms, textures)
    //
    // 3. DRAW COMMAND
    //    - renderPass.draw(vertexCount, instanceCount, firstVertex, firstInstance)
    //    - Executes the entire pipeline for the specified vertices
    //
    // In this example, the triangle vertices are hardcoded in the shader
    // using the @builtin(vertex_index) to distinguish between vertices.
    // In later lessons, we'll load vertex data from buffers.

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

    // Shaders:
    // - Written in WGSL (WebGPU Shading Language)
    // - Vertex shader transforms vertices to screen space
    // - Fragment shader determines pixel colors
    // - @builtin attributes provide GPU-generated values
    //
    // Render Pipeline:
    // - Defines how the GPU processes geometry
    // - Composed of multiple stages (vertex, primitive, fragment, etc.)
    // - Created once, reused many times
    // - Must match the surface format
    //
    // Draw Command:
    // - Executes the pipeline for specified vertices
    // - GPU runs shaders in parallel for all vertices/pixels
    // - Results appear on screen after present
    //
    // Next steps:
    // - Learn about vertex buffers (storing vertex data in GPU memory)
    // - Learn about vertex attributes (positions, colors, normals, etc.)
    // - Create more complex geometry

    std.debug.print("\nNext: Learn about vertex buffers in 02-buffers.zig\n", .{});
}
