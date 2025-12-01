// Matrix 4x4 utilities for 3D transformations
//
// This module provides basic 4x4 matrix operations for 3D graphics:
// - Identity, translation, scaling, rotation matrices
// - Matrix multiplication
//
// Note: Matrices are stored in column-major order to match WGSL/WebGPU conventions

const std = @import("std");

/// A 4x4 matrix stored in column-major order
/// Layout: [col0, col1, col2, col3] where each column is a vec4
pub const Mat4 = extern struct {
    data: [16]f32,

    /// Create an identity matrix
    pub fn identity() Mat4 {
        return Mat4{
            .data = [16]f32{
                1.0, 0.0, 0.0, 0.0, // column 0
                0.0, 1.0, 0.0, 0.0, // column 1
                0.0, 0.0, 1.0, 0.0, // column 2
                0.0, 0.0, 0.0, 1.0, // column 3
            },
        };
    }

    /// Create a translation matrix
    pub fn translation(tx: f32, ty: f32, tz: f32) Mat4 {
        return Mat4{
            .data = [16]f32{
                1.0, 0.0, 0.0, 0.0, // column 0
                0.0, 1.0, 0.0, 0.0, // column 1
                0.0, 0.0, 1.0, 0.0, // column 2
                tx,  ty,  tz,  1.0, // column 3 (translation)
            },
        };
    }

    /// Create a scaling matrix
    pub fn scaling(sx: f32, sy: f32, sz: f32) Mat4 {
        return Mat4{
            .data = [16]f32{
                sx,  0.0, 0.0, 0.0, // column 0
                0.0, sy,  0.0, 0.0, // column 1
                0.0, 0.0, sz,  0.0, // column 2
                0.0, 0.0, 0.0, 1.0, // column 3
            },
        };
    }

    /// Create a rotation matrix around the X axis
    pub fn rotationX(angle: f32) Mat4 {
        const c = @cos(angle);
        const s = @sin(angle);
        return Mat4{
            .data = [16]f32{
                1.0, 0.0, 0.0, 0.0, // column 0
                0.0, c,   s,   0.0, // column 1
                0.0, -s,  c,   0.0, // column 2
                0.0, 0.0, 0.0, 1.0, // column 3
            },
        };
    }

    /// Create a rotation matrix around the Y axis
    pub fn rotationY(angle: f32) Mat4 {
        const c = @cos(angle);
        const s = @sin(angle);
        return Mat4{
            .data = [16]f32{
                c,   0.0, -s,  0.0, // column 0
                0.0, 1.0, 0.0, 0.0, // column 1
                s,   0.0, c,   0.0, // column 2
                0.0, 0.0, 0.0, 1.0, // column 3
            },
        };
    }

    /// Create a rotation matrix around the Z axis
    pub fn rotationZ(angle: f32) Mat4 {
        const c = @cos(angle);
        const s = @sin(angle);
        return Mat4{
            .data = [16]f32{
                c,   s,   0.0, 0.0, // column 0
                -s,  c,   0.0, 0.0, // column 1
                0.0, 0.0, 1.0, 0.0, // column 2
                0.0, 0.0, 0.0, 1.0, // column 3
            },
        };
    }

    /// Multiply two matrices: result = a * b
    /// Note: Matrix multiplication is not commutative (a * b ≠ b * a)
    /// The order matters: a * b means "apply b first, then a"
    pub fn mul(a: Mat4, b: Mat4) Mat4 {
        var result: Mat4 = undefined;

        // For each column in the result
        var col: usize = 0;
        while (col < 4) : (col += 1) {
            // For each row in the result
            var row: usize = 0;
            while (row < 4) : (row += 1) {
                var sum: f32 = 0.0;
                var k: usize = 0;
                while (k < 4) : (k += 1) {
                    // result[row,col] = sum of a[row,k] * b[k,col]
                    sum += a.data[k * 4 + row] * b.data[col * 4 + k];
                }
                result.data[col * 4 + row] = sum;
            }
        }

        return result;
    }

    /// Helper to access matrix element at (row, col)
    pub fn get(self: Mat4, row: usize, col: usize) f32 {
        return self.data[col * 4 + row];
    }

    /// Helper to set matrix element at (row, col)
    pub fn set(self: *Mat4, row: usize, col: usize, value: f32) void {
        self.data[col * 4 + row] = value;
    }
};

// Compile-time verification that Mat4 has the expected size
comptime {
    if (@sizeOf(Mat4) != 64) {
        @compileError("Mat4 must be 64 bytes (16 floats)");
    }
}
