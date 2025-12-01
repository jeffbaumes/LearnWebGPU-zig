// WebGPU utility functions and helpers
// This module provides common patterns used across all lessons

const std = @import("std");
const builtin = @import("builtin");

// Re-export C imports so lessons can access them via @import("common").c
pub const c = @import("c_imports.zig").c;

// =============================================================================
// ADAPTER REQUEST
// =============================================================================

pub const AdapterRequestContext = struct {
    adapter: ?c.WGPUAdapter = null,
    request_ended: bool = false,
};

const onAdapterRequestEnded = struct {
    fn callback(
        status: c.WGPURequestAdapterStatus,
        adapter: c.WGPUAdapter,
        message: [*c]const u8,
        userdata: ?*anyopaque,
    ) callconv(.c) void {
        const ctx: *AdapterRequestContext = @ptrCast(@alignCast(userdata));
        if (status == c.WGPURequestAdapterStatus_Success) {
            ctx.adapter = adapter;
        } else {
            std.debug.print("Error: Adapter request failed!\n", .{});
            if (message != null) {
                std.debug.print("  Message: {s}\n", .{message});
            }
        }
        ctx.request_ended = true;
    }
}.callback;

pub fn requestAdapter(
    instance: c.WGPUInstance,
    surface: ?c.WGPUSurface,
    power_preference: c.WGPUPowerPreference,
) !c.WGPUAdapter {
    var adapter_context = AdapterRequestContext{};

    const adapter_options = c.WGPURequestAdapterOptions{
        .nextInChain = null,
        .compatibleSurface = surface orelse null,
        .powerPreference = power_preference,
        .backendType = c.WGPUBackendType_Undefined,
        .forceFallbackAdapter = 0,
    };

    c.wgpuInstanceRequestAdapter(
        instance,
        &adapter_options,
        onAdapterRequestEnded,
        &adapter_context,
    );

    // Wait for adapter request to complete
    // Note: In a real async application, you would pump events or yield here
    // For these synchronous lessons, we just busy-wait (which is fine for learning)
    while (!adapter_context.request_ended) {
        // Busy wait - the callback will be invoked by the WebGPU implementation
    }

    if (adapter_context.adapter) |adapter| {
        return adapter;
    } else {
        return error.AdapterRequestFailed;
    }
}

// =============================================================================
// DEVICE REQUEST
// =============================================================================

pub const DeviceRequestContext = struct {
    device: ?c.WGPUDevice = null,
    request_ended: bool = false,
};

const onDeviceRequestEnded = struct {
    fn callback(
        status: c.WGPURequestDeviceStatus,
        device: c.WGPUDevice,
        message: [*c]const u8,
        userdata: ?*anyopaque,
    ) callconv(.c) void {
        const ctx: *DeviceRequestContext = @ptrCast(@alignCast(userdata));
        if (status == c.WGPURequestDeviceStatus_Success) {
            ctx.device = device;
        } else {
            std.debug.print("Error: Device request failed!\n", .{});
            if (message != null) {
                std.debug.print("  Message: {s}\n", .{message});
            }
        }
        ctx.request_ended = true;
    }
}.callback;

// Device error callback
const onDeviceError = struct {
    fn callback(
        error_type: c.WGPUErrorType,
        message: [*c]const u8,
        userdata: ?*anyopaque,
    ) callconv(.c) void {
        _ = userdata;
        std.debug.print("\n[DEVICE ERROR]\n", .{});
        std.debug.print("  Type: {}\n", .{error_type});
        if (message != null) {
            std.debug.print("  Message: {s}\n", .{message});
        }
    }
}.callback;

pub fn requestDevice(adapter: c.WGPUAdapter, label: [*c]const u8) !c.WGPUDevice {
    var device_context = DeviceRequestContext{};

    const error_callback_info = c.WGPUUncapturedErrorCallbackInfo{
        .nextInChain = null,
        .callback = onDeviceError,
        .userdata = null,
    };

    const device_desc = c.WGPUDeviceDescriptor{
        .nextInChain = null,
        .label = label,
        .requiredFeatureCount = 0,
        .requiredFeatures = null,
        .requiredLimits = null,
        .defaultQueue = .{
            .nextInChain = null,
            .label = "Default Queue",
        },
        .deviceLostCallback = null,
        .deviceLostUserdata = null,
        .uncapturedErrorCallbackInfo = error_callback_info,
    };

    c.wgpuAdapterRequestDevice(
        adapter,
        &device_desc,
        onDeviceRequestEnded,
        &device_context,
    );

    // Wait for device request to complete
    while (!device_context.request_ended) {
        // Busy wait - the callback will be invoked by the WebGPU implementation
    }

    if (device_context.device) |device| {
        return device;
    } else {
        return error.DeviceRequestFailed;
    }
}

// =============================================================================
// INSTANCE CREATION
// =============================================================================

pub fn createInstance() !c.WGPUInstance {
    const instance_desc = c.WGPUInstanceDescriptor{
        .nextInChain = null,
    };
    const instance = c.wgpuCreateInstance(&instance_desc);
    if (instance == null) {
        return error.WebGPUInstanceCreationFailed;
    }
    return instance.?;
}

// =============================================================================
// SURFACE CREATION (PLATFORM-SPECIFIC)
// =============================================================================

// macOS Metal layer helper
fn getMetalLayer(ns_window: *anyopaque) ?*anyopaque {
    if (builtin.os.tag != .macos) {
        @compileError("getMetalLayer is only for macOS");
    }

    // Get NSWindow class and contentView
    const contentView = objc_msgSend(ns_window, sel_registerName("contentView"));
    if (contentView == null) return null;

    // Check if view already has a CAMetalLayer
    const CAMetalLayer = objc_getClass("CAMetalLayer");
    const view_layer = objc_msgSend(contentView, sel_registerName("layer"));

    if (view_layer != null) {
        const is_metal = objc_msgSend_bool(
            view_layer,
            sel_registerName("isKindOfClass:"),
            CAMetalLayer,
        );
        if (is_metal) {
            return view_layer;
        }
    }

    // Create a new CAMetalLayer
    const new_layer = objc_msgSend(
        objc_msgSend(CAMetalLayer, sel_registerName("alloc")),
        sel_registerName("init"),
    );
    if (new_layer == null) return null;

    // Configure the layer
    objc_msgSend_void(contentView, sel_registerName("setWantsLayer:"), true);
    objc_msgSend_void(contentView, sel_registerName("setLayer:"), new_layer);

    // Get the window's content scale factor for Retina displays
    const scale_factor = objc_msgSend_f64(ns_window, sel_registerName("backingScaleFactor"));
    objc_msgSend_void(new_layer, sel_registerName("setContentsScale:"), scale_factor);

    return new_layer;
}

// Objective-C runtime helpers for macOS
fn objc_getClass(name: [*:0]const u8) ?*anyopaque {
    if (builtin.os.tag != .macos) {
        @compileError("objc_getClass is only for macOS");
    }
    return @as(?*anyopaque, @ptrFromInt(@intFromPtr(c.objc_getClass(name))));
}

fn sel_registerName(name: [*:0]const u8) ?*anyopaque {
    if (builtin.os.tag != .macos) {
        @compileError("sel_registerName is only for macOS");
    }
    return @as(?*anyopaque, @ptrFromInt(@intFromPtr(c.sel_registerName(name))));
}

fn objc_msgSend(target: ?*anyopaque, selector: ?*anyopaque) ?*anyopaque {
    if (builtin.os.tag != .macos) {
        @compileError("objc_msgSend is only for macOS");
    }
    const msg_send = @as(
        *const fn (?*anyopaque, ?*anyopaque) callconv(.c) ?*anyopaque,
        @ptrFromInt(@intFromPtr(&c.objc_msgSend)),
    );
    return msg_send(target, selector);
}

fn objc_msgSend_bool(target: ?*anyopaque, selector: ?*anyopaque, arg: ?*anyopaque) bool {
    if (builtin.os.tag != .macos) {
        @compileError("objc_msgSend_bool is only for macOS");
    }
    const msg_send = @as(
        *const fn (?*anyopaque, ?*anyopaque, ?*anyopaque) callconv(.c) bool,
        @ptrFromInt(@intFromPtr(&c.objc_msgSend)),
    );
    return msg_send(target, selector, arg);
}

fn objc_msgSend_void(target: ?*anyopaque, selector: ?*anyopaque, arg: anytype) void {
    if (builtin.os.tag != .macos) {
        @compileError("objc_msgSend_void is only for macOS");
    }

    const ArgType = @TypeOf(arg);
    const msg_send = @as(
        *const fn (?*anyopaque, ?*anyopaque, ArgType) callconv(.c) void,
        @ptrFromInt(@intFromPtr(&c.objc_msgSend)),
    );
    msg_send(target, selector, arg);
}

fn objc_msgSend_f64(target: ?*anyopaque, selector: ?*anyopaque) f64 {
    if (builtin.os.tag != .macos) {
        @compileError("objc_msgSend_f64 is only for macOS");
    }
    const msg_send = @as(
        *const fn (?*anyopaque, ?*anyopaque) callconv(.c) f64,
        @ptrFromInt(@intFromPtr(&c.objc_msgSend)),
    );
    return msg_send(target, selector);
}

pub fn createSurfaceForWindow(instance: c.WGPUInstance, window: ?*c.GLFWwindow) !c.WGPUSurface {
    if (window == null) {
        return error.InvalidWindow;
    }

    if (builtin.os.tag == .macos) {
        // macOS: Create Metal surface
        const ns_window = c.glfwGetCocoaWindow(window);
        if (ns_window == null) {
            std.debug.print("Error: Failed to get NSWindow from GLFW window\n", .{});
            return error.SurfaceCreationFailed;
        }

        const metal_layer = getMetalLayer(ns_window) orelse {
            std.debug.print("Error: Failed to create Metal layer\n", .{});
            return error.SurfaceCreationFailed;
        };

        const surface_desc = c.WGPUSurfaceDescriptorFromMetalLayer{
            .chain = .{
                .next = null,
                .sType = c.WGPUSType_SurfaceDescriptorFromMetalLayer,
            },
            .layer = metal_layer,
        };

        const surface_info = c.WGPUSurfaceDescriptor{
            .nextInChain = @ptrCast(&surface_desc.chain),
            .label = "GLFW Metal Surface",
        };

        const surface = c.wgpuInstanceCreateSurface(instance, &surface_info);
        if (surface == null) {
            return error.SurfaceCreationFailed;
        }

        return surface.?;
    } else if (builtin.os.tag == .linux) {
        // Linux: Try Wayland first, fall back to X11
        if (c.glfwGetPlatform() == c.GLFW_PLATFORM_WAYLAND) {
            const wl_display = c.glfwGetWaylandDisplay();
            const wl_surface = c.glfwGetWaylandWindow(window);

            if (wl_display == null or wl_surface == null) {
                std.debug.print("Error: Failed to get Wayland display/surface\n", .{});
                return error.SurfaceCreationFailed;
            }

            const surface_desc = c.WGPUSurfaceDescriptorFromWaylandSurface{
                .chain = .{
                    .next = null,
                    .sType = c.WGPUSType_SurfaceDescriptorFromWaylandSurface,
                },
                .display = wl_display,
                .surface = wl_surface,
            };

            const surface_info = c.WGPUSurfaceDescriptor{
                .nextInChain = @ptrCast(&surface_desc.chain),
                .label = "GLFW Wayland Surface",
            };

            const surface = c.wgpuInstanceCreateSurface(instance, &surface_info);
            if (surface == null) {
                return error.SurfaceCreationFailed;
            }

            return surface.?;
        } else {
            // X11
            const x11_display = c.glfwGetX11Display();
            const x11_window = c.glfwGetX11Window(window);

            if (x11_display == null) {
                std.debug.print("Error: Failed to get X11 display\n", .{});
                return error.SurfaceCreationFailed;
            }

            const surface_desc = c.WGPUSurfaceDescriptorFromXlibWindow{
                .chain = .{
                    .next = null,
                    .sType = c.WGPUSType_SurfaceDescriptorFromXlibWindow,
                },
                .display = x11_display,
                .window = x11_window,
            };

            const surface_info = c.WGPUSurfaceDescriptor{
                .nextInChain = @ptrCast(&surface_desc.chain),
                .label = "GLFW X11 Surface",
            };

            const surface = c.wgpuInstanceCreateSurface(instance, &surface_info);
            if (surface == null) {
                return error.SurfaceCreationFailed;
            }

            return surface.?;
        }
    } else if (builtin.os.tag == .windows) {
        // Windows: Create Win32 surface
        const hwnd = c.glfwGetWin32Window(window);
        const hinstance = c.GetModuleHandleW(null);

        if (hwnd == null) {
            std.debug.print("Error: Failed to get Win32 window handle\n", .{});
            return error.SurfaceCreationFailed;
        }

        const surface_desc = c.WGPUSurfaceDescriptorFromWindowsHWND{
            .chain = .{
                .next = null,
                .sType = c.WGPUSType_SurfaceDescriptorFromWindowsHWND,
            },
            .hinstance = hinstance,
            .hwnd = hwnd,
        };

        const surface_info = c.WGPUSurfaceDescriptor{
            .nextInChain = @ptrCast(&surface_desc.chain),
            .label = "GLFW Win32 Surface",
        };

        const surface = c.wgpuInstanceCreateSurface(instance, &surface_info);
        if (surface == null) {
            return error.SurfaceCreationFailed;
        }

        return surface.?;
    } else {
        @compileError("Unsupported platform");
    }
}

// =============================================================================
// SURFACE CONFIGURATION
// =============================================================================

pub const SurfaceConfig = struct {
    width: u32 = 640,
    height: u32 = 480,
    present_mode: c.WGPUPresentMode = c.WGPUPresentMode_Fifo,
};

pub fn configureSurface(
    surface: c.WGPUSurface,
    adapter: c.WGPUAdapter,
    device: c.WGPUDevice,
    config: SurfaceConfig,
) !c.WGPUTextureFormat {
    var surface_caps: c.WGPUSurfaceCapabilities = undefined;
    c.wgpuSurfaceGetCapabilities(surface, adapter, &surface_caps);
    defer c.wgpuSurfaceCapabilitiesFreeMembers(surface_caps);

    const surface_format = if (surface_caps.formatCount > 0)
        surface_caps.formats[0]
    else
        c.WGPUTextureFormat_BGRA8Unorm;

    const surface_config = c.WGPUSurfaceConfiguration{
        .nextInChain = null,
        .device = device,
        .format = surface_format,
        .usage = c.WGPUTextureUsage_RenderAttachment,
        .viewFormatCount = 0,
        .viewFormats = null,
        .alphaMode = c.WGPUCompositeAlphaMode_Auto,
        .width = config.width,
        .height = config.height,
        .presentMode = config.present_mode,
    };

    c.wgpuSurfaceConfigure(surface, &surface_config);

    return surface_format;
}

// =============================================================================
// TEXTURE VIEW HELPERS
// =============================================================================

pub fn getNextSurfaceTextureView(surface: c.WGPUSurface) !c.WGPUTextureView {
    var surface_texture: c.WGPUSurfaceTexture = undefined;
    c.wgpuSurfaceGetCurrentTexture(surface, &surface_texture);

    if (surface_texture.status != c.WGPUSurfaceGetCurrentTextureStatus_Success) {
        std.debug.print("Error: Failed to get surface texture! Status: {}\n", .{surface_texture.status});
        return error.SurfaceTextureAcquisitionFailed;
    }

    const view_desc = c.WGPUTextureViewDescriptor{
        .nextInChain = null,
        .label = "Surface Texture View",
        .format = c.wgpuTextureGetFormat(surface_texture.texture),
        .dimension = c.WGPUTextureViewDimension_2D,
        .baseMipLevel = 0,
        .mipLevelCount = 1,
        .baseArrayLayer = 0,
        .arrayLayerCount = 1,
        .aspect = c.WGPUTextureAspect_All,
    };

    const texture_view = c.wgpuTextureCreateView(surface_texture.texture, &view_desc);
    if (texture_view == null) {
        return error.TextureViewCreationFailed;
    }

    return texture_view.?;
}

// =============================================================================
// SHADER MODULE CREATION
// =============================================================================

pub fn createShaderModule(
    device: c.WGPUDevice,
    source: [*:0]const u8,
    label: [*c]const u8,
) !c.WGPUShaderModule {
    const shader_code_desc = c.WGPUShaderModuleWGSLDescriptor{
        .chain = .{
            .next = null,
            .sType = c.WGPUSType_ShaderModuleWGSLDescriptor,
        },
        .code = source,
    };

    const shader_desc = c.WGPUShaderModuleDescriptor{
        .nextInChain = @ptrCast(&shader_code_desc.chain),
        .label = label,
    };

    const shader_module = c.wgpuDeviceCreateShaderModule(device, &shader_desc);
    if (shader_module == null) {
        return error.ShaderModuleCreationFailed;
    }

    return shader_module.?;
}

// =============================================================================
// PIPELINE STATE DEFAULTS
// =============================================================================

pub const default_blend_state = c.WGPUBlendState{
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

pub const default_multisample_state = c.WGPUMultisampleState{
    .nextInChain = null,
    .count = 1,
    .mask = ~@as(u32, 0),
    .alphaToCoverageEnabled = 0,
};

pub const default_primitive_state = c.WGPUPrimitiveState{
    .nextInChain = null,
    .topology = c.WGPUPrimitiveTopology_TriangleList,
    .stripIndexFormat = c.WGPUIndexFormat_Undefined,
    .frontFace = c.WGPUFrontFace_CCW,
    .cullMode = c.WGPUCullMode_None,
};

// =============================================================================
// RENDER PASS HELPERS
// =============================================================================

pub const ClearColor = c.WGPUColor{
    .r = 0.05,
    .g = 0.05,
    .b = 0.05,
    .a = 1.0,
};

pub fn beginRenderPass(
    encoder: c.WGPUCommandEncoder,
    target_view: c.WGPUTextureView,
    clear_color: c.WGPUColor,
) c.WGPURenderPassEncoder {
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

    return c.wgpuCommandEncoderBeginRenderPass(encoder, &render_pass_desc);
}

// =============================================================================
// COMMAND BUFFER HELPERS
// =============================================================================

pub fn createCommandEncoder(device: c.WGPUDevice, label: [*c]const u8) !c.WGPUCommandEncoder {
    const encoder_desc = c.WGPUCommandEncoderDescriptor{
        .nextInChain = null,
        .label = label,
    };
    const encoder = c.wgpuDeviceCreateCommandEncoder(device, &encoder_desc);
    if (encoder == null) {
        return error.CommandEncoderCreationFailed;
    }
    return encoder.?;
}

pub fn finishCommandEncoder(encoder: c.WGPUCommandEncoder, label: [*c]const u8) !c.WGPUCommandBuffer {
    const cmd_buffer_desc = c.WGPUCommandBufferDescriptor{
        .nextInChain = null,
        .label = label,
    };
    const cmd_buffer = c.wgpuCommandEncoderFinish(encoder, &cmd_buffer_desc);
    if (cmd_buffer == null) {
        return error.CommandBufferCreationFailed;
    }
    return cmd_buffer.?;
}

// =============================================================================
// BUFFER CREATION HELPERS
// =============================================================================

/// Creates a vertex buffer and uploads data to GPU
/// Returns the created buffer. Caller is responsible for releasing it.
pub fn createVertexBuffer(
    device: c.WGPUDevice,
    queue: c.WGPUQueue,
    data: []const f32,
    label: [*c]const u8,
) !c.WGPUBuffer {
    const buffer_desc = c.WGPUBufferDescriptor{
        .nextInChain = null,
        .label = label,
        .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Vertex,
        .size = data.len * @sizeOf(f32),
        .mappedAtCreation = 0,
    };

    const buffer = c.wgpuDeviceCreateBuffer(device, &buffer_desc);
    if (buffer == null) {
        return error.BufferCreationFailed;
    }

    // Upload data to GPU
    c.wgpuQueueWriteBuffer(
        queue,
        buffer.?,
        0,
        data.ptr,
        data.len * @sizeOf(f32),
    );

    return buffer.?;
}

/// Creates an index buffer and uploads data to GPU
/// Handles 4-byte alignment requirement automatically
/// Returns the created buffer. Caller is responsible for releasing it.
pub fn createIndexBuffer(
    device: c.WGPUDevice,
    queue: c.WGPUQueue,
    indices: []const u16,
    label: [*c]const u8,
) !c.WGPUBuffer {
    // Calculate size with 4-byte alignment requirement
    var buffer_size: u64 = indices.len * @sizeOf(u16);
    // Round up to multiple of 4 bytes
    buffer_size = (buffer_size + 3) & ~@as(u64, 3);

    const buffer_desc = c.WGPUBufferDescriptor{
        .nextInChain = null,
        .label = label,
        .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Index,
        .size = buffer_size,
        .mappedAtCreation = 0,
    };

    const buffer = c.wgpuDeviceCreateBuffer(device, &buffer_desc);
    if (buffer == null) {
        return error.BufferCreationFailed;
    }

    // Upload data to GPU (actual data size, not aligned size)
    c.wgpuQueueWriteBuffer(
        queue,
        buffer.?,
        0,
        indices.ptr,
        indices.len * @sizeOf(u16),
    );

    return buffer.?;
}

// =============================================================================
// MAIN LOOP FRAMEWORK
// =============================================================================

/// Configuration for the main rendering loop
pub const MainLoopConfig = struct {
    /// GLFW window handle
    window: ?*c.GLFWwindow,
    /// WebGPU device
    device: c.WGPUDevice,
    /// WebGPU queue
    queue: c.WGPUQueue,
    /// WebGPU surface
    surface: c.WGPUSurface,
    /// Clear color for the render pass
    clear_color: c.WGPUColor = ClearColor,
    /// Optional callback for custom error handling
    on_error: ?*const fn ([]const u8) void = null,
};

/// Callback function type for the main loop
/// Returns true to continue rendering, false to exit
pub const RenderCallback = *const fn (
    render_pass: c.WGPURenderPassEncoder,
    userdata: ?*anyopaque,
) bool;

/// Runs the main rendering loop with automatic command encoder and render pass management
/// This handles all the boilerplate of:
/// - Polling events
/// - Acquiring surface textures
/// - Creating command encoders
/// - Setting up render passes
/// - Submitting commands
/// - Presenting frames
///
/// Your callback just needs to set pipeline, bind buffers, and draw!
pub fn runMainLoop(
    config: MainLoopConfig,
    render_callback: RenderCallback,
    userdata: ?*anyopaque,
) !void {
    while (c.glfwWindowShouldClose(config.window) == 0) {
        c.glfwPollEvents();

        // Get next surface texture
        const target_view = getNextSurfaceTextureView(config.surface) catch |err| {
            if (config.on_error) |on_err| {
                const err_msg = @errorName(err);
                on_err(err_msg);
            }
            continue;
        };
        defer c.wgpuTextureViewRelease(target_view);

        // Create command encoder
        const encoder = createCommandEncoder(config.device, "Frame Command Encoder") catch |err| {
            if (config.on_error) |on_err| {
                const err_msg = @errorName(err);
                on_err(err_msg);
            }
            continue;
        };
        defer c.wgpuCommandEncoderRelease(encoder);

        // Begin render pass
        const render_pass = beginRenderPass(encoder, target_view, config.clear_color);

        // Call user's render callback
        const should_continue = render_callback(render_pass, userdata);

        c.wgpuRenderPassEncoderEnd(render_pass);
        c.wgpuRenderPassEncoderRelease(render_pass);

        if (!should_continue) {
            break;
        }

        // Finish and submit commands
        const cmd_buffer = finishCommandEncoder(encoder, "Frame Command Buffer") catch |err| {
            if (config.on_error) |on_err| {
                const err_msg = @errorName(err);
                on_err(err_msg);
            }
            continue;
        };
        defer c.wgpuCommandBufferRelease(cmd_buffer);

        c.wgpuQueueSubmit(config.queue, 1, &cmd_buffer);
        c.wgpuSurfacePresent(config.surface);
    }
}
