// hello_cube.zig — Generates a cube USDA file to verify output
const std = @import("std");
const zusd = @import("zusd");

pub fn main() !void {
    var gpa: std.heap.GeneralPurposeAllocator(.{}) = .init;
    defer _ = gpa.deinit();
    const alloc = gpa.allocator();

    var stage = try zusd.Stage.init(alloc, .{
        .up_axis = .y,
        .meters_per_unit = 0.01,
        .default_prim = "World",
    });
    defer stage.deinit();

    // Xform parent
    const world = try stage.definePrim("/World", .xform);
    const identity = [4][4]f64{
        .{ 1, 0, 0, 0 },
        .{ 0, 1, 0, 0 },
        .{ 0, 0, 1, 0 },
        .{ 0, 0, 0, 1 },
    };
    try world.setTransform(identity);

    // Cube mesh
    const mesh = try stage.definePrim("/World/Cube", .mesh);

    const points = [_][3]f32{
        .{ -0.5, -0.5, 0.5 },  .{ 0.5, -0.5, 0.5 },
        .{ 0.5, 0.5, 0.5 },    .{ -0.5, 0.5, 0.5 },
        .{ -0.5, -0.5, -0.5 }, .{ 0.5, -0.5, -0.5 },
        .{ 0.5, 0.5, -0.5 },   .{ -0.5, 0.5, -0.5 },
    };
    const face_counts = [_]i32{ 4, 4, 4, 4, 4, 4 };
    const face_indices = [_]i32{
        0, 1, 2, 3,
        5, 4, 7, 6,
        1, 5, 6, 2,
        4, 0, 3, 7,
        3, 2, 6, 7,
        4, 5, 1, 0,
    };
    const normals = [_][3]f32{
        .{ 0, 0, 1 },  .{ 0, 0, 1 },  .{ 0, 0, 1 },  .{ 0, 0, 1 },
        .{ 0, 0, -1 }, .{ 0, 0, -1 }, .{ 0, 0, -1 }, .{ 0, 0, -1 },
        .{ 1, 0, 0 },  .{ 1, 0, 0 },  .{ 1, 0, 0 },  .{ 1, 0, 0 },
        .{ -1, 0, 0 }, .{ -1, 0, 0 }, .{ -1, 0, 0 }, .{ -1, 0, 0 },
        .{ 0, 1, 0 },  .{ 0, 1, 0 },  .{ 0, 1, 0 },  .{ 0, 1, 0 },
        .{ 0, -1, 0 }, .{ 0, -1, 0 }, .{ 0, -1, 0 }, .{ 0, -1, 0 },
    };

    try mesh.setPoints(&points);
    try mesh.setFaceVertexCounts(&face_counts);
    try mesh.setFaceVertexIndices(&face_indices);
    try mesh.setNormals(&normals, .face_varying);
    try mesh.setCustomData("generator", .{ .token = "zusd 0.1.0" });

    try stage.save("examples/hello_cube.usda");
}
