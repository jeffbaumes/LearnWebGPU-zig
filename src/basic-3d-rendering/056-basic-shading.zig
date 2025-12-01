// Lesson 055: Projection Matrices
//
// This lesson introduces perspective projection matrices for realistic 3D rendering.
// Projection matrices convert 3D coordinates to 2D screen space with proper depth.
//
// Learning goals:
//   - Understand perspective vs orthographic projection
//   - Implement perspective projection matrix
//   - Use field of view (FOV), near/far planes, and aspect ratio
//   - Apply complete transformation pipeline: Projection × View × Model
//   - Observe realistic 3D perspective with depth scaling
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/3d-meshes/projection-matrices.html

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

    /// Create a perspective projection matrix (NEW!)
    /// fov_y: Field of view in radians (vertical)
    /// aspect: Aspect ratio (width / height)
    /// near: Near clipping plane distance
    /// far: Far clipping plane distance
    pub fn perspective(fov_y: f32, aspect: f32, near: f32, far: f32) Mat4 {
        const focal_length = 1.0 / @tan(fov_y / 2.0);

        // WebGPU perspective matrix (column-major, Z range [0,1])
        // Standard formula: z_clip / w = far / (far - near) - (far * near) / ((far - near) * z_view)
        const a = far / (far - near);
        const b = -(far * near) / (far - near);

        return Mat4{
            .data = [16]f32{
                focal_length / aspect, 0.0, 0.0, 0.0, // column 0 (X scaling)
                0.0, focal_length, 0.0, 0.0, // column 1 (Y scaling)
                0.0, 0.0, a, 1.0, // column 2
                0.0, 0.0, b, 0.0, // column 3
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

    // Matrix-vector multiplication
    pub fn mulVec4(m: Mat4, v: [4]f32) [4]f32 {
        var result: [4]f32 = undefined;
        var row: usize = 0;
        while (row < 4) : (row += 1) {
            result[row] = m.data[0 * 4 + row] * v[0] +
                m.data[1 * 4 + row] * v[1] +
                m.data[2 * 4 + row] * v[2] +
                m.data[3 * 4 + row] * v[3];
        }
        return result;
    }
};

// WGSL shader source code with basic shading
const shader_source =
    \\struct VertexInput {
    \\    @location(0) position: vec3f,
    \\    @location(1) normal: vec3f, // NEW: Normal attribute
    \\    @location(2) color: vec3f,
    \\}
    \\
    \\struct VertexOutput {
    \\    @builtin(position) position: vec4f,
    \\    @location(0) color: vec3f,
    \\    @location(1) normal: vec3f, // NEW: Pass normal to fragment shader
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
    \\
    \\@vertex
    \\fn vs_main(in: VertexInput) -> VertexOutput {
    \\    var out: VertexOutput;
    \\
    \\    // Apply complete transformation pipeline
    \\    let worldPosition = uMyUniforms.modelMatrix * vec4f(in.position, 1.0);
    \\    let viewPosition = uMyUniforms.viewMatrix * worldPosition;
    \\    out.position = uMyUniforms.projectionMatrix * viewPosition;
    \\
    \\    // Transform normal (assuming uniform scaling, we can use model matrix)
    \\    // For non-uniform scaling, we would need the inverse transpose of the model matrix
    \\    out.normal = (uMyUniforms.modelMatrix * vec4f(in.normal, 0.0)).xyz;
    \\
    \\    out.color = in.color;
    \\    return out;
    \\}
    \\
    \\@fragment
    \\fn fs_main(in: VertexOutput) -> @location(0) vec4f {
    \\    let normal = normalize(in.normal);
    \\
    \\    // Hardcoded lighting setup
    \\    let lightColor1 = vec3f(1.0, 0.9, 0.6);
    \\    let lightColor2 = vec3f(0.6, 0.9, 1.0);
    \\    let lightDirection1 = vec3f(0.5, -0.9, 0.1);
    \\    let lightDirection2 = vec3f(0.2, 0.4, 0.3);
    \\
    \\    // Calculate diffuse shading (Lambertian)
    \\    let shading1 = max(0.0, dot(lightDirection1, normal));
    \\    let shading2 = max(0.0, dot(lightDirection2, normal));
    \\    
    \\    let shading = shading1 * lightColor1 + shading2 * lightColor2;
    \\    
    \\    // Combine with object color
    \\    let color = in.color * shading;
    \\
    \\    // Gamma correction
    \\    let corrected_color = pow(color, vec3f(2.2));
    \\    return vec4f(corrected_color, uMyUniforms.color.a);
    \\}
;

// Uniform structure with matrices
// Note: Matrices must be 16-byte aligned and are stored column-major
const MyUniforms = extern struct {
    projectionMatrix: Mat4, // 64 bytes
    viewMatrix: Mat4, // 64 bytes
    modelMatrix: Mat4, // 64 bytes
    color: [4]f32, // 16 bytes
    time: f32, // 4 bytes
    _pad: [3]f32, // 12 bytes padding

    comptime {
        if (@sizeOf(MyUniforms) != 224) {
            @compileError("MyUniforms size mismatch! Expected 224 bytes");
        }
    }
};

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
    // index_buffer: ?c.WGPUBuffer = null, // Not used for flat shading with duplicated vertices
    vertex_count: u32 = 0,
    uniform_buffer: ?c.WGPUBuffer = null,
    bind_group: ?c.WGPUBindGroup = null,
    depth_texture: ?c.WGPUTexture = null,
    depth_texture_view: ?c.WGPUTextureView = null,

    fn init(self: *Application, allocator: std.mem.Allocator) !void {
        std.debug.print("Initializing application...\n\n", .{});

        // GLFW & Window
        if (c.glfwInit() == 0) return error.GLFWInitFailed;
        std.debug.print("✓ GLFW initialized!\n\n", .{});

        c.glfwWindowHint(c.GLFW_CLIENT_API, c.GLFW_NO_API);
        c.glfwWindowHint(c.GLFW_RESIZABLE, c.GLFW_FALSE);

        const window = c.glfwCreateWindow(640, 480, "Lesson 056: Basic Shading", null, null);
        if (window == null) return error.WindowCreationFailed;
        self.window = window;
        std.debug.print("✓ Window created!\n\n", .{});

        // WebGPU initialization
        const instance = try wgpu.createInstance();
        self.instance = instance;

        const surface = try wgpu.createSurfaceForWindow(instance, window);
        self.surface = surface;

        const adapter = try wgpu.requestAdapter(instance, surface, c.WGPUPowerPreference_HighPerformance);
        self.adapter = adapter;

        const device = try wgpu.requestDevice(adapter, "My Device");
        self.device = device;

        const queue = c.wgpuDeviceGetQueue(device);
        if (queue == null) return error.QueueCreationFailed;
        self.queue = queue;

        // Surface configuration
        const surface_format = try wgpu.configureSurface(surface, adapter, device, .{ .width = 640, .height = 480 });
        self.surface_format = surface_format;

        std.debug.print("✓ WebGPU initialized!\n\n", .{});

        // ===================================================================
        // CREATE DEPTH TEXTURE
        // ===================================================================

        std.debug.print("Creating depth texture...\n", .{});

        const depth_format: c.WGPUTextureFormat = c.WGPUTextureFormat_Depth24Plus;

        const depth_texture_desc = c.WGPUTextureDescriptor{
            .nextInChain = null,
            .label = "Depth Texture",
            .usage = c.WGPUTextureUsage_RenderAttachment,
            .dimension = c.WGPUTextureDimension_2D,
            .size = .{
                .width = 640,
                .height = 480,
                .depthOrArrayLayers = 1,
            },
            .format = depth_format,
            .mipLevelCount = 1,
            .sampleCount = 1,
            .viewFormatCount = 0,
            .viewFormats = null,
        };

        const depth_texture = c.wgpuDeviceCreateTexture(device, &depth_texture_desc);
        if (depth_texture == null) return error.DepthTextureCreationFailed;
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
        if (depth_texture_view == null) return error.DepthTextureViewCreationFailed;
        self.depth_texture_view = depth_texture_view;

        std.debug.print("✓ Depth texture created!\n\n", .{});

        // ===================================================================
        // LOAD 3D MESH DATA
        // ===================================================================

        std.debug.print("Loading pyramid mesh with normals...\n", .{});

        const mesh_data = try self.loadPyramidMesh(allocator);
        defer allocator.free(mesh_data);

        std.debug.print("  Vertices: {}\n", .{mesh_data.len / 9}); // 9 floats per vertex
        std.debug.print("✓ Mesh loaded!\n\n", .{});

        // Create buffers
        const vertex_buffer = try wgpu.createVertexBuffer(device, queue, mesh_data, "Pyramid Vertex Buffer");
        self.vertex_buffer = vertex_buffer;
        self.vertex_count = @intCast(mesh_data.len / 9);

        std.debug.print("✓ Buffers created!\n\n", .{});

        // ===================================================================
        // UNIFORM BUFFER (with matrix!)
        // ===================================================================

        const uniform_buffer_desc = c.WGPUBufferDescriptor{
            .nextInChain = null,
            .label = "Uniform Buffer",
            .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_Uniform,
            .size = @sizeOf(MyUniforms),
            .mappedAtCreation = 0,
        };

        const uniform_buffer = c.wgpuDeviceCreateBuffer(device, &uniform_buffer_desc);
        if (uniform_buffer == null) return error.UniformBufferCreationFailed;
        self.uniform_buffer = uniform_buffer;

        // Initialize uniforms with identity matrix
        const initial_uniforms = MyUniforms{
            .projectionMatrix = Mat4.identity(),
            .viewMatrix = Mat4.identity(),
            .modelMatrix = Mat4.identity(),
            .color = [4]f32{ 1.0, 1.0, 1.0, 1.0 },
            .time = 0.0,
            ._pad = [3]f32{ 0.0, 0.0, 0.0 },
        };

        c.wgpuQueueWriteBuffer(queue, uniform_buffer, 0, &initial_uniforms, @sizeOf(MyUniforms));

        std.debug.print("✓ Uniform buffer created (size: {} bytes)\n\n", .{@sizeOf(MyUniforms)});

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

        std.debug.print("✓ Pipeline created with matrix transformations!\n\n", .{});
    }

    // Load pyramid mesh from embedded data (with normals)
    // Returns a flat array of floats: [x, y, z, nx, ny, nz, r, g, b] per vertex
    fn loadPyramidMesh(self: *Application, allocator: std.mem.Allocator) ![]f32 {
        _ = self;

        // Pyramid vertices: position (x, y, z) + normal (nx, ny, nz) + color (r, g, b)
        // We need to duplicate vertices for each face to have flat shading (unique normals)
        
        // Common colors
        const white = [_]f32{1.0, 1.0, 1.0};
        const gray = [_]f32{0.5, 0.5, 0.5};
        
        // Positions
        const p0 = [_]f32{-0.5, -0.5, -0.3};
        const p1 = [_]f32{0.5, -0.5, -0.3};
        const p2 = [_]f32{0.5, 0.5, -0.3};
        const p3 = [_]f32{-0.5, 0.5, -0.3};
        const apex = [_]f32{0.0, 0.0, 0.5};

        // Normals will be calculated per face
        // Base normal: (0, 0, -1)
        const n_base = [_]f32{0.0, 0.0, -1.0};
        
        // Side normals (approximate for visual effect)
        // Side 0 (p0, p1, apex): Normal points roughly towards -Y
        const n_side0 = [_]f32{0.0, -0.8, 0.6};
        // Side 1 (p1, p2, apex): Normal points roughly towards +X
        const n_side1 = [_]f32{0.8, 0.0, 0.6};
        // Side 2 (p2, p3, apex): Normal points roughly towards +Y
        const n_side2 = [_]f32{0.0, 0.8, 0.6};
        // Side 3 (p3, p0, apex): Normal points roughly towards -X
        const n_side3 = [_]f32{-0.8, 0.0, 0.6};

        const vertices = try allocator.dupe(f32, &[_]f32{
            // Base (2 triangles)
            // Triangle 1: p0, p1, p2
            p0[0], p0[1], p0[2], n_base[0], n_base[1], n_base[2], white[0], white[1], white[2],
            p1[0], p1[1], p1[2], n_base[0], n_base[1], n_base[2], white[0], white[1], white[2],
            p2[0], p2[1], p2[2], n_base[0], n_base[1], n_base[2], white[0], white[1], white[2],
            
            // Triangle 2: p0, p2, p3
            p0[0], p0[1], p0[2], n_base[0], n_base[1], n_base[2], white[0], white[1], white[2],
            p2[0], p2[1], p2[2], n_base[0], n_base[1], n_base[2], white[0], white[1], white[2],
            p3[0], p3[1], p3[2], n_base[0], n_base[1], n_base[2], white[0], white[1], white[2],

            // Side 0: p0, p1, apex
            p0[0], p0[1], p0[2], n_side0[0], n_side0[1], n_side0[2], white[0], white[1], white[2],
            p1[0], p1[1], p1[2], n_side0[0], n_side0[1], n_side0[2], white[0], white[1], white[2],
            apex[0], apex[1], apex[2], n_side0[0], n_side0[1], n_side0[2], gray[0], gray[1], gray[2],

            // Side 1: p1, p2, apex
            p1[0], p1[1], p1[2], n_side1[0], n_side1[1], n_side1[2], white[0], white[1], white[2],
            p2[0], p2[1], p2[2], n_side1[0], n_side1[1], n_side1[2], white[0], white[1], white[2],
            apex[0], apex[1], apex[2], n_side1[0], n_side1[1], n_side1[2], gray[0], gray[1], gray[2],

            // Side 2: p2, p3, apex
            p2[0], p2[1], p2[2], n_side2[0], n_side2[1], n_side2[2], white[0], white[1], white[2],
            p3[0], p3[1], p3[2], n_side2[0], n_side2[1], n_side2[2], white[0], white[1], white[2],
            apex[0], apex[1], apex[2], n_side2[0], n_side2[1], n_side2[2], gray[0], gray[1], gray[2],

            // Side 3: p3, p0, apex
            p3[0], p3[1], p3[2], n_side3[0], n_side3[1], n_side3[2], white[0], white[1], white[2],
            p0[0], p0[1], p0[2], n_side3[0], n_side3[1], n_side3[2], white[0], white[1], white[2],
            apex[0], apex[1], apex[2], n_side3[0], n_side3[1], n_side3[2], gray[0], gray[1], gray[2],
        });

        return vertices;
    }

    fn createBindGroupLayout(self: *Application, device: c.WGPUDevice) !c.WGPUBindGroupLayout {
        _ = self;

        const binding_layout = c.WGPUBindGroupLayoutEntry{
            .nextInChain = null,
            .binding = 0,
            .visibility = c.WGPUShaderStage_Vertex | c.WGPUShaderStage_Fragment,
            .buffer = .{
                .nextInChain = null,
                .type = c.WGPUBufferBindingType_Uniform,
                .hasDynamicOffset = 0,
                .minBindingSize = @sizeOf(MyUniforms),
            },
            .sampler = .{
                .nextInChain = null,
                .type = c.WGPUSamplerBindingType_Undefined,
            },
            .texture = .{
                .nextInChain = null,
                .sampleType = c.WGPUTextureSampleType_Undefined,
                .viewDimension = c.WGPUTextureViewDimension_Undefined,
                .multisampled = 0,
            },
            .storageTexture = .{
                .nextInChain = null,
                .access = c.WGPUStorageTextureAccess_Undefined,
                .format = c.WGPUTextureFormat_Undefined,
                .viewDimension = c.WGPUTextureViewDimension_Undefined,
            },
        };

        const layout_desc = c.WGPUBindGroupLayoutDescriptor{
            .nextInChain = null,
            .label = "Bind Group Layout",
            .entryCount = 1,
            .entries = &binding_layout,
        };

        const layout = c.wgpuDeviceCreateBindGroupLayout(device, &layout_desc);
        if (layout == null) return error.BindGroupLayoutCreationFailed;
        return layout.?;
    }

    fn createBindGroup(self: *Application, device: c.WGPUDevice, layout: c.WGPUBindGroupLayout) !c.WGPUBindGroup {
        const binding = c.WGPUBindGroupEntry{
            .nextInChain = null,
            .binding = 0,
            .buffer = self.uniform_buffer.?,
            .offset = 0,
            .size = @sizeOf(MyUniforms),
            .sampler = null,
            .textureView = null,
        };

        const bind_group_desc = c.WGPUBindGroupDescriptor{
            .nextInChain = null,
            .label = "Bind Group",
            .layout = layout,
            .entryCount = 1,
            .entries = &binding,
        };

        const bind_group = c.wgpuDeviceCreateBindGroup(device, &bind_group_desc);
        if (bind_group == null) return error.BindGroupCreationFailed;
        return bind_group.?;
    }

    fn createShaderModule(self: *Application, device: c.WGPUDevice) !c.WGPUShaderModule {
        _ = self;
        return wgpu.createShaderModule(device, shader_source, "Matrix Transform Shader");
    }

    fn createRenderPipeline(self: *Application, device: c.WGPUDevice, shader_module: c.WGPUShaderModule, bind_group_layout: c.WGPUBindGroupLayout) !c.WGPURenderPipeline {
        // Vertex attributes: position (Float32x3) + normal (Float32x3) + color (Float32x3)
        const position_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 0,
            .format = c.WGPUVertexFormat_Float32x3,
            .offset = 0,
        };

        const normal_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 1,
            .format = c.WGPUVertexFormat_Float32x3,
            .offset = 3 * @sizeOf(f32),
        };

        const color_attrib = c.WGPUVertexAttribute{
            .shaderLocation = 2,
            .format = c.WGPUVertexFormat_Float32x3,
            .offset = 6 * @sizeOf(f32),
        };

        const vertex_attributes = [_]c.WGPUVertexAttribute{ position_attrib, normal_attrib, color_attrib };

        const vertex_buffer_layout = c.WGPUVertexBufferLayout{
            .arrayStride = 9 * @sizeOf(f32), // x, y, z, nx, ny, nz, r, g, b
            .stepMode = c.WGPUVertexStepMode_Vertex,
            .attributeCount = 3,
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

        const multisample_state = c.WGPUMultisampleState{
            .nextInChain = null,
            .count = 1,
            .mask = ~@as(u32, 0),
            .alphaToCoverageEnabled = 0,
        };

        const depth_stencil_state = c.WGPUDepthStencilState{
            .nextInChain = null,
            .format = c.WGPUTextureFormat_Depth24Plus,
            .depthWriteEnabled = 1,
            .depthCompare = c.WGPUCompareFunction_Less,
            .stencilFront = .{
                .compare = c.WGPUCompareFunction_Always,
                .failOp = c.WGPUStencilOperation_Keep,
                .depthFailOp = c.WGPUStencilOperation_Keep,
                .passOp = c.WGPUStencilOperation_Keep,
            },
            .stencilBack = .{
                .compare = c.WGPUCompareFunction_Always,
                .failOp = c.WGPUStencilOperation_Keep,
                .depthFailOp = c.WGPUStencilOperation_Keep,
                .passOp = c.WGPUStencilOperation_Keep,
            },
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
        if (pipeline_layout == null) return error.PipelineLayoutCreationFailed;
        defer c.wgpuPipelineLayoutRelease(pipeline_layout);

        const pipeline_desc = c.WGPURenderPipelineDescriptor{
            .nextInChain = null,
            .label = "Render Pipeline",
            .layout = pipeline_layout,
            .vertex = vertex_state,
            .primitive = primitive_state,
            .depthStencil = &depth_stencil_state,
            .multisample = multisample_state,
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
        std.debug.print("Animating model/view (R1*T1*S, T2*R2) with perspective matrix.\n\n", .{});

        var frame_count: u32 = 0;
        while (c.glfwWindowShouldClose(self.window.?) == 0) {
            c.glfwPollEvents();

            // Time-based animation (angle1 varies)
            const t: f32 = @floatCast(c.glfwGetTime());

            // Model matrix per tutorial: R1 * T1 * S (apply S, then T1, then R1)
            const S = Mat4.scaling(0.3, 0.3, 0.3);
            const T1 = Mat4.translation(0.5, 0.0, 0.0);
            const R1 = Mat4.rotationZ(t);
            const modelMatrix = Mat4.mul(R1, Mat4.mul(T1, S));

            // View matrix: T2 * R2 where T2 translates by +2 along Z (focal point at -2)
            const angle2: f32 = 3.0 * @as(f32, std.math.pi) / 4.0;
            const T2 = Mat4.translation(0.0, 0.0, 2.0);
            const R2 = Mat4.rotationX(angle2);
            const viewMatrix = Mat4.mul(T2, R2);

            // Projection matrix using focal length form (focalLength = 2.0)
            const ratio = 640.0 / 480.0;
            const focalLength: f32 = 2.0;
            const near = 0.01;
            const far = 100.0;
            const divider = 1.0 / (focalLength * (far - near));
            const projectionMatrix = Mat4{ .data = [16]f32{
                focalLength / ratio, 0.0,         0.0,                   0.0,
                0.0,                 focalLength, 0.0,                   0.0,
                0.0,                 0.0,         far * divider,         1.0 / focalLength,
                0.0,                 0.0,         -far * near * divider, 0.0,
            } };

            // Debug (first frame only): Manual vertex transformation
            if (frame_count == 0) {
                std.debug.print("\n=== Manual Vertex Transformation Test ===\n", .{});

                // Test with a base vertex (after translation its Z becomes positive)
                const test_vertex = [4]f32{ 0.5, 0.5, -0.3, 1.0 }; // base corner local coords
                std.debug.print("Original vertex: ({d:.2}, {d:.2}, {d:.2}, {d:.2})\n", .{ test_vertex[0], test_vertex[1], test_vertex[2], test_vertex[3] });

                // Apply model matrix
                const world_pos = Mat4.mulVec4(modelMatrix, test_vertex);
                std.debug.print("After model:     ({d:.2}, {d:.2}, {d:.2}, {d:.2})\n", .{ world_pos[0], world_pos[1], world_pos[2], world_pos[3] });

                // Apply view matrix
                const view_pos = Mat4.mulVec4(viewMatrix, world_pos);
                std.debug.print("After view:      ({d:.2}, {d:.2}, {d:.2}, {d:.2})\n", .{ view_pos[0], view_pos[1], view_pos[2], view_pos[3] });

                // Apply projection matrix
                const clip_pos = Mat4.mulVec4(projectionMatrix, view_pos);
                std.debug.print("After proj:      ({d:.2}, {d:.2}, {d:.2}, {d:.2})\n", .{ clip_pos[0], clip_pos[1], clip_pos[2], clip_pos[3] });

                // Perspective divide to get NDC
                const ndc_x = clip_pos[0] / clip_pos[3];
                const ndc_y = clip_pos[1] / clip_pos[3];
                const ndc_z = clip_pos[2] / clip_pos[3];
                std.debug.print("NDC (divided):   ({d:.2}, {d:.2}, {d:.2})\n", .{ ndc_x, ndc_y, ndc_z });

                const visible = (ndc_x >= -1.0 and ndc_x <= 1.0) and
                    (ndc_y >= -1.0 and ndc_y <= 1.0) and
                    (ndc_z >= 0.0 and ndc_z <= 1.0);
                std.debug.print("Visible on screen: {}\n\n", .{visible});
            }

            frame_count += 1;

            // Update all matrices
            const projection_offset = @offsetOf(MyUniforms, "projectionMatrix");
            c.wgpuQueueWriteBuffer(
                self.queue.?,
                self.uniform_buffer.?,
                projection_offset,
                &projectionMatrix,
                @sizeOf(Mat4),
            );

            const view_offset = @offsetOf(MyUniforms, "viewMatrix");
            c.wgpuQueueWriteBuffer(
                self.queue.?,
                self.uniform_buffer.?,
                view_offset,
                &viewMatrix,
                @sizeOf(Mat4),
            );

            const model_offset = @offsetOf(MyUniforms, "modelMatrix");
            c.wgpuQueueWriteBuffer(
                self.queue.?,
                self.uniform_buffer.?,
                model_offset,
                &modelMatrix,
                @sizeOf(Mat4),
            );

            // Update time uniform
            const time_offset = @offsetOf(MyUniforms, "time");
            c.wgpuQueueWriteBuffer(
                self.queue.?,
                self.uniform_buffer.?,
                time_offset,
                &t,
                @sizeOf(f32),
            );

            const target_view = self.getNextSurfaceTextureView() catch |err| {
                std.debug.print("Error getting surface texture view: {}\n", .{err});
                continue;
            };
            defer c.wgpuTextureViewRelease(target_view);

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

            const clear_color = c.WGPUColor{ .r = 0.05, .g = 0.05, .b = 0.05, .a = 1.0 };

            const color_attachment = c.WGPURenderPassColorAttachment{
                .nextInChain = null,
                .view = target_view,
                .depthSlice = c.WGPU_DEPTH_SLICE_UNDEFINED,
                .resolveTarget = null,
                .loadOp = c.WGPULoadOp_Clear,
                .storeOp = c.WGPUStoreOp_Store,
                .clearValue = clear_color,
            };

            const depth_stencil_attachment = c.WGPURenderPassDepthStencilAttachment{
                .view = self.depth_texture_view.?,
                .depthLoadOp = c.WGPULoadOp_Clear,
                .depthStoreOp = c.WGPUStoreOp_Store,
                .depthClearValue = 1.0,
                .depthReadOnly = 0,
                .stencilLoadOp = c.WGPULoadOp_Undefined,
                .stencilStoreOp = c.WGPUStoreOp_Undefined,
                .stencilClearValue = 0,
                .stencilReadOnly = 1,
            };

            const render_pass_desc = c.WGPURenderPassDescriptor{
                .nextInChain = null,
                .label = "Render Pass",
                .colorAttachmentCount = 1,
                .colorAttachments = &color_attachment,
                .depthStencilAttachment = &depth_stencil_attachment,
                .occlusionQuerySet = null,
                .timestampWrites = null,
            };

            const render_pass = c.wgpuCommandEncoderBeginRenderPass(encoder, &render_pass_desc);
            if (render_pass == null) {
                std.debug.print("Error: Failed to begin render pass!\n", .{});
                continue;
            }

            c.wgpuRenderPassEncoderSetPipeline(render_pass, self.pipeline.?);
            c.wgpuRenderPassEncoderSetBindGroup(render_pass, 0, self.bind_group.?, 0, null);

            c.wgpuRenderPassEncoderSetVertexBuffer(
                render_pass,
                0,
                self.vertex_buffer.?,
                0,
                self.vertex_count * @sizeOf(f32) * 9, // 9 floats per vertex
            );

            // Draw non-indexed
            c.wgpuRenderPassEncoderDraw(render_pass, self.vertex_count, 1, 0, 0);

            c.wgpuRenderPassEncoderEnd(render_pass);
            c.wgpuRenderPassEncoderRelease(render_pass);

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
            c.wgpuSurfacePresent(self.surface.?);
        }

        std.debug.print("\nWindow closed by user.\n", .{});
    }

    fn terminate(self: *Application) void {
        std.debug.print("Cleaning up...\n", .{});

        if (self.depth_texture_view) |v| c.wgpuTextureViewRelease(v);
        if (self.depth_texture) |t| c.wgpuTextureRelease(t);
        if (self.bind_group) |bg| c.wgpuBindGroupRelease(bg);
        if (self.uniform_buffer) |buf| c.wgpuBufferRelease(buf);
        // if (self.index_buffer) |buf| c.wgpuBufferRelease(buf); // Removed for flat shading
        if (self.vertex_buffer) |buf| c.wgpuBufferRelease(buf);
        if (self.pipeline) |p| c.wgpuRenderPipelineRelease(p);
        if (self.queue) |q| c.wgpuQueueRelease(q);
        if (self.device) |d| c.wgpuDeviceRelease(d);
        if (self.adapter) |a| c.wgpuAdapterRelease(a);
        if (self.surface) |s| c.wgpuSurfaceRelease(s);
        if (self.instance) |i| c.wgpuInstanceRelease(i);
        if (self.window) |w| c.glfwDestroyWindow(w);

        c.glfwTerminate();
        std.debug.print("✓ Cleanup complete!\n", .{});
    }
};

pub fn main() !void {
    std.debug.print("Lesson 056: Basic Shading\n", .{});
    std.debug.print("====================================\n\n", .{});

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var app = Application{};

    app.init(allocator) catch |err| {
        std.debug.print("Error during initialization: {}\n", .{err});
        app.terminate();
        return err;
    };

    app.mainLoop() catch |err| {
        std.debug.print("Error in main loop: {}\n", .{err});
        app.terminate();
        return err;
    };

    app.terminate();

    std.debug.print("\n====================================\n", .{});
    std.debug.print("Summary: What We Learned\n", .{});
    std.debug.print("====================================\n\n", .{});

    std.debug.print("Basic Shading:\n", .{});
    std.debug.print("  - Added normals to vertex attributes\n", .{});
    std.debug.print("  - Implemented diffuse lighting (Lambertian)\n", .{});
    std.debug.print("  - Used flat shading by duplicating vertices\n\n", .{});

    std.debug.print("Lighting Calculation:\n", .{});
    std.debug.print("  - Dot product of normal and light direction\n", .{});
    std.debug.print("  - max(0, dot) to prevent negative light\n", .{});
    std.debug.print("  - Combined multiple light sources\n\n", .{});

    std.debug.print("Result:\n", .{});
    std.debug.print("  - ✓ 3D object looks solid and realistic\n", .{});
    std.debug.print("  - ✓ Lighting reveals surface orientation\n", .{});
    std.debug.print("  - ✓ Gamma correction ensures correct colors\n\n", .{});

    std.debug.print("Next: Loading 3D meshes from files!\n", .{});
}
