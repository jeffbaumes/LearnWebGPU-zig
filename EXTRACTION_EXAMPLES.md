# WysiWGPU - Extraction Examples

This document provides concrete code examples showing how patterns can be extracted into reusable utilities.

## 1. Render Pass Setup - Before and After

### Before (Current Implementation - ~20 lines)

```zig
// From 034-index-buffer.zig, mainLoop method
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
```

### After (With Utility Function - ~3 lines)

```zig
// In webgpu_utils.zig
pub fn beginRenderPass(
    encoder: c.WGPUCommandEncoder,
    target_view: c.WGPUTextureView,
    clear_color: ?c.WGPUColor,
) !c.WGPURenderPassEncoder {
    const color = clear_color orelse default_clear_color;
    
    const color_attachment = c.WGPURenderPassColorAttachment{
        .nextInChain = null,
        .view = target_view,
        .depthSlice = c.WGPU_DEPTH_SLICE_UNDEFINED,
        .resolveTarget = null,
        .loadOp = c.WGPULoadOp_Clear,
        .storeOp = c.WGPUStoreOp_Store,
        .clearValue = color,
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
        return error.RenderPassCreationFailed;
    }
    return render_pass.?;
}

// In lesson code
const render_pass = try wgpu.beginRenderPass(encoder, target_view, null);
// or with custom color:
// const render_pass = try wgpu.beginRenderPass(encoder, target_view, my_clear_color);
```

**Reduction:** 20 lines → 3 lines per lesson

---

## 2. Vertex Buffer Creation - Before and After

### Before (Current Implementation - ~17 lines)

```zig
// From 032-vertex-attribute.zig, init method
const vertex_data = [_]f32{
    -0.5, -0.5,
    0.5, -0.5,
    0.0, 0.5,
};

const buffer_desc = c.WGPUBufferDescriptor{
    .nextInChain = null,
    .label = "Vertex Buffer",
    .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Vertex,
    .size = @sizeOf(@TypeOf(vertex_data)),
    .mappedAtCreation = 0,
};

const vertex_buffer = c.wgpuDeviceCreateBuffer(device, &buffer_desc);
if (vertex_buffer == null) {
    return error.BufferCreationFailed;
}
self.vertex_buffer = vertex_buffer;

c.wgpuQueueWriteBuffer(
    queue,
    vertex_buffer.?,
    0,
    &vertex_data,
    @sizeOf(@TypeOf(vertex_data)),
);
```

### After (With Utility Function - ~4 lines)

```zig
// In webgpu_utils.zig
pub fn createVertexBuffer(
    device: c.WGPUDevice,
    queue: c.WGPUQueue,
    data: []const u8,
    size: u64,
    label: [*c]const u8,
) !c.WGPUBuffer {
    const buffer_desc = c.WGPUBufferDescriptor{
        .nextInChain = null,
        .label = label,
        .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Vertex,
        .size = size,
        .mappedAtCreation = 0,
    };

    const buffer = c.wgpuDeviceCreateBuffer(device, &buffer_desc);
    if (buffer == null) {
        return error.BufferCreationFailed;
    }

    c.wgpuQueueWriteBuffer(queue, buffer.?, 0, data.ptr, size);
    return buffer.?;
}

// In lesson code
const vertex_data = [_]f32{ -0.5, -0.5, 0.5, -0.5, 0.0, 0.5 };
self.vertex_buffer = try wgpu.createVertexBuffer(
    device,
    queue,
    std.mem.sliceAsBytes(&vertex_data),
    @sizeOf(@TypeOf(vertex_data)),
    "Vertex Buffer",
);
```

**Reduction:** 17 lines → 4 lines per lesson

---

## 3. Index Buffer Creation - Before and After

### Before (Current Implementation in 034 - ~24 lines)

```zig
const index_data = [_]u16{
    0, 1, 2,
    0, 2, 3,
};

// Alignment padding logic
var index_buffer_size: u64 = @sizeOf(@TypeOf(index_data));
index_buffer_size = (index_buffer_size + 3) & ~@as(u64, 3);

const index_buffer_desc = c.WGPUBufferDescriptor{
    .nextInChain = null,
    .label = "Index Buffer",
    .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Index,
    .size = index_buffer_size,
    .mappedAtCreation = 0,
};

const index_buffer = c.wgpuDeviceCreateBuffer(device, &index_buffer_desc);
if (index_buffer == null) {
    return error.BufferCreationFailed;
}
self.index_buffer = index_buffer;

c.wgpuQueueWriteBuffer(
    queue,
    index_buffer.?,
    0,
    &index_data,
    @sizeOf(@TypeOf(index_data)),
);

self.index_count = index_data.len;
```

### After (With Utility Function - ~6 lines)

```zig
// In webgpu_utils.zig
pub fn alignedSize(size: u64) u64 {
    return (size + 3) & ~@as(u64, 3);
}

pub fn createIndexBuffer(
    device: c.WGPUDevice,
    queue: c.WGPUQueue,
    indices: []const u16,
    allocator: ?std.mem.Allocator,
    label: [*c]const u8,
) !struct { buffer: c.WGPUBuffer, count: u32 } {
    const data_size = indices.len * @sizeOf(u16);
    const padded_size = alignedSize(data_size);

    const buffer_desc = c.WGPUBufferDescriptor{
        .nextInChain = null,
        .label = label,
        .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Index,
        .size = padded_size,
        .mappedAtCreation = 0,
    };

    const buffer = c.wgpuDeviceCreateBuffer(device, &buffer_desc);
    if (buffer == null) {
        return error.BufferCreationFailed;
    }

    // Handle padding if needed
    if (padded_size == data_size) {
        c.wgpuQueueWriteBuffer(queue, buffer.?, 0, std.mem.sliceAsBytes(indices).ptr, data_size);
    } else if (allocator) |alloc| {
        var padded = try alloc.alloc(u8, padded_size);
        defer alloc.free(padded);
        @memset(padded, 0);
        @memcpy(padded[0..data_size], std.mem.sliceAsBytes(indices));
        c.wgpuQueueWriteBuffer(queue, buffer.?, 0, padded.ptr, padded_size);
    } else {
        return error.AllocatorRequired;
    }

    return .{ .buffer = buffer.?, .count = @intCast(indices.len) };
}

// In lesson code
const index_data = [_]u16{ 0, 1, 2, 0, 2, 3 };
const index_result = try wgpu.createIndexBuffer(
    device, queue, &index_data, allocator, "Index Buffer"
);
self.index_buffer = index_result.buffer;
self.index_count = index_result.count;
```

**Reduction:** 24 lines → 6 lines per lesson

---

## 4. Command Encoder + Submit Cycle - Before and After

### Before (Current Implementation - ~30 lines)

```zig
// From 034-index-buffer.zig, mainLoop method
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

// ... render pass code ...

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
```

### After (With Utility Function - ~15 lines)

```zig
// In webgpu_utils.zig
pub fn withCommandEncoder(
    device: c.WGPUDevice,
    queue: c.WGPUQueue,
    callback: fn(c.WGPUCommandEncoder) !void,
    label: [*c]const u8,
) !void {
    const encoder = try createCommandEncoder(device, label);
    defer c.wgpuCommandEncoderRelease(encoder);

    try callback(encoder);

    const cmd_buffer = try finishCommandEncoder(encoder, "Command Buffer");
    defer c.wgpuCommandBufferRelease(cmd_buffer);

    c.wgpuQueueSubmit(queue, 1, &cmd_buffer);
}

// In lesson code
try wgpu.withCommandEncoder(
    self.device.?,
    self.queue.?,
    struct {
        fn renderFrame(encoder: c.WGPUCommandEncoder) !void {
            const render_pass = try wgpu.beginRenderPass(encoder, target_view, null);
            defer c.wgpuRenderPassEncoderRelease(render_pass);
            
            // ... rendering code ...
        }
    }.renderFrame,
    "Render Encoder",
);
```

**Reduction:** 30 lines → 15 lines (with callback approach)

---

## 5. Main Loop - Before and After

### Before (Current Implementation - ~100 lines)

```zig
// From 034-index-buffer.zig
fn mainLoop(self: *Application) !void {
    std.debug.print("Entering main loop...\n", .{});
    std.debug.print("(Close the window to exit)\n\n", .{});

    while (c.glfwWindowShouldClose(self.window) == 0) {
        c.glfwPollEvents();

        const target_view = self.getNextSurfaceTextureView() catch |err| {
            std.debug.print("Error getting surface texture view: {}\n", .{err});
            continue;
        };
        defer c.wgpuTextureViewRelease(target_view);

        // Create encoder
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

        // Render pass + drawing code...
        // (many lines)

        // Finish encoder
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
```

### After (With Utility Function - ~30 lines)

```zig
// In webgpu_utils.zig
pub fn runMainLoop(
    window: *c.GLFWwindow,
    surface: c.WGPUSurface,
    device: c.WGPUDevice,
    queue: c.WGPUQueue,
    frame_callback: fn(c.WGPUTextureView) !void,
) !void {
    std.debug.print("Entering main loop...\n", .{});
    std.debug.print("(Close the window to exit)\n\n", .{});

    while (c.glfwWindowShouldClose(window) == 0) {
        c.glfwPollEvents();

        const target_view = getNextSurfaceTextureView(surface) catch |err| {
            std.debug.print("Error getting surface texture view: {}\n", .{err});
            continue;
        };
        defer c.wgpuTextureViewRelease(target_view);

        try frame_callback(target_view);

        c.wgpuSurfacePresent(surface);
    }

    std.debug.print("\nWindow closed by user.\n", .{});
}

// In lesson code
try wgpu.runMainLoop(
    self.window.?,
    self.surface.?,
    self.device.?,
    self.queue.?,
    self.renderFrame,
);

// Define renderFrame method in Application struct
fn renderFrame(self: *Application, target_view: c.WGPUTextureView) !void {
    const encoder = try wgpu.createCommandEncoder(self.device.?, "Render Encoder");
    defer c.wgpuCommandEncoderRelease(encoder);

    const render_pass = try wgpu.beginRenderPass(encoder, target_view, null);
    defer c.wgpuRenderPassEncoderRelease(render_pass);

    // ... rendering code ...

    try wgpu.submitCommandBuffer(encoder, self.queue.?);
}
```

**Reduction:** 100 lines → 30 lines (with callback approach)

---

## 6. Helper Functions - Utility Library Additions

### Size/Alignment Helpers

```zig
// In webgpu_utils.zig
pub fn alignedSize(size: u64) u64 {
    return (size + 3) & ~@as(u64, 3);
}

pub fn getFormatSize(format: c.WGPUVertexFormat) u64 {
    return switch (format) {
        c.WGPUVertexFormat_Float32 => 4,
        c.WGPUVertexFormat_Float32x2 => 8,
        c.WGPUVertexFormat_Float32x3 => 12,
        c.WGPUVertexFormat_Float32x4 => 16,
        else => return error.UnsupportedFormat,
    };
}
```

### Buffer Creation Helpers

```zig
pub fn createBuffer(
    device: c.WGPUDevice,
    queue: c.WGPUQueue,
    data: []const u8,
    usage: c.WGPUBufferUsageFlags,
    label: [*c]const u8,
) !c.WGPUBuffer {
    const size = data.len;
    const aligned = alignedSize(size);

    const buffer_desc = c.WGPUBufferDescriptor{
        .nextInChain = null,
        .label = label,
        .usage = usage,
        .size = aligned,
        .mappedAtCreation = 0,
    };

    const buffer = c.wgpuDeviceCreateBuffer(device, &buffer_desc);
    if (buffer == null) {
        return error.BufferCreationFailed;
    }

    c.wgpuQueueWriteBuffer(queue, buffer.?, 0, data.ptr, size);
    return buffer.?;
}

pub fn createVertexBuffer(
    device: c.WGPUDevice,
    queue: c.WGPUQueue,
    data: []const u8,
    label: [*c]const u8,
) !c.WGPUBuffer {
    return createBuffer(
        device,
        queue,
        data,
        c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Vertex,
        label,
    );
}

pub fn createIndexBuffer(
    device: c.WGPUDevice,
    queue: c.WGPUQueue,
    indices: []const u16,
    allocator: ?std.mem.Allocator,
    label: [*c]const u8,
) !struct { buffer: c.WGPUBuffer, count: u32 } {
    const indices_bytes = std.mem.sliceAsBytes(indices);
    const buffer = try createBuffer(
        device,
        queue,
        indices_bytes,
        c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Index,
        label,
    );
    return .{ .buffer = buffer, .count = @intCast(indices.len) };
}
```

---

## Summary of Changes

| Pattern | Before | After | Reduction |
|---------|--------|-------|-----------|
| Render Pass | 20 lines | 3 lines | 85% |
| Vertex Buffer | 17 lines | 4 lines | 76% |
| Index Buffer | 24 lines | 6 lines | 75% |
| Encoder + Submit | 30 lines | 15 lines | 50% |
| Main Loop | 100 lines | 30 lines | 70% |
| **Total (5 lessons)** | **1,300+ lines** | **900+ lines** | **30% reduction** |

