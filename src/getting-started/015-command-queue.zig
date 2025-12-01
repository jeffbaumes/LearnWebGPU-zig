// Lesson 04: The Command Queue
//
// WebGPU uses a command queue to submit work to the GPU.
// The CPU and GPU run on different timelines, so we batch commands
// and submit them to be executed asynchronously on the GPU.
//
// Learning goals:
//   - Understand the CPU-GPU timeline separation
//   - Learn about command encoders and command buffers
//   - Submit commands to the queue
//   - Understand why we need to poll the device
//   - Use debug markers for GPU debugging
//
// Based on: https://eliemichel.github.io/LearnWebGPU/getting-started/the-command-queue.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

pub fn main() !void {
    std.debug.print("Lesson 04: The Command Queue\n", .{});
    std.debug.print("==============================\n\n", .{});

    // Create WebGPU instance (from Lesson 01)
    const instance = try wgpu.createInstance();
    defer c.wgpuInstanceRelease(instance);

    // Request adapter (from Lesson 02)
    std.debug.print("Requesting adapter...\n", .{});
    const adapter = try wgpu.requestAdapter(instance, null, c.WGPUPowerPreference_HighPerformance);
    defer c.wgpuAdapterRelease(adapter);
    std.debug.print("✓ Adapter acquired!\n", .{});

    // Request device (from Lesson 03)
    std.debug.print("Requesting device...\n", .{});
    const device = try wgpu.requestDevice(adapter, "My Device");
    defer c.wgpuDeviceRelease(device);
    std.debug.print("✓ Device created!\n\n", .{});

    // ===================================================================
    // THE COMMAND QUEUE
    // ===================================================================

    // What is the command queue?
    //
    // The CPU and GPU run on separate timelines. Sending individual commands
    // from CPU to GPU would be very slow due to communication latency.
    //
    // Instead, we:
    // 1. Record many commands into a "command buffer" on the CPU
    // 2. Submit the entire buffer to the queue all at once
    // 3. The GPU executes all commands in the buffer asynchronously
    //
    // This batching approach is much more efficient!

    std.debug.print("Getting the command queue...\n", .{});

    // Get the queue from the device
    // Each device has a default queue (we configured it in the device descriptor)
    const queue = c.wgpuDeviceGetQueue(device);
    if (queue == null) {
        return error.QueueCreationFailed;
    }
    defer c.wgpuQueueRelease(queue);

    std.debug.print("✓ Queue obtained!\n\n", .{});

    // ===================================================================
    // CREATING AND SUBMITTING COMMANDS
    // ===================================================================

    std.debug.print("Creating a command encoder...\n", .{});

    // A command encoder is used to record commands
    // Think of it like a recording device for GPU instructions
    const encoder_desc = c.WGPUCommandEncoderDescriptor{
        .nextInChain = null,
        .label = "My Command Encoder",
    };

    const encoder = c.wgpuDeviceCreateCommandEncoder(device, &encoder_desc);
    if (encoder == null) {
        return error.CommandEncoderCreationFailed;
    }
    defer c.wgpuCommandEncoderRelease(encoder);

    std.debug.print("✓ Command encoder created!\n\n", .{});

    // Record some commands
    // For now, we'll just use a debug marker (a GPU profiling tool)
    std.debug.print("Recording commands...\n", .{});

    // Insert a debug marker - this shows up in GPU debugging tools
    // like RenderDoc, PIX, or Xcode's Metal debugger
    c.wgpuCommandEncoderInsertDebugMarker(encoder, "First Debug Marker");
    std.debug.print("  - Inserted debug marker\n", .{});

    // We could insert other commands here:
    // - Render passes (drawing)
    // - Compute passes (GPU computation)
    // - Copy operations (moving data)
    // - etc.
    //
    // For now, we're just demonstrating the command submission workflow.

    std.debug.print("\n", .{});

    // Finish encoding - this creates a command buffer
    std.debug.print("Finishing command buffer...\n", .{});

    const cmd_buffer_desc = c.WGPUCommandBufferDescriptor{
        .nextInChain = null,
        .label = "My Command Buffer",
    };

    const command_buffer = c.wgpuCommandEncoderFinish(encoder, &cmd_buffer_desc);
    if (command_buffer == null) {
        return error.CommandBufferCreationFailed;
    }
    defer c.wgpuCommandBufferRelease(command_buffer);

    std.debug.print("✓ Command buffer created!\n\n", .{});

    // Submit the command buffer to the queue
    std.debug.print("Submitting commands to GPU...\n", .{});

    c.wgpuQueueSubmit(queue, 1, &command_buffer);

    std.debug.print("✓ Commands submitted!\n\n", .{});

    // ===================================================================
    // ASYNCHRONOUS EXECUTION
    // ===================================================================

    // The commands are now executing on the GPU asynchronously!
    //
    // Important note: The CPU and GPU run in parallel. When we call wgpuQueueSubmit(),
    // the commands are sent to the GPU, but they may not complete immediately.
    //
    // In a real application with a render loop:
    // - You would submit commands each frame
    // - The GPU processes commands while the CPU prepares the next frame
    // - This parallelism is what makes graphics programming efficient!
    //
    // For simple programs like this, the commands may complete before we exit.
    // Later lessons will show how to wait for GPU work or synchronize CPU/GPU.

    std.debug.print("GPU is processing commands asynchronously...\n", .{});
    std.debug.print("(In a real app, this would happen during the render loop)\n\n", .{});

    // ===================================================================
    // QUEUE OPERATIONS
    // ===================================================================

    std.debug.print("Other queue operations:\n", .{});

    // The queue has other useful methods:

    // 1. Write to a buffer directly (we'll use this more in later lessons)
    std.debug.print("  - wgpuQueueWriteBuffer(): Upload data to GPU buffers\n", .{});

    // 2. Write to a texture directly
    std.debug.print("  - wgpuQueueWriteTexture(): Upload image data to GPU textures\n", .{});

    // 3. Get notified when work completes
    std.debug.print("  - wgpuQueueOnSubmittedWorkDone(): Callback when GPU finishes\n", .{});

    // These methods are alternatives to using command buffers for data transfer
    // and are often more convenient for simple uploads.

    // What we learned:
    // - The CPU and GPU run on separate timelines
    // - We batch commands in command buffers for efficiency
    // - Command encoders record commands
    // - Command buffers are submitted to the queue
    // - The GPU executes commands asynchronously
    // - The queue provides multiple ways to submit work
    // - Debug markers help with GPU profiling and debugging
    // - Later lessons will show synchronization and waiting for GPU work

    std.debug.print("\nNext: Learn about opening a window in 05-opening-window.zig\n", .{});
}
