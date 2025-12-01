# Getting Started with WysiWGPU

Welcome! This guide will help you start learning Zig through WebGPU programming.

## Step 1: Install Zig

Download and install Zig from: https://ziglang.org/download/

Verify installation:
```bash
zig version
```

## Step 2: Clone/Setup This Project

You're already here! The project structure is:

```
wysiwgpu/
├── README.md              # Project overview
├── CLAUDE.md              # Detailed curriculum and progress
├── GETTING_STARTED.md     # This file
├── .gitignore
└── src/
    ├── getting-started/   # Start here!
    ├── basic-3d-rendering/
    └── basic-compute/
```

## Step 3: Install Prerequisites

This project uses zgpu (Dawn-based WebGPU) and zglfw (GLFW windowing).

**Install GLFW:**
```bash
# macOS
brew install glfw

# Linux (Ubuntu/Debian)
sudo apt-get install libglfw3-dev

# Windows
# Download from: https://www.glfw.org/download.html
```

**Note:** The first build will take a while as Zig downloads and compiles Dawn. This is normal!

## Step 4: Build and Run Your First Lesson

The project uses a build system that manages all dependencies automatically.

**Build the project:**
```bash
zig build
```

**Run the default lesson (01-hello-webgpu):**
```bash
zig build run
```

**Run a specific lesson:**
```bash
zig build run-01-hello-webgpu
zig build run-02-adapter
```

You should see:
```
Lesson 01: Hello WebGPU
========================

Creating WebGPU instance...
✓ WebGPU instance created successfully!
✓ Using Dawn implementation (Metal backend on macOS)

Next: Learn about adapters in 02-adapter.zig
```

## Step 5: Tech Stack

This project uses:
- **zgpu**: Zig bindings for WebGPU (uses Dawn internally)
- **zglfw**: Zig bindings for GLFW windowing
- **Dawn**: Google's WebGPU implementation (Metal backend on macOS)
- **Zig package manager**: Automatic dependency management

All dependencies are fetched and built automatically on first `zig build`.

## Step 6: Learning Path

1. **Start with Getting Started lessons** (src/getting-started/)
   - Complete lessons 01-07 in order
   - Each builds on the previous
   - Take your time!

2. **Move to Basic 3D Rendering** (src/basic-3d-rendering/)
   - Your first triangle
   - Vertex buffers and attributes
   - Uniforms and transformations
   - 3D meshes and lighting

3. **Explore Compute Shaders** (src/basic-compute/)
   - GPU computation
   - Image processing
   - Procedural generation

## Tips for Success

### Learning Zig
- **Read the official docs**: https://ziglang.org/documentation/master/
- **Zig is explicit**: No hidden allocations or control flow
- **Errors are values**: Use `try` and handle errors explicitly
- **Comptime is powerful**: Code runs at compile-time for zero-cost abstractions

### Learning WebGPU
- **Follow the original tutorial**: https://eliemichel.github.io/LearnWebGPU/
- **WebGPU is explicit too**: You control everything
- **Think in pipelines**: Setup → Record → Submit → Present

### Working Through Lessons
1. Read the lesson file comments
2. Run the program
3. Modify values and experiment
4. Break things and fix them
5. Move to the next lesson

## Project Goals

Each lesson file should:
- ✅ Be self-contained and runnable
- ✅ Have clear comments explaining concepts
- ✅ Build on previous lessons
- ✅ Produce visible output (when applicable)
- ✅ Teach both Zig and WebGPU

## Next Steps

1. Run the first lesson (you did this in Step 3!)
2. Start reading the Zig documentation
3. Read the first chapter of LearnWebGPU
4. Begin implementing actual WebGPU code in the lessons

## Questions?

- Zig community: https://ziglang.org/community/
- WebGPU spec: https://gpuweb.github.io/gpuweb/
- Original tutorial: https://eliemichel.github.io/LearnWebGPU/

Happy learning! 🚀
