// Lesson 06: First Color
//
// Now we connect WebGPU to the window and render our first color!
// This involves creating a surface, configuring it, and using a render pass
// to clear the screen with a specific color.
//
// Learning goals:
//   - Create a WebGPU surface from a GLFW window
//   - Configure the surface with texture format and presentation mode
//   - Get the next texture from the swap chain each frame
//   - Use a render pass to clear the screen with a color
//   - Understand the basic render loop pattern
//
// Based on: https://eliemichel.github.io/LearnWebGPU/getting-started/first-color.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// Application structure
const Application = struct {
    window: ?*c.GLFWwindow = null,
    instance: ?c.WGPUInstance = null,
    surface: ?c.WGPUSurface = null,
    adapter: ?c.WGPUAdapter = null,
    device: ?c.WGPUDevice = null,
    queue: ?c.WGPUQueue = null,

    // Initialize the application
    fn init(self: *Application) !void {
        std.debug.print("Initializing application...\n\n", .{});

        // ===================================================================
        // GLFW INITIALIZATION
        // ===================================================================

        std.debug.print("Initializing GLFW...\n", .{});

        if (c.glfwInit() == 0) {
            return error.GLFWInitFailed;
        }

        std.debug.print("✓ GLFW initialized!\n\n", .{});

        // ===================================================================
        // WINDOW CREATION
        // ===================================================================

        std.debug.print("Creating window...\n", .{});

        c.glfwWindowHint(c.GLFW_CLIENT_API, c.GLFW_NO_API);
        c.glfwWindowHint(c.GLFW_RESIZABLE, c.GLFW_FALSE);

        const window = c.glfwCreateWindow(
            640,
            480,
            "Lesson 06: First Color",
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

        // ===================================================================
        // SURFACE CREATION (NEW!)
        // ===================================================================

        std.debug.print("Creating surface...\n", .{});

        // Create a WebGPU surface from the GLFW window
        const surface = try wgpu.createSurfaceForWindow(instance, window);
        self.surface = surface;

        std.debug.print("✓ Surface created!\n\n", .{});

        // ===================================================================
        // ADAPTER REQUEST
        // ===================================================================

        std.debug.print("Requesting adapter...\n", .{});

        // Request adapter compatible with our surface
        const adapter = try wgpu.requestAdapter(instance, surface, c.WGPUPowerPreference_HighPerformance);
        self.adapter = adapter;

        std.debug.print("✓ Adapter acquired!\n\n", .{});

        // ===================================================================
        // DEVICE REQUEST
        // ===================================================================

        std.debug.print("Requesting device...\n", .{});

        // Request device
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
        // SURFACE CONFIGURATION (NEW!)
        // ===================================================================

        std.debug.print("Configuring surface...\n", .{});

        // Configure the surface
        _ = try wgpu.configureSurface(surface, adapter, device, .{ .width = 640, .height = 480 });

        std.debug.print("✓ Surface configured!\n\n", .{});
    }

    // Helper function to create and set a Metal layer for window (macOS only)
    fn getMetalLayer(window: *c.GLFWwindow) ?*anyopaque {
        // Get the NSWindow
        const ns_window = c.glfwGetCocoaWindow(window);
        if (ns_window == null) return null;

        // Define objc_msgSend with proper signatures
        const objc_msgSend_id = @extern(*const fn (?*anyopaque, ?*anyopaque) callconv(.c) ?*anyopaque, .{ .name = "objc_msgSend" });
        const objc_msgSend_void = @extern(*const fn (?*anyopaque, ?*anyopaque, ?*anyopaque) callconv(.c) void, .{ .name = "objc_msgSend" });

        // Get the CAMetalLayer class
        const ca_metal_layer_class = c.objc_getClass("CAMetalLayer");
        if (ca_metal_layer_class == null) return null;

        // Create a new CAMetalLayer: [[CAMetalLayer alloc] init]
        const sel_alloc = c.sel_getUid("alloc");
        const sel_init = c.sel_getUid("init");
        const metal_layer_alloc = objc_msgSend_id(ca_metal_layer_class, sel_alloc);
        const metal_layer = objc_msgSend_id(metal_layer_alloc, sel_init);
        if (metal_layer == null) return null;

        // Get the content view: [nsWindow contentView]
        const sel_contentView = c.sel_getUid("contentView");
        const content_view = objc_msgSend_id(ns_window, sel_contentView);
        if (content_view == null) return null;

        // Enable layer-backing: [contentView setWantsLayer:YES]
        const sel_setWantsLayer = c.sel_getUid("setWantsLayer:");
        const objc_msgSend_void_bool = @extern(*const fn (?*anyopaque, ?*anyopaque, bool) callconv(.c) void, .{ .name = "objc_msgSend" });
        objc_msgSend_void_bool(content_view, sel_setWantsLayer, true);

        // Set the metal layer: [contentView setLayer:metal_layer]
        const sel_setLayer = c.sel_getUid("setLayer:");
        objc_msgSend_void(content_view, sel_setLayer, metal_layer);

        return metal_layer;
    }

    // Platform-specific surface creation
    fn createSurfaceForWindow(self: *Application, instance: c.WGPUInstance, window: *c.GLFWwindow) !c.WGPUSurface {
        _ = self;

        if (@import("builtin").os.tag == .macos) {
            // macOS: Use Metal layer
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
            // Try X11 first, then Wayland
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

        // ===================================================================
        // THE RENDER LOOP
        // ===================================================================

        // This is the core pattern of real-time graphics:
        // 1. Get the next frame's target texture
        // 2. Record rendering commands
        // 3. Submit commands to GPU
        // 4. Present the result to the screen
        // 5. Repeat!

        while (c.glfwWindowShouldClose(self.window) == 0) {
            c.glfwPollEvents();

            // ===================================================================
            // STEP 1: Get the next target texture view
            // ===================================================================

            const target_view = self.getNextSurfaceTextureView() catch |err| {
                std.debug.print("Error getting surface texture view: {}\n", .{err});
                continue;
            };
            defer c.wgpuTextureViewRelease(target_view);

            // ===================================================================
            // STEP 2: Create a command encoder
            // ===================================================================

            // The command encoder is used to record GPU commands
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
            // STEP 3: Create and execute a render pass
            // ===================================================================

            // The render pass clears the screen with a color
            // This is where the actual GPU work is defined!

            // Define the clear color (R, G, B, A) - a nice blue
            const clear_color = c.WGPUColor{
                .r = 0.05,
                .g = 0.1,
                .b = 0.2,
                .a = 1.0,
            };

            // Configure the color attachment
            const color_attachment = c.WGPURenderPassColorAttachment{
                .nextInChain = null,
                .view = target_view,
                .depthSlice = c.WGPU_DEPTH_SLICE_UNDEFINED,
                .resolveTarget = null,
                .loadOp = c.WGPULoadOp_Clear, // Clear on load
                .storeOp = c.WGPUStoreOp_Store, // Store the result
                .clearValue = clear_color,
            };

            // Create the render pass descriptor
            const render_pass_desc = c.WGPURenderPassDescriptor{
                .nextInChain = null,
                .label = "Render Pass",
                .colorAttachmentCount = 1,
                .colorAttachments = &color_attachment,
                .depthStencilAttachment = null,
                .occlusionQuerySet = null,
                .timestampWrites = null,
            };

            // Begin the render pass
            const render_pass = c.wgpuCommandEncoderBeginRenderPass(encoder, &render_pass_desc);
            if (render_pass == null) {
                std.debug.print("Error: Failed to begin render pass!\n", .{});
                continue;
            }

            // End the render pass (we didn't draw anything, just cleared)
            c.wgpuRenderPassEncoderEnd(render_pass);
            c.wgpuRenderPassEncoderRelease(render_pass);

            // ===================================================================
            // STEP 4: Submit the commands to the GPU
            // ===================================================================

            // Finish encoding and get the command buffer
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

            // Submit to the queue
            c.wgpuQueueSubmit(self.queue.?, 1, &cmd_buffer);

            // ===================================================================
            // STEP 5: Present the result
            // ===================================================================

            c.wgpuSurfacePresent(self.surface.?);
        }

        std.debug.print("\nWindow closed by user.\n", .{});
    }

    // Cleanup resources
    fn terminate(self: *Application) void {
        std.debug.print("Cleaning up...\n", .{});

        // Release WebGPU resources in reverse order of creation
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
    std.debug.print("Lesson 06: First Color\n", .{});
    std.debug.print("=======================\n\n", .{});

    // ===================================================================
    // WHAT'S NEW IN THIS LESSON
    // ===================================================================

    // This lesson adds rendering! We:
    //
    // 1. Create a WebGPU surface from the GLFW window
    //    - This is platform-specific (Metal on macOS, D3D12 on Windows, etc.)
    //    - The surface represents the window's drawable area
    //
    // 2. Configure the surface
    //    - Set the texture format (what pixel format to use)
    //    - Set the presentation mode (VSync, etc.)
    //    - Set the dimensions
    //
    // 3. Implement the render loop
    //    - Get the next texture from the swap chain
    //    - Create a command encoder
    //    - Record a render pass that clears the screen
    //    - Submit commands to the GPU
    //    - Present the result
    //
    // This is the foundation for all rendering!
    // In the next lessons, we'll draw actual geometry instead of just clearing.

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

    // Surface:
    // - Represents the drawable area of a window
    // - Platform-specific creation (Metal, D3D12, Vulkan, etc.)
    // - Must be configured before use
    //
    // Surface Configuration:
    // - Texture format (pixel format)
    // - Presentation mode (VSync, mailbox, etc.)
    // - Dimensions (width, height)
    //
    // Render Loop:
    // - Get surface texture (swap chain)
    // - Create command encoder
    // - Record render pass
    // - Submit commands
    // - Present
    //
    // Render Pass:
    // - Color attachments (what to render to)
    // - Load/store operations (clear, load, store, discard)
    // - Clear color (RGBA)
    //
    // Next steps:
    // - In the next lesson, we'll learn about Zig patterns for WebGPU
    // - After that, we'll start drawing actual triangles!

    std.debug.print("\nNext: Learn about Zig patterns in 07-zig-patterns.zig\n", .{});
}
