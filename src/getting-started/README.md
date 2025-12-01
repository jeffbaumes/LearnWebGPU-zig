# Getting Started Lessons

These lessons cover the foundational concepts of WebGPU and basic Zig patterns.

## Lessons

1. **[01-hello-webgpu.zig](01-hello-webgpu.zig)** - Create your first WebGPU instance
2. **[02-adapter.zig](02-adapter.zig)** - Select GPU hardware (adapter)
3. **[03-device.zig](03-device.zig)** - Initialize a logical device
4. **[04-command-queue.zig](04-command-queue.zig)** - Submit work to the GPU
5. **[05-opening-window.zig](05-opening-window.zig)** - Create a window for rendering
6. **[06-first-color.zig](06-first-color.zig)** - Render your first color
7. **[07-zig-patterns.zig](07-zig-patterns.zig)** - Zig idioms for clean WebGPU code

## Running These Lessons

Each lesson is self-contained:

```bash
zig run 01-hello-webgpu.zig
```

## What You'll Learn

- WebGPU initialization and setup
- GPU hardware selection and device creation
- Command submission model
- Window creation and surface configuration
- Basic rendering
- Zig patterns: error handling, memory management, comptime

## Tips for Beginners

- Read each file from top to bottom
- Run the program and observe the output
- Modify values and see what happens
- Don't worry about understanding everything immediately
- Each lesson builds on the previous one

## Reference

Original C++ tutorial: https://eliemichel.github.io/LearnWebGPU/getting-started/
