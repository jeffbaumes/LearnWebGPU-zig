// Lesson 02: The Adapter
//
// After creating a WebGPU instance, we need to select which GPU to use.
// A "physical device" in WebGPU is called an "adapter".
//
// Learning goals:
//   - Understand what an adapter is
//   - Request an adapter from the instance
//   - Learn about adapter properties
//   - Understand async operations in WebGPU
//
// Based on: https://eliemichel.github.io/LearnWebGPU/getting-started/adapter-and-device/the-adapter.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

pub fn main() !void {
    std.debug.print("Lesson 02: The Adapter\n", .{});
    std.debug.print("========================\n\n", .{});

    // First, create the WebGPU instance (from Lesson 01)
    const instance = try wgpu.createInstance();
    defer c.wgpuInstanceRelease(instance);

    std.debug.print("Requesting GPU adapter...\n", .{});

    // What is an adapter?
    // An adapter represents a physical GPU in your system.
    // You might have multiple adapters:
    // - Integrated GPU (like Intel Graphics)
    // - Discrete GPU (like AMD/NVIDIA card)
    // - Software renderer (fallback)

    // Request an adapter
    // We can specify preferences for which adapter to use
    // The requestAdapter() utility handles the async callback for us
    const adapter = try wgpu.requestAdapter(
        instance,
        null, // No window surface yet
        c.WGPUPowerPreference_HighPerformance, // Prefer discrete GPU
    );
    defer c.wgpuAdapterRelease(adapter);

    std.debug.print("✓ Adapter acquired!\n\n", .{});

    // Get adapter info to see what GPU we're using
    var info: c.WGPUAdapterInfo = std.mem.zeroes(c.WGPUAdapterInfo);
    c.wgpuAdapterGetInfo(adapter, &info);

    std.debug.print("Adapter Information:\n", .{});
    if (info.vendor != null) {
        std.debug.print("  Vendor: {s}\n", .{info.vendor});
    }
    if (info.architecture != null) {
        std.debug.print("  Architecture: {s}\n", .{info.architecture});
    }
    if (info.device != null) {
        std.debug.print("  Device: {s}\n", .{info.device});
    }
    if (info.description != null) {
        std.debug.print("  Description: {s}\n", .{info.description});
    }
    std.debug.print("  Backend: {}\n", .{info.backendType});
    std.debug.print("  Adapter Type: {}\n", .{info.adapterType});

    // Get adapter limits (what the GPU is capable of)
    var limits: c.WGPUSupportedLimits = std.mem.zeroes(c.WGPUSupportedLimits);
    limits.nextInChain = null;
    _ = c.wgpuAdapterGetLimits(adapter, &limits);

    std.debug.print("\nAdapter Limits (examples):\n", .{});
    std.debug.print("  Max texture size 2D: {}x{}\n", .{
        limits.limits.maxTextureDimension2D,
        limits.limits.maxTextureDimension2D,
    });
    std.debug.print("  Max bind groups: {}\n", .{limits.limits.maxBindGroups});
    std.debug.print("  Max buffer size: {} bytes\n", .{limits.limits.maxBufferSize});

    // What we learned:
    // - Adapters represent physical GPUs
    // - WebGPU uses async callbacks for many operations (handled by wgpu.requestAdapter())
    // - We can query adapter properties and capabilities
    // - WebGPU lets us choose which GPU to use
    // - On macOS, this will typically be your Metal-compatible GPU
    //
    // Note: The async callback complexity is now handled by wgpu.requestAdapter()
    // in webgpu_utils.zig, but it still works the same way under the hood.

    std.debug.print("\nNext: Learn about devices in 010-device.zig\n", .{});
}
