// Lesson 03: The Device
//
// After selecting an adapter (GPU), we need to create a device.
// A device represents a logical connection to the GPU and owns all resources.
//
// Learning goals:
//   - Understand what a device is and why we need it
//   - Request a device from an adapter using async callbacks
//   - Configure device features and limits
//   - Set up error callbacks for debugging
//   - Learn about device lost callback
//
// Based on: https://eliemichel.github.io/LearnWebGPU/getting-started/adapter-and-device/the-device.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

pub fn main() !void {
    std.debug.print("Lesson 03: The Device\n", .{});
    std.debug.print("========================\n\n", .{});

    // Create WebGPU instance (from Lesson 01)
    const instance = try wgpu.createInstance();
    defer c.wgpuInstanceRelease(instance);

    // Request adapter (from Lesson 02)
    std.debug.print("Requesting adapter...\n", .{});
    const adapter = try wgpu.requestAdapter(
        instance,
        null,
        c.WGPUPowerPreference_HighPerformance,
    );
    defer c.wgpuAdapterRelease(adapter);

    std.debug.print("✓ Adapter acquired!\n\n", .{});

    // What is a device?
    // A device is a logical connection to the GPU that:
    // - Owns all GPU resources (buffers, textures, pipelines, etc.)
    // - Provides methods to create these resources
    // - Has a command queue for submitting work to the GPU
    //
    // Important: Once the device is created, use the device's limits,
    // not the adapter's limits, to determine what you can do.

    std.debug.print("Requesting device...\n", .{});

    // Inspect adapter capabilities before requesting device
    var supported_limits: c.WGPUSupportedLimits = std.mem.zeroes(c.WGPUSupportedLimits);
    supported_limits.nextInChain = null;
    _ = c.wgpuAdapterGetLimits(adapter, &supported_limits);

    std.debug.print("Adapter supports:\n", .{});
    std.debug.print("  Max bind groups: {}\n", .{supported_limits.limits.maxBindGroups});
    std.debug.print("  Max texture size: {}x{}\n\n", .{
        supported_limits.limits.maxTextureDimension2D,
        supported_limits.limits.maxTextureDimension2D,
    });

    // Request device using the utility function
    // This handles the async callback and sets up error callbacks for us
    const device = try wgpu.requestDevice(adapter, "My Device");
    defer c.wgpuDeviceRelease(device);

    std.debug.print("✓ Device created successfully!\n\n", .{});

    // Inspect the device we got
    inspectDevice(device);

    // Get the queue from the device
    // The queue is how we submit commands to the GPU
    const queue = c.wgpuDeviceGetQueue(device);
    if (queue == null) {
        return error.QueueCreationFailed;
    }
    defer c.wgpuQueueRelease(queue);

    std.debug.print("\n✓ Queue obtained!\n", .{});

    // What we learned:
    // - Devices are logical connections to the GPU
    // - We request devices from adapters (now simplified with wgpu.requestDevice())
    // - Devices own all GPU resources (buffers, textures, etc.)
    // - Error callbacks are automatically set up by wgpu.requestDevice() for debugging
    // - The device provides a queue for submitting GPU commands
    // - Always use device limits, not adapter limits, after creation
    //
    // Note: The async callback and error callback setup is now handled by
    // wgpu.requestDevice() in webgpu_utils.zig, but it works the same way.

    std.debug.print("\nNext: Learn about the command queue in 015-command-queue.zig\n", .{});
}

// Helper function to inspect device capabilities
fn inspectDevice(device: c.WGPUDevice) void {
    std.debug.print("Device Information:\n", .{});

    // Get device limits
    var limits: c.WGPUSupportedLimits = std.mem.zeroes(c.WGPUSupportedLimits);
    limits.nextInChain = null;
    _ = c.wgpuDeviceGetLimits(device, &limits);

    std.debug.print("  Max texture dimension 1D: {}\n", .{limits.limits.maxTextureDimension1D});
    std.debug.print("  Max texture dimension 2D: {}\n", .{limits.limits.maxTextureDimension2D});
    std.debug.print("  Max texture dimension 3D: {}\n", .{limits.limits.maxTextureDimension3D});
    std.debug.print("  Max bind groups: {}\n", .{limits.limits.maxBindGroups});
    std.debug.print("  Max bindings per bind group: {}\n", .{limits.limits.maxBindingsPerBindGroup});
    std.debug.print("  Max buffer size: {} bytes\n", .{limits.limits.maxBufferSize});
    std.debug.print("  Max vertex buffers: {}\n", .{limits.limits.maxVertexBuffers});
    std.debug.print("  Max vertex attributes: {}\n", .{limits.limits.maxVertexAttributes});

    // Check if device has specific features
    const has_depth_clip = c.wgpuDeviceHasFeature(device, c.WGPUFeatureName_DepthClipControl);
    std.debug.print("  Supports depth clip control: {}\n", .{has_depth_clip != 0});
}
