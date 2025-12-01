# WysiWGPU - Learn Zig through WebGPU

A Zig adaptation of the excellent [LearnWebGPU for C++](https://eliemichel.github.io/LearnWebGPU/) tutorial by Élie Michel.

## Project Philosophy

This project mirrors the structure and progression of the LearnWebGPU tutorial, with each lesson as a **self-contained, runnable Zig program**. Each step builds your understanding progressively, allowing you to learn both Zig and WebGPU simultaneously.

## Tech Stack

**WebGPU Implementation:**
- **[zgpu](https://github.com/zig-gamedev/zgpu)** - Zig bindings for WebGPU
- **[Dawn](https://dawn.googlesource.com/dawn)** - Google's WebGPU implementation (used by zgpu)
- **Metal backend** on macOS (automatic via Dawn)

**Windowing:**
- **[zglfw](https://github.com/zig-gamedev/zglfw)** - Zig bindings for GLFW
- **[GLFW](https://www.glfw.org/)** - Cross-platform windowing library

**Why This Stack?**
- ✅ Automatic dependency management via Zig package manager
- ✅ Precompiled Dawn binaries (no manual compilation)
- ✅ Excellent error messages from Dawn
- ✅ Active maintenance and good documentation
- ✅ Similar structure to the C++ tutorial

## Structure

Each lesson is a standalone `.zig` file that can be compiled and run independently. Files are named using the **step number** from the original LearnWebGPU tutorial (e.g., `032-vertex-attribute.zig` corresponds to step032 in the original tutorial):

```
src/
├── getting-started/
│   ├── 001-hello-webgpu.zig       (step001)
│   ├── 005-adapter.zig             (step005)
│   ├── 010-device.zig              (step010)
│   ├── 015-command-queue.zig       (step015)
│   ├── 020-opening-window.zig      (step020)
│   ├── 025-first-color.zig         (step025)
│   └── 030-zig-patterns.zig        (planned)
├── basic-3d-rendering/
│   ├── 030-hello-triangle.zig      (step030)
│   ├── 031-buffers.zig             (step031)
│   ├── 032-vertex-attribute.zig    (step032)
│   ├── 033-multiple-attributes.zig (planned)
│   ├── 034-index-buffer.zig        (planned)
│   └── ... (continuing with more lessons)
└── basic-compute/
    └── ... (future lessons)
```

## Tutorial Progression

### 1. Getting Started (7 lessons)
Foundation and basic concepts:
- ✅ Hello WebGPU - Initial WebGPU setup
- ✅ The Adapter - GPU hardware selection
- ✅ The Device - Device initialization
- ✅ The Command Queue - Managing GPU commands
- ✅ Opening a window - Display window creation
- ✅ First Color - Basic color rendering
- ✅ Zig Patterns - Zig idioms for WebGPU (replaces "C++ wrapper")

### 2. Basic 3D Rendering (~28 lessons)
Progressive rendering techniques:

**Hello Triangle**
- ✅ Hello Triangle - First rendered shape

**Input Geometry (5 lessons)**
- ✅ Playing with buffers
- ✅ A first Vertex Attribute
- ✅ Multiple Attributes
- ✅ Index Buffer
- ✅ Loading from file

**Shader Uniforms (3 lessons)**
- ✅ A first uniform
- ✅ More uniforms
- ✅ Dynamic uniforms

**3D Meshes (6 lessons)**
- ✅ A simple example
- 📝 Depth buffer
- ✅ Transformation matrices
- ✅ Projection matrices
- ✅ Basic shading
- ✅ Loading from file

**Texturing (4 lessons)**
- ✅ A first texture
- ✅ Texture mapping
- ✅ Sampler
- ✅ Loading from file

**Some Interaction (5 lessons)**
- ✅ Refactoring
- ✅ Resizing the window
- ✅ Camera control
- ✅ Simple GUI
- ✅ Lighting control

**Lighting and Material (5 lessons)**
- ✅ Specularity
- ✅ Normal mapping
- 🚧 Image-Based Lighting (WIP in original)
- 🚧 Cube Maps (WIP in original)
- 🚧 Physically-Based Materials (WIP in original)

### 3. Basic Compute
GPU compute operations:
- Compute Pipeline
- Image Processing
- Procedural Geometry

### 4. Advanced Techniques (Future)
- Instanced Drawing
- Deferred Shading
- Shadow Maps
- And more...

## Running a Lesson

The project uses a build system for automatic dependency management:

```bash
# Build all lessons
zig build

# Run the default lesson (001-hello-webgpu)
zig build run

# Run a specific lesson (using the step number)
zig build run-001-hello-webgpu
zig build run-005-adapter
zig build run-032-vertex-attribute
```

**First build note:** The initial build downloads and compiles Dawn, which takes 5-10 minutes. Subsequent builds are much faster.

## Prerequisites

- **Zig** (0.13.0 or later) - https://ziglang.org/download/
- **GLFW** - Install via package manager:
  ```bash
  # macOS
  brew install glfw

  # Linux
  sudo apt-get install libglfw3-dev
  ```
- **zgpu and zglfw** - Automatically fetched by Zig package manager

## Learning Goals

- **Learn Zig**: Understand Zig's syntax, comptime, error handling, and memory management
- **Learn WebGPU**: Master modern GPU programming through a progressive curriculum
- **Practical Experience**: Each lesson produces visible, runnable results
- **Incremental Complexity**: Build understanding step-by-step

## Zig-Specific Considerations

This adaptation will highlight Zig's unique features:
- **Comptime**: Compile-time code execution for performance and type safety
- **Error Handling**: Explicit error handling with `try` and error unions
- **Memory Management**: Manual but safe memory management with allocators
- **No Hidden Control Flow**: Everything is explicit
- **C Interop**: Direct integration with WebGPU C API

## Credits

Original tutorial: [LearnWebGPU for C++](https://eliemichel.github.io/LearnWebGPU/) by Élie Michel

This is an educational adaptation to help learn Zig through graphics programming.

## Status

🚀 **Getting Started** - Basic infrastructure complete

**Completed:**
- ✅ Project structure and documentation
- ✅ Build system with zgpu/zglfw integration
- ✅ Lesson 001: Hello WebGPU (step001)
- ✅ Lesson 005: The Adapter (step005)
- ✅ Lesson 010: The Device (step010)
- ✅ Lesson 015: The Command Queue (step015)
- ✅ Lesson 020: Opening a Window (step020)
- ✅ Lesson 025: First Color (step025)
- ✅ Lesson 030: Hello Triangle (step030)
- ✅ Lesson 031: Buffers (step031)
- ✅ Lesson 032: Vertex Attribute (step032)
- ✅ Lesson 033: Multiple Attributes (step033)
- ✅ Lesson 034: Index Buffer (step034)
- ✅ Lesson 037: Loading from File (step037)
- ✅ Lesson 039: A First Uniform (step039)
- ✅ Lesson 043: More Uniforms (step043)
- ✅ Lesson 044: Dynamic Uniforms (step044)
- ✅ Lesson 050: Simple 3D Example (step050)
- ✅ Lesson 052: Depth Buffer (step052)
- ✅ Lesson 054: Transformation Matrices (step054)
- ✅ Lesson 055: Projection Matrices (step055)
- ✅ Lesson 056: Basic Shading (step056)
- ✅ Lesson 058: Loading from File (step058)
- ✅ Lesson 060: A First Texture (step060)
- ✅ Lesson 065: Texture Mapping (step065)
- ✅ Lesson 070: Sampler (step070)

**Next Steps:**
- 📝 Remaining Basic 3D Rendering lessons
- 📝 Compute shader lessons

Legend:
- ✅ Complete and tested
- 🚧 Work in progress
- 📝 Planned
