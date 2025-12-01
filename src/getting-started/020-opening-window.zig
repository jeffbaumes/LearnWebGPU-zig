// Lesson 05: Opening a Window
//
// Before we can render anything with WebGPU, we need a window to display it in.
// GLFW is a cross-platform library for creating windows and handling input.
//
// Learning goals:
//   - Initialize GLFW for windowing
//   - Create a window without a graphics API (GLFW_NO_API)
//   - Implement a basic application structure with init/loop/cleanup
//   - Understand the main event loop pattern
//   - Learn about GLFW window hints
//
// Based on: https://eliemichel.github.io/LearnWebGPU/getting-started/opening-a-window.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// Application structure to organize our code
// This pattern separates initialization, main loop, and cleanup
const Application = struct {
    window: ?*c.GLFWwindow = null,
    instance: ?c.WGPUInstance = null,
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

        // Initialize GLFW - returns 0 on failure
        if (c.glfwInit() == 0) {
            return error.GLFWInitFailed;
        }

        std.debug.print("✓ GLFW initialized!\n\n", .{});

        // ===================================================================
        // WINDOW CREATION
        // ===================================================================

        std.debug.print("Creating window...\n", .{});

        // Window hints tell GLFW how to configure the window
        // We need to tell GLFW NOT to create an OpenGL context
        // because we're using WebGPU instead!
        c.glfwWindowHint(c.GLFW_CLIENT_API, c.GLFW_NO_API);

        // Also, for now, make the window non-resizable
        // (resizing adds complexity we'll handle in a later lesson)
        c.glfwWindowHint(c.GLFW_RESIZABLE, c.GLFW_FALSE);

        // Create the window
        // Parameters: width, height, title, monitor (for fullscreen), share
        const window = c.glfwCreateWindow(
            640, // width
            480, // height
            "Lesson 05: Opening a Window", // title
            null, // monitor (null = windowed mode)
            null, // share (for OpenGL context sharing - we don't need this)
        );

        if (window == null) {
            return error.WindowCreationFailed;
        }

        self.window = window;
        std.debug.print("✓ Window created (640x480)!\n\n", .{});

        // ===================================================================
        // WEBGPU INITIALIZATION
        // ===================================================================

        // Now we initialize WebGPU as we did in previous lessons
        // In the next lesson, we'll connect WebGPU to this window!

        std.debug.print("Initializing WebGPU...\n", .{});

        // Create instance
        const instance = try wgpu.createInstance();
        self.instance = instance;

        // Request adapter
        const adapter = try wgpu.requestAdapter(instance, null, c.WGPUPowerPreference_HighPerformance);
        self.adapter = adapter;

        // Request device
        const device = try wgpu.requestDevice(adapter, "My Device");
        self.device = device;

        // Get the queue
        const queue = c.wgpuDeviceGetQueue(device);
        if (queue == null) {
            return error.QueueCreationFailed;
        }
        self.queue = queue;

        std.debug.print("✓ WebGPU initialized!\n\n", .{});
    }

    // Main application loop
    fn mainLoop(self: *Application) void {
        std.debug.print("Entering main loop...\n", .{});
        std.debug.print("(Close the window to exit)\n\n", .{});

        // The main loop runs until the user closes the window
        // glfwWindowShouldClose() checks if the user clicked the close button
        while (c.glfwWindowShouldClose(self.window) == 0) {
            // Poll for events (keyboard, mouse, window resize, etc.)
            // This processes the event queue and calls any registered callbacks
            c.glfwPollEvents();

            // In future lessons, we'll add rendering code here!
            // For now, we just have an empty window with no drawing.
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
    std.debug.print("Lesson 05: Opening a Window\n", .{});
    std.debug.print("============================\n\n", .{});

    // ===================================================================
    // APPLICATION STRUCTURE
    // ===================================================================

    // This lesson introduces a better code organization pattern:
    //
    // 1. init()      - Initialize GLFW, create window, setup WebGPU
    // 2. mainLoop()  - Run the event loop until window closes
    // 3. terminate() - Clean up all resources
    //
    // This separation of concerns makes the code:
    // - Easier to understand
    // - Easier to extend
    // - More similar to real-world application structure
    //
    // It also prepares us for future lessons where we'll add:
    // - Rendering code (in mainLoop)
    // - Resource initialization (in init)
    // - More complex cleanup (in terminate)

    var app = Application{};

    // Initialize everything
    app.init() catch |err| {
        std.debug.print("Error during initialization: {}\n", .{err});
        app.terminate();
        return err;
    };

    // Run the main loop
    app.mainLoop();

    // Clean up
    app.terminate();

    // ===================================================================
    // WHAT WE LEARNED
    // ===================================================================

    // GLFW:
    // - glfwInit() initializes the library
    // - glfwWindowHint() sets window creation parameters
    // - GLFW_CLIENT_API + GLFW_NO_API tells GLFW not to create an OpenGL context
    // - glfwCreateWindow() creates a window
    // - glfwPollEvents() processes window events
    // - glfwWindowShouldClose() checks if the window should close
    // - glfwDestroyWindow() destroys the window
    // - glfwTerminate() cleans up GLFW

    // Application structure:
    // - Separate init/mainLoop/terminate for better organization
    // - Use a struct to hold application state
    // - Handle errors during initialization
    // - Clean up resources in reverse order of creation

    // Next steps:
    // - In the next lesson, we'll connect WebGPU to the window surface
    // - This will allow us to actually render something to the screen!

    std.debug.print("\nNext: Learn about rendering colors in 06-first-color.zig\n", .{});
}
