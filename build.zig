const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Create a common module that all lessons can import
    const common_module = b.createModule(.{
        .root_source_file = b.path("src/common/webgpu_utils.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });

    // Add C library paths to the common module
    common_module.addIncludePath(b.path("deps/wgpu-native/include"));
    common_module.addIncludePath(.{ .cwd_relative = "/usr/local/include" });

    // Helper function to create an executable for a lesson
    const createLesson = struct {
        fn create(
            builder: *std.Build,
            tgt: std.Build.ResolvedTarget,
            opt: std.builtin.OptimizeMode,
            name: []const u8,
            source_file: []const u8,
            common_mod: *std.Build.Module,
        ) *std.Build.Step.Compile {
            const exe = builder.addExecutable(.{
                .name = name,
                .root_module = builder.createModule(.{
                    .root_source_file = builder.path(source_file),
                    .target = tgt,
                    .optimize = opt,
                }),
            });

            // Add the common module as an import
            exe.root_module.addImport("common", common_mod);

            // Link C standard library
            exe.linkLibC();

            // Add wgpu-native headers and library
            exe.addIncludePath(builder.path("deps/wgpu-native/include"));
            exe.addLibraryPath(builder.path("deps/wgpu-native/lib"));
            exe.linkSystemLibrary("wgpu_native");

            // Add GLFW headers and library (from homebrew)
            exe.addIncludePath(.{ .cwd_relative = "/usr/local/include" });
            exe.addLibraryPath(.{ .cwd_relative = "/usr/local/lib" });
            exe.linkSystemLibrary("glfw");

            // On macOS, we need to link against system frameworks
            if (tgt.result.os.tag == .macos) {
                exe.linkFramework("Metal");
                exe.linkFramework("CoreGraphics");
                exe.linkFramework("Foundation");
                exe.linkFramework("QuartzCore");
                exe.linkFramework("IOKit"); // Required by GLFW
                exe.linkFramework("Cocoa"); // Required by GLFW
            }

            return exe;
        }
    }.create;

    // Create executables for each lesson
    const lessons = .{
        .{ "001-hello-webgpu", "src/getting-started/001-hello-webgpu.zig" },
        .{ "005-adapter", "src/getting-started/005-adapter.zig" },
        .{ "010-device", "src/getting-started/010-device.zig" },
        .{ "015-command-queue", "src/getting-started/015-command-queue.zig" },
        .{ "020-opening-window", "src/getting-started/020-opening-window.zig" },
        .{ "025-first-color", "src/getting-started/025-first-color.zig" },
        .{ "030-hello-triangle", "src/basic-3d-rendering/030-hello-triangle.zig" },
        .{ "031-buffers", "src/basic-3d-rendering/031-buffers.zig" },
        .{ "032-vertex-attribute", "src/basic-3d-rendering/032-vertex-attribute.zig" },
        .{ "033-multiple-attributes", "src/basic-3d-rendering/033-multiple-attributes.zig" },
        .{ "034-index-buffer", "src/basic-3d-rendering/034-index-buffer.zig" },
        .{ "037-loading-from-file", "src/basic-3d-rendering/037-loading-from-file.zig" },
        .{ "039-first-uniform", "src/basic-3d-rendering/039-first-uniform.zig" },
        .{ "043-more-uniforms", "src/basic-3d-rendering/043-more-uniforms.zig" },
        .{ "044-dynamic-uniforms", "src/basic-3d-rendering/044-dynamic-uniforms.zig" },
        .{ "050-simple-3d", "src/basic-3d-rendering/050-simple-3d.zig" },
        .{ "052-depth-buffer", "src/basic-3d-rendering/052-depth-buffer.zig" },
        .{ "054-transformation-matrices", "src/basic-3d-rendering/054-transformation-matrices.zig" },
        .{ "055-projection-matrices", "src/basic-3d-rendering/055-projection-matrices.zig" },
        .{ "056-basic-shading", "src/basic-3d-rendering/056-basic-shading.zig" },
        .{ "058-loading-from-file", "src/basic-3d-rendering/058-loading-from-file.zig" },
        .{ "060-a-first-texture", "src/basic-3d-rendering/060-a-first-texture.zig" },
        .{ "065-texture-mapping", "src/basic-3d-rendering/065-texture-mapping.zig" },
        .{ "070-sampler", "src/basic-3d-rendering/070-sampler.zig" },
        // Add more lessons as they're created
    };

    inline for (lessons) |lesson| {
        const exe = createLesson(b, target, optimize, lesson[0], lesson[1], common_module);

        // Install the executable
        b.installArtifact(exe);

        // Create a run step for this lesson
        const run_cmd = b.addRunArtifact(exe);
        run_cmd.step.dependOn(b.getInstallStep());

        // Create a named step to run this lesson
        const run_step = b.step(
            b.fmt("run-{s}", .{lesson[0]}),
            b.fmt("Run lesson: {s}", .{lesson[0]}),
        );
        run_step.dependOn(&run_cmd.step);
    }

    // Default "run" step runs the first lesson
    const default_exe = createLesson(b, target, optimize, "default", "src/getting-started/001-hello-webgpu.zig", common_module);

    const run_cmd = b.addRunArtifact(default_exe);
    run_cmd.step.dependOn(b.getInstallStep());

    const run_step = b.step("run", "Run the default lesson (001-hello-webgpu)");
    run_step.dependOn(&run_cmd.step);
}
