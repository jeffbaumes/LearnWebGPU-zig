// Lesson 02: Playing with Buffers
//
// Learn how to allocate GPU memory, transfer data between CPU and GPU,
// and perform buffer operations. This lesson focuses on buffer fundamentals
// before we use them for vertex data.
//
// Learning goals:
//   - Understand GPU memory allocation (buffers)
//   - Write data from CPU to GPU using queue.writeBuffer()
//   - Copy data between buffers on the GPU
//   - Read data back from GPU to CPU using async buffer mapping
//   - Understand buffer usage flags and their importance
//
// Based on: https://eliemichel.github.io/LearnWebGPU/basic-3d-rendering/input-geometry/playing-with-buffers.html

const std = @import("std");

// Import WebGPU utilities and C bindings from the common module
const common = @import("common");
const wgpu = common;
const c = common.c;

// wgpu-native extension: declare wgpuDevicePoll manually
// This is from wgpu/wgpu.h but we declare it directly to avoid include issues
extern "c" fn wgpuDevicePoll(device: c.WGPUDevice, wait: c.WGPUBool, wrappedSubmissionIndex: ?*const anyopaque) c.WGPUBool;

// Application structure
const Application = struct {
    window: ?*c.GLFWwindow = null,
    instance: ?c.WGPUInstance = null,
    surface: ?c.WGPUSurface = null,
    adapter: ?c.WGPUAdapter = null,
    device: ?c.WGPUDevice = null,
    queue: ?c.WGPUQueue = null,
    surface_format: c.WGPUTextureFormat = c.WGPUTextureFormat_Undefined,

    // Initialize the application (minimal setup - no window needed!)
    fn init(self: *Application) !void {
        std.debug.print("Initializing application...\n\n", .{});

        // ===================================================================
        // WEBGPU INITIALIZATION (minimal - no window/surface needed)
        // ===================================================================

        std.debug.print("Initializing WebGPU...\n", .{});

        // Create instance
        const instance = try wgpu.createInstance();
        self.instance = instance;

        // Request adapter (no surface needed for compute-only operations)
        std.debug.print("Requesting adapter...\n", .{});
        const adapter = try wgpu.requestAdapter(instance, null, c.WGPUPowerPreference_HighPerformance);
        self.adapter = adapter;
        std.debug.print("✓ Adapter acquired!\n\n", .{});

        // Request device
        std.debug.print("Requesting device...\n", .{});
        const device = try wgpu.requestDevice(adapter, "My Device");
        self.device = device;
        std.debug.print("✓ Device acquired!\n\n", .{});

        // Get the queue
        const queue = c.wgpuDeviceGetQueue(device);
        if (queue == null) {
            return error.QueueCreationFailed;
        }
        self.queue = queue;
    }

    // Cleanup resources
    fn terminate(self: *Application) void {
        std.debug.print("Cleaning up...\n", .{});

        // Release WebGPU resources
        if (self.queue) |queue| {
            c.wgpuQueueRelease(queue);
        }
        if (self.device) |device| {
            c.wgpuDeviceRelease(device);
        }
        if (self.adapter) |adapter| {
            c.wgpuAdapterRelease(adapter);
        }
        if (self.instance) |instance| {
            c.wgpuInstanceRelease(instance);
        }

        std.debug.print("✓ Cleanup complete!\n", .{});
    }
};

pub fn main() !void {
    std.debug.print("Lesson 02: Playing with Buffers\n", .{});
    std.debug.print("================================\n\n", .{});

    // ===================================================================
    // WHAT'S NEW IN THIS LESSON
    // ===================================================================

    // This lesson teaches buffer fundamentals - how to allocate GPU memory
    // and transfer data between CPU and GPU.
    //
    // Key concepts:
    //
    // 1. BUFFERS
    //    - A buffer is a chunk of memory allocated in VRAM (GPU memory)
    //    - Similar to malloc() on CPU, but for GPU
    //    - Must specify size and usage flags at creation
    //
    // 2. BUFFER USAGE FLAGS
    //    - CopyDst: Buffer can be written to
    //    - CopySrc: Buffer can be read from
    //    - MapRead: Buffer can be mapped for CPU reading
    //    - MapWrite: Buffer can be mapped for CPU writing
    //    - Flags help GPU optimize memory layout
    //
    // 3. DATA TRANSFER
    //    - CPU -> GPU: queue.writeBuffer()
    //    - GPU -> GPU: encoder.copyBufferToBuffer()
    //    - GPU -> CPU: staging buffer + mapAsync()

    var app = Application{};

    // Initialize WebGPU (minimal setup)
    app.init() catch |err| {
        std.debug.print("Error during initialization: {}\n", .{err});
        app.terminate();
        return err;
    };
    defer app.terminate();

    std.debug.print("====================================\n", .{});
    std.debug.print("EXPERIMENT 1: Creating Buffers\n", .{});
    std.debug.print("====================================\n\n", .{});

    // ===================================================================
    // CREATING BUFFERS
    // ===================================================================

    // Buffers are created with descriptors specifying size and usage
    std.debug.print("Creating a 16-byte buffer...\n", .{});

    const buffer_desc = c.WGPUBufferDescriptor{
        .nextInChain = null,
        .label = "My Buffer",
        .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_CopySrc,
        .size = 16, // 16 bytes
        .mappedAtCreation = 0, // false - we'll write data later
    };

    const buffer1 = c.wgpuDeviceCreateBuffer(app.device.?, &buffer_desc);
    if (buffer1 == null) {
        return error.BufferCreationFailed;
    }
    defer c.wgpuBufferRelease(buffer1);

    std.debug.print("✓ Buffer created! (size: 16 bytes)\n", .{});
    std.debug.print("  Usage: CopyDst | CopySrc\n\n", .{});

    std.debug.print("====================================\n", .{});
    std.debug.print("EXPERIMENT 2: Writing Data to GPU\n", .{});
    std.debug.print("====================================\n\n", .{});

    // ===================================================================
    // WRITING DATA FROM CPU TO GPU
    // ===================================================================

    // Prepare some data on the CPU
    const numbers = [_]f32{ 1.0, 2.0, 3.0, 4.0 }; // 16 bytes total (4 floats)

    std.debug.print("CPU data: [{d}, {d}, {d}, {d}]\n", .{
        numbers[0],
        numbers[1],
        numbers[2],
        numbers[3],
    });

    // Upload to GPU using queue.writeBuffer()
    // This is the easiest way to transfer data from CPU to GPU
    std.debug.print("Uploading to GPU using queue.writeBuffer()...\n", .{});

    c.wgpuQueueWriteBuffer(
        app.queue.?,
        buffer1.?,
        0, // destination offset in buffer
        &numbers, // source data pointer
        @sizeOf(@TypeOf(numbers)), // size in bytes
    );

    std.debug.print("✓ Data uploaded to GPU!\n\n", .{});

    std.debug.print("====================================\n", .{});
    std.debug.print("EXPERIMENT 3: GPU-Side Buffer Copy\n", .{});
    std.debug.print("====================================\n\n", .{});

    // ===================================================================
    // COPYING BUFFERS ON THE GPU
    // ===================================================================

    // Create a second buffer to copy data into
    std.debug.print("Creating second buffer for GPU-side copy...\n", .{});

    const buffer2_desc = c.WGPUBufferDescriptor{
        .nextInChain = null,
        .label = "Copy Destination Buffer",
        .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_CopySrc,
        .size = 16,
        .mappedAtCreation = 0,
    };

    const buffer2 = c.wgpuDeviceCreateBuffer(app.device.?, &buffer2_desc);
    if (buffer2 == null) {
        return error.BufferCreationFailed;
    }
    defer c.wgpuBufferRelease(buffer2);

    std.debug.print("✓ Second buffer created!\n", .{});
    std.debug.print("  Usage: CopyDst | CopySrc\n\n", .{});

    // Copy from buffer1 to buffer2 using GPU commands
    std.debug.print("Copying buffer1 -> buffer2 on GPU...\n", .{});

    const encoder_desc = c.WGPUCommandEncoderDescriptor{
        .nextInChain = null,
        .label = "Copy Encoder",
    };
    const encoder = c.wgpuDeviceCreateCommandEncoder(app.device.?, &encoder_desc);
    if (encoder == null) {
        return error.CommandEncoderCreationFailed;
    }
    defer c.wgpuCommandEncoderRelease(encoder);

    // Record the copy command
    c.wgpuCommandEncoderCopyBufferToBuffer(
        encoder.?,
        buffer1.?, // source
        0, // source offset
        buffer2.?, // destination
        0, // destination offset
        16, // size
    );

    // Finish encoding and submit to GPU
    const cmd_buffer_desc = c.WGPUCommandBufferDescriptor{
        .nextInChain = null,
        .label = "Copy Commands",
    };
    const cmd_buffer = c.wgpuCommandEncoderFinish(encoder.?, &cmd_buffer_desc);
    if (cmd_buffer == null) {
        return error.CommandBufferCreationFailed;
    }
    defer c.wgpuCommandBufferRelease(cmd_buffer);

    c.wgpuQueueSubmit(app.queue.?, 1, &cmd_buffer);

    std.debug.print("✓ Copy command submitted to GPU!\n", .{});

    // Wait for GPU work to complete before reading back
    std.debug.print("Waiting for GPU work to complete...\n", .{});

    const WorkDoneContext = struct {
        work_done: bool = false,
    };

    var work_done_context = WorkDoneContext{};

    const onWorkDone = struct {
        fn callback(
            status: c.WGPUQueueWorkDoneStatus,
            userdata: ?*anyopaque,
        ) callconv(.c) void {
            const ctx: *WorkDoneContext = @ptrCast(@alignCast(userdata));
            if (status == c.WGPUQueueWorkDoneStatus_Success) {
                ctx.work_done = true;
            }
        }
    }.callback;

    c.wgpuQueueOnSubmittedWorkDone(app.queue.?, onWorkDone, &work_done_context);

    if (!work_done_context.work_done) {
        std.debug.print("Warning: Work done callback not called synchronously\n", .{});
    }

    std.debug.print("✓ GPU work completed!\n\n", .{});

    std.debug.print("====================================\n", .{});
    std.debug.print("EXPERIMENT 4: Reading Data Back\n", .{});
    std.debug.print("====================================\n\n", .{});

    // ===================================================================
    // READING DATA BACK FROM GPU TO CPU
    // ===================================================================

    // To read data back, we need a staging buffer and must copy GPU data to it.
    // The proper workflow in WebGPU is:
    //   1. Create staging buffer with CopyDst | MapRead usage
    //   2. Copy GPU buffer to staging buffer
    //   3. Wait for GPU work to complete
    //   4. Map the staging buffer for CPU access
    //   5. Read the data
    //   6. Unmap the buffer

    std.debug.print("Creating staging buffer for readback...\n", .{});

    // Note: We need BOTH CopyDst (so GPU can write to it) and MapRead (so CPU can read from it)
    const staging_buffer_desc = c.WGPUBufferDescriptor{
        .nextInChain = null,
        .label = "Staging Buffer",
        .usage = c.WGPUBufferUsage_CopyDst | c.WGPUBufferUsage_MapRead,
        .size = 16,
        .mappedAtCreation = 0,
    };

    const staging_buffer = c.wgpuDeviceCreateBuffer(app.device.?, &staging_buffer_desc);
    if (staging_buffer == null) {
        return error.BufferCreationFailed;
    }
    defer c.wgpuBufferRelease(staging_buffer);

    std.debug.print("✓ Staging buffer created!\n", .{});
    std.debug.print("  Usage: CopyDst | MapRead\n\n", .{});

    // Copy from buffer2 to staging buffer
    std.debug.print("Copying buffer2 -> staging buffer on GPU...\n", .{});

    const encoder2_desc = c.WGPUCommandEncoderDescriptor{
        .nextInChain = null,
        .label = "Readback Encoder",
    };
    const encoder2 = c.wgpuDeviceCreateCommandEncoder(app.device.?, &encoder2_desc);
    if (encoder2 == null) {
        return error.CommandEncoderCreationFailed;
    }
    defer c.wgpuCommandEncoderRelease(encoder2);

    c.wgpuCommandEncoderCopyBufferToBuffer(
        encoder2.?,
        buffer2.?,
        0,
        staging_buffer.?,
        0,
        16,
    );

    const cmd_buffer2_desc = c.WGPUCommandBufferDescriptor{
        .nextInChain = null,
        .label = "Readback Commands",
    };
    const cmd_buffer2 = c.wgpuCommandEncoderFinish(encoder2.?, &cmd_buffer2_desc);
    if (cmd_buffer2 == null) {
        return error.CommandBufferCreationFailed;
    }
    defer c.wgpuCommandBufferRelease(cmd_buffer2);

    c.wgpuQueueSubmit(app.queue.?, 1, &cmd_buffer2);
    std.debug.print("✓ Copy command submitted!\n", .{});

    // Poll device to ensure GPU work completes
    std.debug.print("Polling device to ensure GPU copy completes...\n", .{});
    var pre_poll_count: u32 = 0;
    while (pre_poll_count < 100) : (pre_poll_count += 1) {
        _ = wgpuDevicePoll(app.device.?, 0, null);
    }
    std.debug.print("✓ GPU copy should be complete!\n\n", .{});

    // Now request async mapping of the staging buffer
    std.debug.print("Requesting async buffer mapping...\n", .{});

    const MapContext = struct {
        ready: bool = false,
        status: c.WGPUBufferMapAsyncStatus = c.WGPUBufferMapAsyncStatus_Unknown,
    };

    var map_context = MapContext{};

    const onBufferMapped = struct {
        fn callback(
            status: c.WGPUBufferMapAsyncStatus,
            userdata: ?*anyopaque,
        ) callconv(.c) void {
            const ctx: *MapContext = @ptrCast(@alignCast(userdata));
            ctx.status = status;
            ctx.ready = true;
        }
    }.callback;

    c.wgpuBufferMapAsync(
        staging_buffer.?,
        c.WGPUMapMode_Read,
        0,
        16,
        onBufferMapped,
        &map_context,
    );

    // Poll the device until the mapping completes
    // This is the equivalent of device.tick() in the C++ tutorial
    std.debug.print("Polling device until mapping completes...\n", .{});
    var poll_count: u32 = 0;
    while (!map_context.ready) : (poll_count += 1) {
        // wgpuDevicePoll processes pending async operations
        // wait=true means block until some work is done
        const done = wgpuDevicePoll(app.device.?, 1, null);

        // Safety check to avoid infinite loop
        if (poll_count > 100) {
            std.debug.print("✗ Error: Mapping timed out after {} polls (done={})\n", .{ poll_count, done });
            return error.MappingTimeout;
        }
    }

    std.debug.print("✓ Buffer mapped after {} poll iterations!\n\n", .{poll_count});

    if (map_context.status != c.WGPUBufferMapAsyncStatus_Success) {
        std.debug.print("✗ Error: Mapping failed with status {}\n", .{map_context.status});
        return error.MappingFailed;
    }

    // Read the data
    const mapped_data = c.wgpuBufferGetConstMappedRange(
        staging_buffer.?,
        0,
        16,
    );

    if (mapped_data == null) {
        std.debug.print("✗ Error: Could not get mapped range\n", .{});
        return error.MappedRangeUnavailable;
    }

    const data_ptr: [*]const f32 = @ptrCast(@alignCast(mapped_data));
    std.debug.print("Data read back from GPU:\n", .{});
    std.debug.print("  [{d}, {d}, {d}, {d}]\n\n", .{
        data_ptr[0],
        data_ptr[1],
        data_ptr[2],
        data_ptr[3],
    });

    // Verify the data matches what we originally uploaded
    std.debug.print("Verifying data integrity...\n", .{});
    var all_match = true;
    for (numbers, 0..) |expected, i| {
        if (data_ptr[i] != expected) {
            std.debug.print("  ✗ Mismatch at index {}: expected {d}, got {d}\n", .{ i, expected, data_ptr[i] });
            all_match = false;
        }
    }

    if (all_match) {
        std.debug.print("✓ SUCCESS! Data survived the complete round trip!\n", .{});
        std.debug.print("  CPU [1,2,3,4] → buffer1 (writeBuffer) → buffer2 (GPU copy) → staging (GPU copy) → CPU [1,2,3,4]\n\n", .{});
    } else {
        std.debug.print("✗ Error: Data integrity check failed!\n\n", .{});
        return error.DataMismatch;
    }

    // Unmap the buffer
    c.wgpuBufferUnmap(staging_buffer.?);

    // ===================================================================
    // WHAT WE LEARNED
    // ===================================================================

    std.debug.print("====================================\n", .{});
    std.debug.print("Summary: What We Learned\n", .{});
    std.debug.print("====================================\n\n", .{});

    std.debug.print("Buffers:\n", .{});
    std.debug.print("  - Represent GPU memory allocations\n", .{});
    std.debug.print("  - Created with size and usage flags\n", .{});
    std.debug.print("  - Must specify intended operations (copy, map, etc.)\n\n", .{});

    std.debug.print("Data Transfer Methods:\n", .{});
    std.debug.print("  1. CPU->GPU: queue.writeBuffer() [easiest, no mapping]\n", .{});
    std.debug.print("  2. GPU->GPU: encoder.copyBufferToBuffer() [fastest]\n", .{});
    std.debug.print("  3. GPU->CPU: copy to staging buffer + mapAsync() [readback]\n\n", .{});

    std.debug.print("Usage Flags:\n", .{});
    std.debug.print("  - CopyDst: Buffer can receive copied data\n", .{});
    std.debug.print("  - CopySrc: Buffer can be copied from\n", .{});
    std.debug.print("  - MapRead: Buffer can be mapped for CPU reading\n", .{});
    std.debug.print("  - MapWrite: Buffer can be mapped for CPU writing\n\n", .{});

    std.debug.print("Reading Data Back:\n", .{});
    std.debug.print("  - Create staging buffer with MapRead usage\n", .{});
    std.debug.print("  - Copy GPU data to staging buffer\n", .{});
    std.debug.print("  - Use mapAsync() to map for reading\n", .{});
    std.debug.print("  - Access data via getMappedRange()\n", .{});
    std.debug.print("  - Unmap when done\n\n", .{});

    std.debug.print("Next Steps:\n", .{});
    std.debug.print("  - Use buffers to store vertex data\n", .{});
    std.debug.print("  - Learn about vertex attributes\n", .{});
    std.debug.print("  - Replace hardcoded triangle with buffer-based geometry\n\n", .{});

    std.debug.print("Next: Use buffers for vertex data in 03-vertex-attribute.zig\n", .{});
}
