// Lesson 070: Sampler
//
// This lesson demonstrates texture sampling with proper filtering and mip-mapping in WebGPU.
//
// Learning goals:
//   - Create and configure a texture sampler
//   - Use textureSample() instead of textureLoad()
//   - Generate and upload multiple mip levels
//   - Understand filtering modes (nearest, linear)
//   - Understand address modes (repeat, clamp to edge, mirror repeat)
//   - See how mip-mapping reduces aliasing artifacts
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/texturing/sampler.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// Import matrix utilities from common
const Mat4 = extern struct {
    data: [16]f32,

    pub fn identity() Mat4 {
        return Mat4{
            .data = [16]f32{
                1.0, 0.0, 0.0, 0.0,
                0.0, 1.0, 0.0, 0.0,
                0.0, 0.0, 1.0, 0.0,
                0.0, 0.0, 0.0, 1.0,
            },
        };
    }

    pub fn translation(tx: f32, ty: f32, tz: f32) Mat4 {
        return Mat4{
            .data = [16]f32{
                1.0, 0.0, 0.0, 0.0,
                0.0, 1.0, 0.0, 0.0,
                0.0, 0.0, 1.0, 0.0,
                tx,  ty,  tz,  1.0,
            },
        };
    }

    pub fn scaling(sx: f32, sy: f32, sz: f32) Mat4 {
        return Mat4{
            .data = [16]f32{
                sx,  0.0, 0.0, 0.0,
                0.0, sy,  0.0, 0.0,
                0.0, 0.0, sz,  0.0,
                0.0, 0.0, 0.0, 1.0,
            },
        };
    }

    pub fn rotationX(angle: f32) Mat4 {
        const c_angle = @cos(angle);
        const s = @sin(angle);
        return Mat4{
            .data = [16]f32{
                1.0, 0.0,     0.0,     0.0,
                0.0, c_angle, s,       0.0,
                0.0, -s,      c_angle, 0.0,
                0.0, 0.0,     0.0,     1.0,
            },
        };
    }

    pub fn rotationY(angle: f32) Mat4 {
        const c_angle = @cos(angle);
        const s = @sin(angle);
        return Mat4{
            .data = [16]f32{
                c_angle, 0.0, -s,      0.0,
                0.0,     1.0, 0.0,     0.0,
                s,       0.0, c_angle, 0.0,
                0.0,     0.0, 0.0,     1.0,
            },
        };
    }

    pub fn rotationZ(angle: f32) Mat4 {
        const c_angle = @cos(angle);
        const s = @sin(angle);
        return Mat4{
            .data = [16]f32{
                c_angle, s,       0.0, 0.0,
                -s,      c_angle, 0.0, 0.0,
                0.0,     0.0,     1.0, 0.0,
                0.0,     0.0,     0.0, 1.0,
            },
        };
    }

    pub fn perspective(fov_y: f32, aspect: f32, near: f32, far: f32) Mat4 {
        const focal_length = 1.0 / @tan(fov_y / 2.0);
        const a = -far / (far - near);
        const b = -(far * near) / (far - near);

        return Mat4{
            .data = [16]f32{
                focal_length / aspect, 0.0, 0.0, 0.0,
                0.0, focal_length, 0.0, 0.0,
                0.0, 0.0, a, -1.0,
                0.0, 0.0, b, 0.0,
            },
        };
    }

    pub fn ortho(left: f32, right: f32, bottom: f32, top: f32, near: f32, far: f32) Mat4 {
        return Mat4{
            .data = [16]f32{
                2.0 / (right - left), 0.0, 0.0, 0.0,
                0.0, 2.0 / (top - bottom), 0.0, 0.0,
                0.0, 0.0, -2.0 / (far - near), 0.0,
                -(right + left) / (right - left), -(top + bottom) / (top - bottom), -(far + near) / (far - near), 1.0,
            },
        };
    }

    pub fn mul(a: Mat4, b: Mat4) Mat4 {
        var result: Mat4 = undefined;
        var col: usize = 0;
        while (col < 4) : (col += 1) {
            var row: usize = 0;
            while (row < 4) : (row += 1) {
                var sum: f32 = 0.0;
                var k: usize = 0;
                while (k < 4) : (k += 1) {
                    sum += a.data[k * 4 + row] * b.data[col * 4 + k];
                }
                result.data[col * 4 + row] = sum;
            }
        }
        return result;
    }
};

// WGSL shader source code with texture sampling (using sampler)
const shader_source =
    \\struct VertexInput {
    \\    @location(0) position: vec3f,
    \\    @location(1) normal: vec3f,
    \\    @location(2) color: vec3f,
    \\    @location(3) uv: vec2f,
    \\}
    \\
    \\struct VertexOutput {
    \\    @builtin(position) position: vec4f,
    \\    @location(0) color: vec3f,
    \\    @location(1) normal: vec3f,
    \\    @location(2) uv: vec2f,
    \\}
    \\
    \\struct MyUniforms {
    \\    projectionMatrix: mat4x4f,
    \\    viewMatrix: mat4x4f,
    \\    modelMatrix: mat4x4f,
    \\    color: vec4f,
    \\    time: f32,
    \\}
    \\
    \\@group(0) @binding(0) var<uniform> uMyUniforms: MyUniforms;
    \\@group(0) @binding(1) var gradientTexture: texture_2d<f32>;
    \\@group(0) @binding(2) var textureSampler: sampler;
    \\
    \\@vertex
    \\fn vs_main(in: VertexInput) -> VertexOutput {
    \\    var out: VertexOutput;
    \\
    \\    let worldPosition = uMyUniforms.modelMatrix * vec4f(in.position, 1.0);
    \\    let viewPosition = uMyUniforms.viewMatrix * worldPosition;
    \\    out.position = uMyUniforms.projectionMatrix * viewPosition;
    \\
    \\    // Transform normal (assuming uniform scaling)
    \\    out.normal = (uMyUniforms.modelMatrix * vec4f(in.normal, 0.0)).xyz;
    \\
    \\    out.color = in.color;
    \\    out.uv = in.uv;
    \\    return out;
    \\}
    \\
    \\@fragment
    \\fn fs_main(in: VertexOutput) -> @location(0) vec4f {
    \\    // Use textureSample instead of textureLoad for proper filtering and mip-mapping
    \\    // The sampler automatically handles:
    \\    // - Interpolation between texels (magFilter, minFilter)
    \\    // - Mip level selection (mipmapFilter)
    \\    // - UV coordinate wrapping (addressMode)
    \\    let color = textureSample(gradientTexture, textureSampler, in.uv).rgb;
    \\
    \\    // Gamma correction
    \\    let corrected_color = pow(color, vec3f(2.2));
    \\    return vec4f(corrected_color, uMyUniforms.color.a);
    \\}
;

// Uniform structure with matrices
const MyUniforms = extern struct {
    projectionMatrix: Mat4,
    viewMatrix: Mat4,
    modelMatrix: Mat4,
    color: [4]f32,
    time: f32,
    _pad: [3]f32,

    comptime {
        if (@sizeOf(MyUniforms) != 224) {
            @compileError("MyUniforms size mismatch! Expected 224 bytes");
        }
    }
};

// Mesh data structure (includes UV coordinates)
const MeshData = struct {
    vertex_data: []f32, // Interleaved: x, y, z, nx, ny, nz, r, g, b, u, v
    index_data: []u16,
    vertex_count: u32,
    index_count: u32,

    pub fn deinit(self: MeshData, allocator: std.mem.Allocator) void {
        allocator.free(self.vertex_data);
        allocator.free(self.index_data);
    }
};

// OBJ Loader with UV support
const ObjLoader = struct {
    // Map unique vertex combinations (pos_idx, normal_idx, uv_idx) -> new_index
    const VertexKey = struct {
        p_idx: u32,
        n_idx: u32,
        uv_idx: u32,
    };

    // Temporary storage for raw file data
    positions: std.ArrayList([3]f32),
    normals: std.ArrayList([3]f32),
    uvs: std.ArrayList([2]f32),

    vertex_map: std.AutoHashMap(VertexKey, u16),

    // Final buffers
    final_vertices: std.ArrayList(f32),
    final_indices: std.ArrayList(u16),

    pub fn init(allocator: std.mem.Allocator) !ObjLoader {
        return ObjLoader{
            .positions = try std.ArrayList([3]f32).initCapacity(allocator, 0),
            .normals = try std.ArrayList([3]f32).initCapacity(allocator, 0),
            .uvs = try std.ArrayList([2]f32).initCapacity(allocator, 0),
            .vertex_map = std.AutoHashMap(VertexKey, u16).init(allocator),
            .final_vertices = try std.ArrayList(f32).initCapacity(allocator, 0),
            .final_indices = try std.ArrayList(u16).initCapacity(allocator, 0),
        };
    }

    pub fn deinit(self: *ObjLoader, allocator: std.mem.Allocator) void {
        self.positions.deinit(allocator);
        self.normals.deinit(allocator);
        self.uvs.deinit(allocator);
        self.vertex_map.deinit();
        self.final_vertices.deinit(allocator);
        self.final_indices.deinit(allocator);
    }

    pub fn load(allocator: std.mem.Allocator, path: []const u8) !MeshData {
        var loader = try ObjLoader.init(allocator);
        defer loader.deinit(allocator);

        std.debug.print("Loading OBJ file: {s}\n", .{path});

        const file_contents = try std.fs.cwd().readFileAlloc(allocator, path, 1024 * 1024); // Max 1MB
        defer allocator.free(file_contents);

        var lines = std.mem.splitScalar(u8, file_contents, '\n');
        var line_num: usize = 0;

        while (lines.next()) |line| {
            line_num += 1;
            const trimmed = std.mem.trim(u8, line, " \t\r");
            if (trimmed.len == 0 or trimmed[0] == '#') continue;

            var it = std.mem.tokenizeAny(u8, trimmed, " ");
            const type_token = it.next() orelse continue;

            if (std.mem.eql(u8, type_token, "v")) {
                // Vertex position
                const x = try parseFloat(it.next());
                const y = try parseFloat(it.next());
                const z = try parseFloat(it.next());
                try loader.positions.append(allocator, [_]f32{x, y, z});
            } else if (std.mem.eql(u8, type_token, "vn")) {
                // Vertex normal
                const x = try parseFloat(it.next());
                const y = try parseFloat(it.next());
                const z = try parseFloat(it.next());
                try loader.normals.append(allocator, [_]f32{x, y, z});
            } else if (std.mem.eql(u8, type_token, "vt")) {
                // Texture coordinate
                const u = try parseFloat(it.next());
                const v = try parseFloat(it.next());
                // V axis is inverted in OBJ format
                try loader.uvs.append(allocator, [_]f32{u, 1.0 - v});
            } else if (std.mem.eql(u8, type_token, "f")) {
                // Face
                var face_indices = try std.ArrayList(u16).initCapacity(allocator, 0);
                defer face_indices.deinit(allocator);

                while (it.next()) |vertex_str| {
                    const idx = try loader.processVertex(allocator, vertex_str);
                    try face_indices.append(allocator, idx);
                }

                // Triangulate (fan)
                if (face_indices.items.len >= 3) {
                    const idx0 = face_indices.items[0];
                    var i: usize = 1;
                    while (i + 1 < face_indices.items.len) : (i += 1) {
                        try loader.final_indices.append(allocator, idx0);
                        try loader.final_indices.append(allocator, face_indices.items[i]);
                        try loader.final_indices.append(allocator, face_indices.items[i+1]);
                    }
                }
            }
        }

        std.debug.print("  Loaded {} raw positions, {} raw normals, {} raw UVs\n", .{loader.positions.items.len, loader.normals.items.len, loader.uvs.items.len});
        std.debug.print("  Generated {} unique vertices, {} indices\n", .{loader.final_vertices.items.len / 11, loader.final_indices.items.len});

        return MeshData{
            .vertex_data = try allocator.dupe(f32, loader.final_vertices.items),
            .index_data = try allocator.dupe(u16, loader.final_indices.items),
            .vertex_count = @intCast(loader.final_vertices.items.len / 11),
            .index_count = @intCast(loader.final_indices.items.len),
        };
    }

    fn parseFloat(str: ?[]const u8) !f32 {
        if (str) |s| {
            return std.fmt.parseFloat(f32, s);
        }
        return error.InvalidFormat;
    }

    fn processVertex(self: *ObjLoader, allocator: std.mem.Allocator, vertex_str: []const u8) !u16 {
        var it = std.mem.splitScalar(u8, vertex_str, '/');

        // Position index (1-based)
        const p_str = it.next() orelse return error.InvalidFormat;
        const p_idx_raw = try std.fmt.parseInt(i32, p_str, 10);
        const p_idx: u32 = if (p_idx_raw > 0) @intCast(p_idx_raw - 1) else @intCast(@as(i32, @intCast(self.positions.items.len)) + p_idx_raw);

        // Texture index (optional, 1-based)
        var uv_idx: u32 = 0;
        if (it.next()) |uv_str| {
            if (uv_str.len > 0) {
                const uv_idx_raw = try std.fmt.parseInt(i32, uv_str, 10);
                uv_idx = if (uv_idx_raw > 0) @intCast(uv_idx_raw - 1) else @intCast(@as(i32, @intCast(self.uvs.items.len)) + uv_idx_raw);
            }
        }

        // Normal index (optional, 1-based)
        var n_idx: u32 = 0;
        if (it.next()) |n_str| {
            if (n_str.len > 0) {
                const n_idx_raw = try std.fmt.parseInt(i32, n_str, 10);
                n_idx = if (n_idx_raw > 0) @intCast(n_idx_raw - 1) else @intCast(@as(i32, @intCast(self.normals.items.len)) + n_idx_raw);
            }
        }

        const key = VertexKey{ .p_idx = p_idx, .n_idx = n_idx, .uv_idx = uv_idx };

        if (self.vertex_map.get(key)) |existing_idx| {
            return existing_idx;
        }

        // Create new vertex
        const new_idx = @as(u16, @intCast(self.final_vertices.items.len / 11));

        // Position
        if (p_idx < self.positions.items.len) {
            const p = self.positions.items[p_idx];
            try self.final_vertices.appendSlice(allocator, &p);
        } else {
            try self.final_vertices.appendSlice(allocator, &[_]f32{0, 0, 0});
        }

        // Normal
        if (n_idx < self.normals.items.len) {
            const n = self.normals.items[n_idx];
            try self.final_vertices.appendSlice(allocator, &n);
        } else {
            try self.final_vertices.appendSlice(allocator, &[_]f32{0, 0, 1}); // Default normal
        }

        // Color (White)
        try self.final_vertices.appendSlice(allocator, &[_]f32{1.0, 1.0, 1.0});

        // UV coordinates
        if (uv_idx < self.uvs.items.len) {
            const uv = self.uvs.items[uv_idx];
            try self.final_vertices.appendSlice(allocator, &uv);
        } else {
            try self.final_vertices.appendSlice(allocator, &[_]f32{0, 0}); // Default UV
        }

        try self.vertex_map.put(key, new_idx);
        return new_idx;
    }
};

// Device Request Context and Callback
const DeviceRequestContext = struct {
    device: ?c.WGPUDevice = null,
    request_ended: bool = false,
};

fn onDeviceRequestEnded(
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

// Application structure
const Application = struct {
    window: ?*c.GLFWwindow = null,
    instance: ?c.WGPUInstance = null,
    surface: ?c.WGPUSurface = null,
    adapter: ?c.WGPUAdapter = null,
    device: ?c.WGPUDevice = null,
    queue: ?c.WGPUQueue = null,
    surface_format: c.WGPUTextureFormat = c.WGPUTextureFormat_Undefined,
    pipeline: ?c.WGPURenderPipeline = null,
    vertex_buffer: ?c.WGPUBuffer = null,
    index_buffer: ?c.WGPUBuffer = null,
    index_count: u32 = 0,
    uniform_buffer: ?c.WGPUBuffer = null,
    bind_group: ?c.WGPUBindGroup = null,
    depth_texture: ?c.WGPUTexture = null,
    depth_texture_view: ?c.WGPUTextureView = null,
    gradient_texture: ?c.WGPUTexture = null,
    gradient_texture_view: ?c.WGPUTextureView = null,
    texture_sampler: ?c.WGPUSampler = null,
    mesh_data: ?MeshData = null,
    allocator: std.mem.Allocator,

    fn init(self: *Application, allocator: std.mem.Allocator) !void {
        self.allocator = allocator;
        std.debug.print("Initializing application...\n\n", .{});

        // GLFW & Window
        if (c.glfwInit() == 0) return error.GLFWInitFailed;

        c.glfwWindowHint(c.GLFW_CLIENT_API, c.GLFW_NO_API);
        c.glfwWindowHint(c.GLFW_RESIZABLE, c.GLFW_FALSE);

        const window = c.glfwCreateWindow(640, 480, "Lesson 070: Sampler", null, null);
        if (window == null) return error.WindowCreationFailed;
        self.window = window;

        // WebGPU initialization
        const instance = try wgpu.createInstance();
        self.instance = instance;

        const surface = try wgpu.createSurfaceForWindow(instance, window);
        self.surface = surface;

        const adapter = try wgpu.requestAdapter(instance, surface, c.WGPUPowerPreference_HighPerformance);
        self.adapter = adapter;

        // Request device with limits for texture sampling and samplers
        const limits = c.WGPULimits{
            .maxTextureDimension1D = 0,
            .maxTextureDimension2D = 2048,
            .maxTextureDimension3D = 0,
            .maxTextureArrayLayers = 1,
            .maxBindGroups = 1,
            .maxBindingsPerBindGroup = 3, // Uniforms + Texture + Sampler
            .maxDynamicUniformBuffersPerPipelineLayout = 0,
            .maxUniformBuffersPerShaderStage = 1,
            .maxSampledTexturesPerShaderStage = 1,
            .maxSamplersPerShaderStage = 1, // Allow 1 sampler
            .maxStorageBuffersPerShaderStage = 0,
            .maxStorageTexturesPerShaderStage = 0,
            .maxUniformBufferBindingSize = 65536,
            .maxStorageBufferBindingSize = 0,
            .minUniformBufferOffsetAlignment = 256,
            .minStorageBufferOffsetAlignment = 256,
            .maxVertexBuffers = 1,
            .maxBufferSize = 1024 * 1024 * 10, // 10MB
            .maxVertexAttributes = 4,
            .maxVertexBufferArrayStride = 2048,
            .maxInterStageShaderComponents = 8,
            .maxInterStageShaderVariables = 8,
            .maxColorAttachments = 1,
            .maxColorAttachmentBytesPerSample = 32,
            .maxComputeWorkgroupStorageSize = 0,
            .maxComputeInvocationsPerWorkgroup = 0,
            .maxComputeWorkgroupSizeX = 0,
            .maxComputeWorkgroupSizeY = 0,
            .maxComputeWorkgroupSizeZ = 0,
            .maxComputeWorkgroupsPerDimension = 0,
        };

        const required_limits = c.WGPURequiredLimits{
            .nextInChain = null,
            .limits = limits,
        };

        const device_desc = c.WGPUDeviceDescriptor{
            .nextInChain = null,
            .label = "My Device",
            .requiredFeatureCount = 0,
            .requiredFeatures = null,
            .requiredLimits = &required_limits,
            .defaultQueue = .{ .nextInChain = null, .label = "Default Queue" },
        };

        var device_context = DeviceRequestContext{};

        c.wgpuAdapterRequestDevice(
            adapter,
            &device_desc,
            onDeviceRequestEnded,
            &device_context,
        );

        // Wait for device request to complete
        while (!device_context.request_ended) {
            // Busy wait
        }

        if (device_context.device == null) return error.DeviceCreationFailed;
        const device = device_context.device.?;
        self.device = device;

        const queue = c.wgpuDeviceGetQueue(device);
        if (queue == null) return error.QueueCreationFailed;
        self.queue = queue;

        const surface_format = try wgpu.configureSurface(surface, adapter, device, .{ .width = 640, .height = 480 });
        self.surface_format = surface_format;

        // ===================================================================
        // CREATE DEPTH TEXTURE
        // ===================================================================
        const depth_format: c.WGPUTextureFormat = c.WGPUTextureFormat_Depth24Plus;
        const depth_texture_desc = c.WGPUTextureDescriptor{
            .nextInChain = null,
            .label = "Depth Texture",
            .usage = c.WGPUTextureUsage_RenderAttachment,
            .dimension = c.WGPUTextureDimension_2D,
            .size = .{ .width = 640, .height = 480, .depthOrArrayLayers = 1 },
            .format = depth_format,
            .mipLevelCount = 1,
            .sampleCount = 1,
            .viewFormatCount = 0,
            .viewFormats = null,
        };
        const depth_texture = c.wgpuDeviceCreateTexture(device, &depth_texture_desc);
        self.depth_texture = depth_texture;

        const depth_texture_view_desc = c.WGPUTextureViewDescriptor{
            .nextInChain = null,
            .label = "Depth Texture View",
            .format = depth_format,
            .dimension = c.WGPUTextureViewDimension_2D,
            .baseMipLevel = 0,
            .mipLevelCount = 1,
            .baseArrayLayer = 0,
            .arrayLayerCount = 1,
            .aspect = c.WGPUTextureAspect_DepthOnly,
        };
        const depth_texture_view = c.wgpuTextureCreateView(depth_texture.?, &depth_texture_view_desc);
        self.depth_texture_view = depth_texture_view;

        // ===================================================================
        // CREATE TEXTURE WITH MIP LEVELS
        // ===================================================================
        const texture_width = 256;
        const texture_height = 256;
        const mip_level_count = 8; // 256 -> 128 -> 64 -> 32 -> 16 -> 8 -> 4 -> 2 -> 1

        const texture_desc = c.WGPUTextureDescriptor{
            .nextInChain = null,
            .label = "Gradient Texture",
            .usage = c.WGPUTextureUsage_TextureBinding | c.WGPUTextureUsage_CopyDst,
            .dimension = c.WGPUTextureDimension_2D,
            .size = .{ .width = texture_width, .height = texture_height, .depthOrArrayLayers = 1 },
            .format = c.WGPUTextureFormat_RGBA8Unorm,
            .mipLevelCount = mip_level_count,
            .sampleCount = 1,
            .viewFormatCount = 0,
            .viewFormats = null,
        };
        const gradient_texture = c.wgpuDeviceCreateTexture(device, &texture_desc);
        self.gradient_texture = gradient_texture;

        // Create texture view
        const texture_view_desc = c.WGPUTextureViewDescriptor{
            .nextInChain = null,
            .label = "Gradient Texture View",
            .format = c.WGPUTextureFormat_RGBA8Unorm,
            .dimension = c.WGPUTextureViewDimension_2D,
            .baseMipLevel = 0,
            .mipLevelCount = mip_level_count,
            .baseArrayLayer = 0,
            .arrayLayerCount = 1,
            .aspect = c.WGPUTextureAspect_All,
        };
        const gradient_texture_view = c.wgpuTextureCreateView(gradient_texture.?, &texture_view_desc);
        self.gradient_texture_view = gradient_texture_view;

        // Upload texture data for each mip level
        var mip_level: u32 = 0;
        while (mip_level < mip_level_count) : (mip_level += 1) {
            const shift: u5 = @intCast(mip_level);
            const mip_width: u32 = @as(u32, texture_width) >> shift;
            const mip_height: u32 = @as(u32, texture_height) >> shift;

            if (mip_width == 0 or mip_height == 0) break;

            var pixels = try allocator.alloc(u8, 4 * mip_width * mip_height);
            defer allocator.free(pixels);

            // Generate gradient pattern (with each mip level slightly different for visualization)
            var i: u32 = 0;
            while (i < mip_width) : (i += 1) {
                var j: u32 = 0;
                while (j < mip_height) : (j += 1) {
                    const idx = 4 * (j * mip_width + i);
                    // Scale color based on original texture size to maintain gradient
                    const scale_x = @as(f32, @floatFromInt(i * texture_width)) / @as(f32, @floatFromInt(mip_width));
                    const scale_y = @as(f32, @floatFromInt(j * texture_height)) / @as(f32, @floatFromInt(mip_height));
                    pixels[idx] = @intFromFloat(scale_x);     // r
                    pixels[idx+1] = @intFromFloat(scale_y);   // g
                    pixels[idx+2] = 128;                      // b
                    pixels[idx+3] = 255;                      // a
                }
            }

            const destination = c.WGPUImageCopyTexture{
                .nextInChain = null,
                .texture = gradient_texture,
                .mipLevel = mip_level,
                .origin = .{ .x = 0, .y = 0, .z = 0 },
                .aspect = c.WGPUTextureAspect_All,
            };

            const source = c.WGPUTextureDataLayout{
                .nextInChain = null,
                .offset = 0,
                .bytesPerRow = 4 * mip_width,
                .rowsPerImage = mip_height,
            };

            const write_size = c.WGPUExtent3D{
                .width = mip_width,
                .height = mip_height,
                .depthOrArrayLayers = 1,
            };

            c.wgpuQueueWriteTexture(queue, &destination, pixels.ptr, pixels.len, &source, &write_size);
        }

        std.debug.print("Generated {} mip levels for {}x{} texture\n", .{mip_level_count, texture_width, texture_height});

        // ===================================================================
        // CREATE SAMPLER
        // ===================================================================
        const sampler_desc = c.WGPUSamplerDescriptor{
            .nextInChain = null,
            .label = "Texture Sampler",
            .addressModeU = c.WGPUAddressMode_Repeat,      // Repeat the texture in U direction
            .addressModeV = c.WGPUAddressMode_Repeat,      // Repeat the texture in V direction
            .addressModeW = c.WGPUAddressMode_Repeat,
            .magFilter = c.WGPUFilterMode_Linear,          // Linear interpolation when magnifying
            .minFilter = c.WGPUFilterMode_Linear,          // Linear interpolation when minifying
            .mipmapFilter = c.WGPUMipmapFilterMode_Linear, // Linear interpolation between mip levels
            .lodMinClamp = 0.0,
            .lodMaxClamp = @as(f32, @floatFromInt(mip_level_count)),
            .compare = c.WGPUCompareFunction_Undefined,
            .maxAnisotropy = 1,
        };
        const sampler = c.wgpuDeviceCreateSampler(device, &sampler_desc);
        self.texture_sampler = sampler;

        // ===================================================================
        // LOAD 3D MESH DATA
        // ===================================================================
        const mesh_data = try ObjLoader.load(allocator, "resources/cube.obj");
        self.mesh_data = mesh_data;

        const vertex_buffer = try wgpu.createVertexBuffer(device, queue, mesh_data.vertex_data, "Mesh Vertex Buffer");
        self.vertex_buffer = vertex_buffer;

        const index_buffer = try wgpu.createIndexBuffer(device, queue, mesh_data.index_data, "Mesh Index Buffer");
        self.index_buffer = index_buffer;
        self.index_count = mesh_data.index_count;

        // ===================================================================
        // UNIFORM BUFFER
        // ===================================================================
        const uniform_buffer_desc = c.WGPUBufferDescriptor{
            .nextInChain = null,
            .label = "Uniform Buffer",
            .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Uniform,
            .size = @sizeOf(MyUniforms),
            .mappedAtCreation = 0,
        };
        const uniform_buffer = c.wgpuDeviceCreateBuffer(device, &uniform_buffer_desc);
        self.uniform_buffer = uniform_buffer;

        const initial_uniforms = MyUniforms{
            .projectionMatrix = Mat4.identity(),
            .viewMatrix = Mat4.identity(),
            .modelMatrix = Mat4.identity(),
            .color = [4]f32{ 1.0, 1.0, 1.0, 1.0 },
            .time = 0.0,
            ._pad = [3]f32{ 0.0, 0.0, 0.0 },
        };
        c.wgpuQueueWriteBuffer(queue, uniform_buffer, 0, &initial_uniforms, @sizeOf(MyUniforms));

        // ===================================================================
        // BIND GROUP
        // ===================================================================
        const bind_group_layout = try self.createBindGroupLayout(device);
        defer c.wgpuBindGroupLayoutRelease(bind_group_layout);

        const bind_group = try self.createBindGroup(device, bind_group_layout);
        self.bind_group = bind_group;

        // ===================================================================
        // PIPELINE
        // ===================================================================
        const shader_module = try self.createShaderModule(device);
        defer c.wgpuShaderModuleRelease(shader_module);

        const pipeline = try self.createRenderPipeline(device, shader_module, bind_group_layout);
        self.pipeline = pipeline;
    }

    fn createBindGroupLayout(self: *Application, device: c.WGPUDevice) !c.WGPUBindGroupLayout {
        _ = self;
        var entries = [_]c.WGPUBindGroupLayoutEntry{
            // Binding 0: Uniforms
            .{
                .nextInChain = null,
                .binding = 0,
                .visibility = c.WGPUShaderStage_Vertex | c.WGPUShaderStage_Fragment,
                .buffer = .{
                    .nextInChain = null,
                    .type = c.WGPUBufferBindingType_Uniform,
                    .hasDynamicOffset = 0,
                    .minBindingSize = @sizeOf(MyUniforms),
                },
                .sampler = .{ .nextInChain = null, .type = c.WGPUSamplerBindingType_Undefined },
                .texture = .{ .nextInChain = null, .sampleType = c.WGPUTextureSampleType_Undefined, .viewDimension = c.WGPUTextureViewDimension_Undefined, .multisampled = 0 },
                .storageTexture = .{ .nextInChain = null, .access = c.WGPUStorageTextureAccess_Undefined, .format = c.WGPUTextureFormat_Undefined, .viewDimension = c.WGPUTextureViewDimension_Undefined },
            },
            // Binding 1: Texture
            .{
                .nextInChain = null,
                .binding = 1,
                .visibility = c.WGPUShaderStage_Fragment,
                .buffer = .{ .nextInChain = null, .type = c.WGPUBufferBindingType_Undefined, .hasDynamicOffset = 0, .minBindingSize = 0 },
                .sampler = .{ .nextInChain = null, .type = c.WGPUSamplerBindingType_Undefined },
                .texture = .{
                    .nextInChain = null,
                    .sampleType = c.WGPUTextureSampleType_Float,
                    .viewDimension = c.WGPUTextureViewDimension_2D,
                    .multisampled = 0,
                },
                .storageTexture = .{ .nextInChain = null, .access = c.WGPUStorageTextureAccess_Undefined, .format = c.WGPUTextureFormat_Undefined, .viewDimension = c.WGPUTextureViewDimension_Undefined },
            },
            // Binding 2: Sampler
            .{
                .nextInChain = null,
                .binding = 2,
                .visibility = c.WGPUShaderStage_Fragment,
                .buffer = .{ .nextInChain = null, .type = c.WGPUBufferBindingType_Undefined, .hasDynamicOffset = 0, .minBindingSize = 0 },
                .sampler = .{
                    .nextInChain = null,
                    .type = c.WGPUSamplerBindingType_Filtering, // Filtering sampler
                },
                .texture = .{ .nextInChain = null, .sampleType = c.WGPUTextureSampleType_Undefined, .viewDimension = c.WGPUTextureViewDimension_Undefined, .multisampled = 0 },
                .storageTexture = .{ .nextInChain = null, .access = c.WGPUStorageTextureAccess_Undefined, .format = c.WGPUTextureFormat_Undefined, .viewDimension = c.WGPUTextureViewDimension_Undefined },
            }
        };

        const layout_desc = c.WGPUBindGroupLayoutDescriptor{
            .nextInChain = null,
            .label = "Bind Group Layout",
            .entryCount = entries.len,
            .entries = &entries,
        };
        const layout = c.wgpuDeviceCreateBindGroupLayout(device, &layout_desc);
        if (layout == null) return error.BindGroupLayoutCreationFailed;
        return layout.?;
    }

    fn createBindGroup(self: *Application, device: c.WGPUDevice, layout: c.WGPUBindGroupLayout) !c.WGPUBindGroup {
        var entries = [_]c.WGPUBindGroupEntry{
            .{
                .nextInChain = null,
                .binding = 0,
                .buffer = self.uniform_buffer.?,
                .offset = 0,
                .size = @sizeOf(MyUniforms),
                .sampler = null,
                .textureView = null,
            },
            .{
                .nextInChain = null,
                .binding = 1,
                .buffer = null,
                .offset = 0,
                .size = 0,
                .sampler = null,
                .textureView = self.gradient_texture_view.?,
            },
            .{
                .nextInChain = null,
                .binding = 2,
                .buffer = null,
                .offset = 0,
                .size = 0,
                .sampler = self.texture_sampler.?,
                .textureView = null,
            }
        };

        const bind_group_desc = c.WGPUBindGroupDescriptor{
            .nextInChain = null,
            .label = "Bind Group",
            .layout = layout,
            .entryCount = entries.len,
            .entries = &entries,
        };
        const bind_group = c.wgpuDeviceCreateBindGroup(device, &bind_group_desc);
        if (bind_group == null) return error.BindGroupCreationFailed;
        return bind_group.?;
    }

    fn createShaderModule(self: *Application, device: c.WGPUDevice) !c.WGPUShaderModule {
        _ = self;
        return wgpu.createShaderModule(device, shader_source, "Sampler Shader");
    }

    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule, bind_group_layout: c.WGPUBindGroupLayout) !c.WGPURenderPipeline {
        // Vertex attributes: position (Float32x3) + normal (Float32x3) + color (Float32x3) + UV (Float32x2)
        const position_attrib = c.WGPUVertexAttribute{ .shaderLocation = 0, .format = c.WGPUVertexFormat_Float32x3, .offset = 0 };
        const normal_attrib = c.WGPUVertexAttribute{ .shaderLocation = 1, .format = c.WGPUVertexFormat_Float32x3, .offset = 3 * @sizeOf(f32) };
        const color_attrib = c.WGPUVertexAttribute{ .shaderLocation = 2, .format = c.WGPUVertexFormat_Float32x3, .offset = 6 * @sizeOf(f32) };
        const uv_attrib = c.WGPUVertexAttribute{ .shaderLocation = 3, .format = c.WGPUVertexFormat_Float32x2, .offset = 9 * @sizeOf(f32) };

        const vertex_attributes = [_]c.WGPUVertexAttribute{ position_attrib, normal_attrib, color_attrib, uv_attrib };

        const vertex_buffer_layout = c.WGPUVertexBufferLayout{
            .arrayStride = 11 * @sizeOf(f32), // x, y, z, nx, ny, nz, r, g, b, u, v
            .stepMode = c.WGPUVertexStepMode_Vertex,
            .attributeCount = 4,
            .attributes = &vertex_attributes,
        };

        const vertex_state = c.WGPUVertexState{
            .nextInChain = null,
            .module = shader_module,
            .entryPoint = "vs_main",
            .constantCount = 0,
            .constants = null,
            .bufferCount = 1,
            .buffers = &vertex_buffer_layout,
        };

        const primitive_state = c.WGPUPrimitiveState{
            .nextInChain = null,
            .topology = c.WGPUPrimitiveTopology_TriangleList,
            .stripIndexFormat = c.WGPUIndexFormat_Undefined,
            .frontFace = c.WGPUFrontFace_CCW,
            .cullMode = c.WGPUCullMode_None,
        };

        const blend_state = c.WGPUBlendState{
            .color = .{ .srcFactor = c.WGPUBlendFactor_SrcAlpha, .dstFactor = c.WGPUBlendFactor_OneMinusSrcAlpha, .operation = c.WGPUBlendOperation_Add },
            .alpha = .{ .srcFactor = c.WGPUBlendFactor_Zero, .dstFactor = c.WGPUBlendFactor_One, .operation = c.WGPUBlendOperation_Add },
        };

        const color_target = c.WGPUColorTargetState{
            .nextInChain = null,
            .format = self.surface_format,
            .blend = &blend_state,
            .writeMask = c.WGPUColorWriteMask_All,
        };

        const fragment_state = c.WGPUFragmentState{
            .nextInChain = null,
            .module = shader_module,
            .entryPoint = "fs_main",
            .constantCount = 0,
            .constants = null,
            .targetCount = 1,
            .targets = &color_target,
        };

        const depth_stencil_state = c.WGPUDepthStencilState{
            .nextInChain = null,
            .format = c.WGPUTextureFormat_Depth24Plus,
            .depthWriteEnabled = 1,
            .depthCompare = c.WGPUCompareFunction_Less,
            .stencilFront = .{ .compare = c.WGPUCompareFunction_Always, .failOp = c.WGPUStencilOperation_Keep, .depthFailOp = c.WGPUStencilOperation_Keep, .passOp = c.WGPUStencilOperation_Keep },
            .stencilBack = .{ .compare = c.WGPUCompareFunction_Always, .failOp = c.WGPUStencilOperation_Keep, .depthFailOp = c.WGPUStencilOperation_Keep, .passOp = c.WGPUStencilOperation_Keep },
            .stencilReadMask = 0,
            .stencilWriteMask = 0,
            .depthBias = 0,
            .depthBiasSlopeScale = 0.0,
            .depthBiasClamp = 0.0,
        };

        const pipeline_layout_desc = c.WGPUPipelineLayoutDescriptor{
            .nextInChain = null,
            .label = "Pipeline Layout",
            .bindGroupLayoutCount = 1,
            .bindGroupLayouts = &bind_group_layout,
        };
        const pipeline_layout = c.wgpuDeviceCreatePipelineLayout(device, &pipeline_layout_desc);
        defer c.wgpuPipelineLayoutRelease(pipeline_layout);

        const pipeline_desc = c.WGPURenderPipelineDescriptor{
            .nextInChain = null,
            .label = "Render Pipeline",
            .layout = pipeline_layout,
            .vertex = vertex_state,
            .primitive = primitive_state,
            .depthStencil = &depth_stencil_state,
            .multisample = .{ .nextInChain = null, .count = 1, .mask = ~@as(u32, 0), .alphaToCoverageEnabled = 0 },
            .fragment = &fragment_state,
        };
        const pipeline = c.wgpuDeviceCreateRenderPipeline(device, &pipeline_desc);
        if (pipeline == null) return error.RenderPipelineCreationFailed;
        return pipeline.?;
    }

    fn getNextSurfaceTextureView(self: *Application) !c.WGPUTextureView {
        return wgpu.getNextSurfaceTextureView(self.surface.?);
    }

    fn mainLoop(self: *Application) !void {
        std.debug.print("Entering main loop...\n", .{});

        while (c.glfwWindowShouldClose(self.window.?) == 0) {
            c.glfwPollEvents();

            const t: f32 = @floatCast(c.glfwGetTime());

            // Model matrix: rotating cube
            const angle = t * 0.5;
            const S = Mat4.scaling(0.6, 0.6, 0.6);
            const R1 = Mat4.rotationY(angle);
            const R2 = Mat4.rotationX(angle * 0.7);
            const modelMatrix = Mat4.mul(Mat4.mul(S, R1), R2);

            // View matrix: looking at origin from slightly above
            const viewMatrix = Mat4.translation(0.0, -0.3, -2.0);

            // Projection matrix: perspective
            const fov_y = 45.0 * std.math.pi / 180.0;
            const aspect = 640.0 / 480.0;
            const projectionMatrix = Mat4.perspective(fov_y, aspect, 0.1, 100.0);

            // Update uniforms
            c.wgpuQueueWriteBuffer(self.queue.?, self.uniform_buffer.?, @offsetOf(MyUniforms, "projectionMatrix"), &projectionMatrix, @sizeOf(Mat4));
            c.wgpuQueueWriteBuffer(self.queue.?, self.uniform_buffer.?, @offsetOf(MyUniforms, "viewMatrix"), &viewMatrix, @sizeOf(Mat4));
            c.wgpuQueueWriteBuffer(self.queue.?, self.uniform_buffer.?, @offsetOf(MyUniforms, "modelMatrix"), &modelMatrix, @sizeOf(Mat4));
            c.wgpuQueueWriteBuffer(self.queue.?, self.uniform_buffer.?, @offsetOf(MyUniforms, "time"), &t, @sizeOf(f32));

            const target_view = self.getNextSurfaceTextureView() catch |err| {
                std.debug.print("Error getting surface texture view: {}\n", .{err});
                continue;
            };
            defer c.wgpuTextureViewRelease(target_view);

            const encoder = c.wgpuDeviceCreateCommandEncoder(self.device.?, &.{ .nextInChain = null, .label = "Command Encoder" });
            defer c.wgpuCommandEncoderRelease(encoder);

            const color_attachment = c.WGPURenderPassColorAttachment{
                .nextInChain = null,
                .view = target_view,
                .depthSlice = c.WGPU_DEPTH_SLICE_UNDEFINED,
                .resolveTarget = null,
                .loadOp = c.WGPULoadOp_Clear,
                .storeOp = c.WGPUStoreOp_Store,
                .clearValue = .{ .r = 0.05, .g = 0.05, .b = 0.05, .a = 1.0 },
            };

            const depth_attachment = c.WGPURenderPassDepthStencilAttachment{
                .view = self.depth_texture_view.?,
                .depthLoadOp = c.WGPULoadOp_Clear,
                .depthStoreOp = c.WGPUStoreOp_Store,
                .depthClearValue = 1.0,
                .depthReadOnly = 0,
                .stencilLoadOp = c.WGPULoadOp_Undefined,
                .stencilStoreOp = c.WGPUStoreOp_Undefined,
                .stencilClearValue = 0,
                .stencilReadOnly = 0,
            };

            const render_pass_desc = c.WGPURenderPassDescriptor{
                .nextInChain = null,
                .label = "Render Pass",
                .colorAttachmentCount = 1,
                .colorAttachments = &color_attachment,
                .depthStencilAttachment = &depth_attachment,
                .occlusionQuerySet = null,
                .timestampWrites = null,
            };

            const render_pass = c.wgpuCommandEncoderBeginRenderPass(encoder, &render_pass_desc);
            c.wgpuRenderPassEncoderSetPipeline(render_pass, self.pipeline.?);
            c.wgpuRenderPassEncoderSetVertexBuffer(render_pass, 0, self.vertex_buffer.?, 0, self.mesh_data.?.vertex_data.len * @sizeOf(f32));
            c.wgpuRenderPassEncoderSetIndexBuffer(render_pass, self.index_buffer.?, c.WGPUIndexFormat_Uint16, 0, self.mesh_data.?.index_data.len * @sizeOf(u16));
            c.wgpuRenderPassEncoderSetBindGroup(render_pass, 0, self.bind_group.?, 0, null);
            c.wgpuRenderPassEncoderDrawIndexed(render_pass, self.index_count, 1, 0, 0, 0);
            c.wgpuRenderPassEncoderEnd(render_pass);
            c.wgpuRenderPassEncoderRelease(render_pass);

            const cmd_buffer = c.wgpuCommandEncoderFinish(encoder, &.{ .nextInChain = null, .label = "Command Buffer" });
            defer c.wgpuCommandBufferRelease(cmd_buffer);
            c.wgpuQueueSubmit(self.queue.?, 1, &cmd_buffer);
            c.wgpuSurfacePresent(self.surface.?);
        }
    }

    fn terminate(self: *Application) void {
        if (self.mesh_data) |m| m.deinit(self.allocator);
        if (self.texture_sampler) |s| c.wgpuSamplerRelease(s);
        if (self.index_buffer) |b| c.wgpuBufferRelease(b);
        if (self.vertex_buffer) |b| c.wgpuBufferRelease(b);
        if (self.uniform_buffer) |b| c.wgpuBufferRelease(b);
        if (self.depth_texture_view) |v| c.wgpuTextureViewRelease(v);
        if (self.depth_texture) |t| c.wgpuTextureRelease(t);
        if (self.gradient_texture_view) |v| c.wgpuTextureViewRelease(v);
        if (self.gradient_texture) |t| c.wgpuTextureRelease(t);
        if (self.pipeline) |p| c.wgpuRenderPipelineRelease(p);
        if (self.queue) |q| c.wgpuQueueRelease(q);
        if (self.device) |d| c.wgpuDeviceRelease(d);
        if (self.adapter) |a| c.wgpuAdapterRelease(a);
        if (self.surface) |s| c.wgpuSurfaceRelease(s);
        if (self.instance) |i| c.wgpuInstanceRelease(i);
        if (self.window) |w| c.glfwDestroyWindow(w);
        c.glfwTerminate();
    }
};

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var app = Application{ .allocator = allocator };
    try app.init(allocator);
    try app.mainLoop();
    app.terminate();
}
