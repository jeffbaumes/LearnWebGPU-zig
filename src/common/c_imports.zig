// Common C imports for WebGPU and GLFW
// This module centralizes all C interop code used across lessons

const builtin = @import("builtin");

pub const c = @cImport({
    // WebGPU API
    @cInclude("webgpu/webgpu.h");

    // GLFW windowing (without conflicting GL headers)
    @cDefine("GLFW_INCLUDE_NONE", "1");
    @cInclude("GLFW/glfw3.h");

    // Platform-specific native window access
    if (builtin.os.tag == .macos) {
        @cDefine("GLFW_EXPOSE_NATIVE_COCOA", "1");
        @cInclude("objc/message.h");
        @cInclude("objc/runtime.h");
    } else if (builtin.os.tag == .linux) {
        @cDefine("GLFW_EXPOSE_NATIVE_X11", "1");
        @cDefine("GLFW_EXPOSE_NATIVE_WAYLAND", "1");
    } else if (builtin.os.tag == .windows) {
        @cDefine("GLFW_EXPOSE_NATIVE_WIN32", "1");
    }
    @cInclude("GLFW/glfw3native.h");
});
