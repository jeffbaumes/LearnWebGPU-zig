# Common Utilities for WysiWGPU Lessons

This directory contains shared utility code used across all lessons to reduce duplication and improve maintainability.

## Files

### `c_imports.zig`
Centralizes all C interop imports for WebGPU and GLFW.

**Usage:**
```zig
const c = @import("../common/c_imports.zig").c;
```

**Provides:**
- WebGPU C API (`webgpu.h`)
- GLFW windowing API (`glfw3.h`)
- Platform-specific native window access (macOS Cocoa, Linux X11/Wayland, Windows Win32)

### `webgpu_utils.zig`
Provides common WebGPU patterns and helper functions.

**Usage:**
```zig
const wgpu = @import("../common/webgpu_utils.zig");
const c = @import("../common/c_imports.zig").c;
```

## Available Utilities

### Instance & Adapter

```zig
// Create WebGPU instance
const instance = try wgpu.createInstance();

// Request adapter (waits for completion)
const adapter = try wgpu.requestAdapter(
    instance,
    surface,  // or null for headless
    c.WGPUPowerPreference_HighPerformance,
);
```

### Device

```zig
// Request device with error callbacks (waits for completion)
const device = try wgpu.requestDevice(adapter, "My Device");

// Get the queue
const queue = c.wgpuDeviceGetQueue(device);
```

### Surface Creation & Configuration

```zig
// Platform-specific surface creation (macOS Metal, Linux X11/Wayland, Win32)
const surface = try wgpu.createSurfaceForWindow(instance, window);

// Configure surface
const surface_format = try wgpu.configureSurface(
    surface,
    adapter,
    device,
    .{
        .width = 640,
        .height = 480,
        .present_mode = c.WGPUPresentMode_Fifo,
    },
);
```

### Texture Views

```zig
// Get next frame's texture view
const target_view = try wgpu.getNextSurfaceTextureView(surface);
defer c.wgpuTextureViewRelease(target_view);
```

### Shaders

```zig
// Create shader module from WGSL source
const shader_module = try wgpu.createShaderModule(
    device,
    shader_source,
    "My Shader",
);
defer c.wgpuShaderModuleRelease(shader_module);
```

### Pipeline State Defaults

```zig
// Use default pipeline states
const blend_state = wgpu.default_blend_state;
const multisample_state = wgpu.default_multisample_state;
const primitive_state = wgpu.default_primitive_state;
```

### Render Pass

```zig
// Begin render pass with default clear color
const render_pass = wgpu.beginRenderPass(
    encoder,
    target_view,
    wgpu.ClearColor,  // Default dark gray
);

// Or use custom clear color
const render_pass = wgpu.beginRenderPass(
    encoder,
    target_view,
    .{ .r = 1.0, .g = 0.0, .b = 0.0, .a = 1.0 },
);
```

### Command Buffers

```zig
// Create command encoder
const encoder = try wgpu.createCommandEncoder(device, "Command Encoder");
defer c.wgpuCommandEncoderRelease(encoder);

// Finish encoding
const cmd_buffer = try wgpu.finishCommandEncoder(encoder, "Command Buffer");
defer c.wgpuCommandBufferRelease(cmd_buffer);

// Submit
c.wgpuQueueSubmit(queue, 1, &cmd_buffer);
```

## Example: Before and After

### Before (Duplicated Code)

```zig
const c = @cImport({
    @cInclude("webgpu/webgpu.h");
    @cDefine("GLFW_INCLUDE_NONE", "1");
    @cInclude("GLFW/glfw3.h");
    // ... 20+ more lines of platform-specific imports
});

// ... 50+ lines for adapter request callback
// ... 50+ lines for device request callback
// ... 30+ lines for device error callback
// ... 200+ lines for platform-specific surface creation
// ... 40+ lines for surface configuration
// ... 30+ lines for texture view creation
// ... etc.
```

### After (Using Common Utilities)

```zig
const wgpu = @import("../common/webgpu_utils.zig");
const c = @import("../common/c_imports.zig").c;

// Instance and adapter
const instance = try wgpu.createInstance();
const adapter = try wgpu.requestAdapter(instance, surface, c.WGPUPowerPreference_HighPerformance);
const device = try wgpu.requestDevice(adapter, "My Device");

// Surface
const surface = try wgpu.createSurfaceForWindow(instance, window);
const format = try wgpu.configureSurface(surface, adapter, device, .{});

// Rendering
const target_view = try wgpu.getNextSurfaceTextureView(surface);
const encoder = try wgpu.createCommandEncoder(device, "Encoder");
const render_pass = wgpu.beginRenderPass(encoder, target_view, wgpu.ClearColor);
// ... do rendering ...
const cmd_buffer = try wgpu.finishCommandEncoder(encoder, "Commands");
c.wgpuQueueSubmit(queue, 1, &cmd_buffer);
```

## Benefits

1. **Reduced Duplication**: ~70-80% less boilerplate in lesson files
2. **Better Maintainability**: Fixes and improvements in one place
3. **Clearer Lessons**: Focus on what's unique to each lesson
4. **Consistency**: Same error handling and patterns everywhere
5. **Educational**: Lessons highlight the key concepts, not the setup

## Migration Guide

To update an existing lesson to use these utilities:

1. **Replace C imports:**
   ```zig
   const c = @import("../common/c_imports.zig").c;
   const wgpu = @import("../common/webgpu_utils.zig");
   ```

2. **Replace adapter request:**
   ```zig
   // Before: 50+ lines
   // After:
   const adapter = try wgpu.requestAdapter(instance, surface, c.WGPUPowerPreference_HighPerformance);
   ```

3. **Replace device request:**
   ```zig
   // Before: 80+ lines
   // After:
   const device = try wgpu.requestDevice(adapter, "My Device");
   ```

4. **Replace surface creation:**
   ```zig
   // Before: 200+ lines of platform-specific code
   // After:
   const surface = try wgpu.createSurfaceForWindow(instance, window);
   ```

5. **Replace surface configuration:**
   ```zig
   // Before: 40+ lines
   // After:
   const format = try wgpu.configureSurface(surface, adapter, device, .{
       .width = 640,
       .height = 480,
   });
   ```

6. **Use helper functions throughout:**
   - Replace custom `getNextSurfaceTextureView()` with `wgpu.getNextSurfaceTextureView(surface)`
   - Replace custom `createShaderModule()` with `wgpu.createShaderModule(device, source, label)`
   - Use `wgpu.default_blend_state`, `wgpu.default_multisample_state`, etc.

## Notes

- The utilities preserve the same error handling and patterns as the original code
- All platform-specific code (macOS/Linux/Windows) is handled internally
- Lesson files can still override or customize behavior when needed
- The focus remains on teaching WebGPU concepts, not boilerplate setup
