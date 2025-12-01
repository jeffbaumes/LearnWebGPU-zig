// Lesson 01: Hello WebGPU
//
// This lesson introduces the absolute basics of WebGPU initialization.
// We'll create a WebGPU instance and verify it works.
//
// Learning goals:
//   - Understand what WebGPU is
//   - Create a WebGPU instance
//   - Basic Zig program structure
//   - Error handling with try/catch
//
// Based on: https://eliemichel.github.io/LearnWebGPU/getting-started/hello-webgpu.html

const std = @import("std");

// Import WebGPU C API using @cImport
const c = @cImport({
    @cInclude("webgpu/webgpu.h");
});

pub fn main() !void {
    std.debug.print("Lesson 01: Hello WebGPU\n", .{});
    std.debug.print("========================\n\n", .{});

    // What is WebGPU?
    // WebGPU is a modern graphics API that provides low-level access to GPU hardware.
    // It's the successor to WebGL and works on native platforms too (not just web).
    //
    // The first step is creating a WebGPU instance, which is the entry point to the API.

    std.debug.print("Creating WebGPU instance...\n", .{});

    // Create an instance descriptor
    // This structure tells WebGPU how we want to initialize the instance.
    // For now, we'll use the defaults (nextInChain = null means no extensions).
    const instance_desc = c.WGPUInstanceDescriptor{
        .nextInChain = null,
    };

    // Create the WebGPU instance
    // This is the main entry point to the WebGPU API.
    // On macOS, this will use the wgpu-native implementation with Metal backend.
    const instance = c.wgpuCreateInstance(&instance_desc);

    // Check if instance creation succeeded
    if (instance == null) {
        std.debug.print("Error: Failed to create WebGPU instance!\n", .{});
        return error.WebGPUInstanceCreationFailed;
    }

    // Don't forget to clean up! WebGPU uses reference counting.
    // When we're done with the instance, we must release it to free resources.
    defer c.wgpuInstanceRelease(instance);

    std.debug.print("✓ WebGPU instance created successfully!\n", .{});
    std.debug.print("✓ Using wgpu-native (Metal backend on macOS)\n\n", .{});

    // What we learned:
    // - WebGPU uses explicit initialization (no globals)
    // - All WebGPU objects use reference counting (create/release)
    // - Zig's 'defer' is perfect for cleanup
    // - Error handling is explicit (no exceptions)
    // - We can use C libraries directly with @cImport

    std.debug.print("Next: Learn about adapters in 02-adapter.zig\n", .{});
}
