// zusd — Native Zig implementation of OpenUSD
// Copyright (c) 2026 David Clabaugh — MIT License
//
// Phase 1: USDA writer with support for UsdGeomMesh, UsdGeomPoints,
// UsdGeomBasisCurves, UsdGeomXform, UsdSkel, and UsdPhysics schemas.

const std = @import("std");

// Core types
pub const Stage = @import("Stage.zig");
pub const Prim = @import("Prim.zig");

// Type re-exports for convenience
const types = @import("types.zig");
pub const UpAxis = types.UpAxis;
pub const PrimType = types.PrimType;
pub const Interpolation = types.Interpolation;
pub const CurveType = types.CurveType;
pub const CurveBasis = types.CurveBasis;
pub const CurveWrap = types.CurveWrap;
pub const Value = types.Value;
pub const Relationship = types.Relationship;
pub const StageMetadata = types.StageMetadata;

// Pull in tests from all submodules
comptime {
    _ = @import("types.zig");
    _ = @import("Prim.zig");
    _ = @import("Stage.zig");
    _ = @import("usda.zig");
}

// ===========================================================================
// Integration tests
// ===========================================================================

test "basic cube mesh" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{
        .up_axis = .y,
        .meters_per_unit = 0.01,
        .default_prim = "World",
    });
    defer stage.deinit();

    const mesh = try stage.definePrim("/World/Cube", .mesh);

    // Unit cube vertices
    const points = [_][3]f32{
        .{ -0.5, -0.5, 0.5 },  .{ 0.5, -0.5, 0.5 },
        .{ 0.5, 0.5, 0.5 },    .{ -0.5, 0.5, 0.5 },
        .{ -0.5, -0.5, -0.5 }, .{ 0.5, -0.5, -0.5 },
        .{ 0.5, 0.5, -0.5 },   .{ -0.5, 0.5, -0.5 },
    };
    const face_counts = [_]i32{ 4, 4, 4, 4, 4, 4 };
    const face_indices = [_]i32{
        0, 1, 2, 3, // front
        5, 4, 7, 6, // back
        1, 5, 6, 2, // right
        4, 0, 3, 7, // left
        3, 2, 6, 7, // top
        4, 5, 1, 0, // bottom
    };

    try mesh.setPoints(&points);
    try mesh.setFaceVertexCounts(&face_counts);
    try mesh.setFaceVertexIndices(&face_indices);

    const out = "test_cube.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    // Verify output
    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "#usda 1.0");
    try expect(content, "defaultPrim = \"World\"");
    try expect(content, "upAxis = \"Y\"");
    try expect(content, "metersPerUnit = 0.01");
    try expect(content, "def Xform \"World\"");
    try expect(content, "def Mesh \"Cube\"");
    try expect(content, "faceVertexCounts");
    try expect(content, "faceVertexIndices");
    try expect(content, "point3f[] points = [");
}

test "animated mesh with time samples" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{
        .start_time_code = 0,
        .end_time_code = 2,
        .time_codes_per_second = 24,
    });
    defer stage.deinit();

    const mesh = try stage.definePrim("/Animated", .mesh);

    const counts = [_]i32{3};
    const indices = [_]i32{ 0, 1, 2 };
    try mesh.setFaceVertexCounts(&counts);
    try mesh.setFaceVertexIndices(&indices);

    const f0 = [_][3]f32{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 } };
    const f1 = [_][3]f32{ .{ 0, 0.5, 0 }, .{ 1, 0.5, 0 }, .{ 0, 1.5, 0 } };
    const f2 = [_][3]f32{ .{ 0, 1, 0 }, .{ 1, 1, 0 }, .{ 0, 2, 0 } };
    try mesh.setPointsSample(0, &f0);
    try mesh.setPointsSample(1, &f1);
    try mesh.setPointsSample(2, &f2);

    const out = "test_animated.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "points.timeSamples");
    try expect(content, "startTimeCode = 0");
    try expect(content, "endTimeCode = 2");
    try expect(content, "0: [");
    try expect(content, "1: [");
    try expect(content, "2: [");
}

test "points with velocities" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{});
    defer stage.deinit();

    const pts = try stage.definePrim("/Particles", .points);

    const positions = [_][3]f32{ .{ 0, 0, 0 }, .{ 1, 1, 1 }, .{ 2, 0, 2 } };
    const velocities = [_][3]f32{ .{ 0.1, 0, 0 }, .{ 0, 0.1, 0 }, .{ 0, 0, 0.1 } };
    const widths = [_]f32{ 0.05, 0.05, 0.05 };

    try pts.setPoints(&positions);
    try pts.setVelocities(&velocities);
    try pts.setWidths(&widths);

    const out = "test_points.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "def Points \"Particles\"");
    try expect(content, "point3f[] points = [");
    try expect(content, "vector3f[] velocities = [");
    try expect(content, "float[] widths = [");
}

test "basis curves" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{});
    defer stage.deinit();

    const curves = try stage.definePrim("/Cables", .basis_curves);

    const positions = [_][3]f32{
        .{ 0, 0, 0 }, .{ 1, 1, 0 }, .{ 2, 0, 0 }, .{ 3, 1, 0 },
    };
    const cv_counts = [_]i32{4};
    const w = [_]f32{ 0.01, 0.01, 0.01, 0.01 };

    try curves.setPoints(&positions);
    try curves.setCurveVertexCounts(&cv_counts);
    try curves.setCurveType(.cubic);
    try curves.setCurveBasis(.bspline);
    try curves.setCurveWrap(.nonperiodic);
    try curves.setWidths(&w);

    const out = "test_curves.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "def BasisCurves \"Cables\"");
    try expect(content, "\"cubic\"");
    try expect(content, "\"bspline\"");
    try expect(content, "\"nonperiodic\"");
    try expect(content, "curveVertexCounts");
}

test "xform with transform" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{});
    defer stage.deinit();

    const xform = try stage.definePrim("/World", .xform);

    const identity = [4][4]f64{
        .{ 1, 0, 0, 0 },
        .{ 0, 1, 0, 0 },
        .{ 0, 0, 1, 0 },
        .{ 0, 0, 0, 1 },
    };
    try xform.setTransform(identity);

    const out = "test_xform.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "def Xform \"World\"");
    try expect(content, "xformOp:transform");
    try expect(content, "xformOpOrder");
}

test "skeleton with joints" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{});
    defer stage.deinit();

    const skel = try stage.definePrim("/Skeleton", .skeleton);

    const joints = [_][]const u8{ "Root", "Root/Spine", "Root/Spine/Head" };
    const identity = [4][4]f64{
        .{ 1, 0, 0, 0 },
        .{ 0, 1, 0, 0 },
        .{ 0, 0, 1, 0 },
        .{ 0, 0, 0, 1 },
    };
    const transforms = [_][4][4]f64{ identity, identity, identity };

    try skel.setJoints(&joints);
    try skel.setBindTransforms(&transforms);
    try skel.setRestTransforms(&transforms);

    const out = "test_skeleton.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "def Skeleton \"Skeleton\"");
    try expect(content, "\"Root\"");
    try expect(content, "\"Root/Spine\"");
    try expect(content, "\"Root/Spine/Head\"");
    try expect(content, "bindTransforms");
    try expect(content, "restTransforms");
}

test "physics rigid body" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{});
    defer stage.deinit();

    const body = try stage.definePrim("/Body", .mesh);

    const points = [_][3]f32{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 } };
    const counts = [_]i32{3};
    const indices = [_]i32{ 0, 1, 2 };

    try body.setPoints(&points);
    try body.setFaceVertexCounts(&counts);
    try body.setFaceVertexIndices(&indices);
    try body.setMass(1.5);
    try body.applyCollision();
    try body.applyRigidBody();

    const out = "test_physics.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "PhysicsMassAPI");
    try expect(content, "PhysicsCollisionAPI");
    try expect(content, "PhysicsRigidBodyAPI");
    try expect(content, "physics:mass");
}

test "custom data" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{});
    defer stage.deinit();

    const prim = try stage.definePrim("/Annotated", .mesh);
    try prim.setCustomData("author", .{ .token = "zusd" });
    try prim.setCustomData("version", .{ .float_val = 0.1 });
    try prim.setCustomData("animated", .{ .bool_val = true });

    const out = "test_custom.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "customData = {");
    try expect(content, "string author = \"zusd\"");
    try expect(content, "animated");
}

test "prim hierarchy" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{
        .default_prim = "World",
    });
    defer stage.deinit();

    _ = try stage.definePrim("/World", .xform);
    _ = try stage.definePrim("/World/Ground", .mesh);
    _ = try stage.definePrim("/World/Character/Body", .mesh);
    _ = try stage.definePrim("/World/Character/Head", .mesh);

    const out = "test_hierarchy.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "def Xform \"World\"");
    try expect(content, "def Mesh \"Ground\"");
    try expect(content, "def Xform \"Character\"");
    try expect(content, "def Mesh \"Body\"");
    try expect(content, "def Mesh \"Head\"");
}

test "normals and UVs with interpolation" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{});
    defer stage.deinit();

    const mesh = try stage.definePrim("/Mesh", .mesh);

    const points = [_][3]f32{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 } };
    const counts = [_]i32{3};
    const indices = [_]i32{ 0, 1, 2 };
    const normals = [_][3]f32{ .{ 0, 0, 1 }, .{ 0, 0, 1 }, .{ 0, 0, 1 } };
    const uvs = [_][2]f32{ .{ 0, 0 }, .{ 1, 0 }, .{ 0, 1 } };

    try mesh.setPoints(&points);
    try mesh.setFaceVertexCounts(&counts);
    try mesh.setFaceVertexIndices(&indices);
    try mesh.setNormals(&normals, .face_varying);
    try mesh.setUVs(&uvs, .face_varying);

    const out = "test_normals_uvs.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "normal3f[] normals = [");
    try expect(content, "texCoord2f[] primvars:st = [");
    try expect(content, "faceVarying");
}

test "time-sampled transform" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{
        .start_time_code = 0,
        .end_time_code = 1,
    });
    defer stage.deinit();

    const xform = try stage.definePrim("/Mover", .xform);

    const m0 = [4][4]f64{
        .{ 1, 0, 0, 0 },
        .{ 0, 1, 0, 0 },
        .{ 0, 0, 1, 0 },
        .{ 0, 0, 0, 1 },
    };
    const m1 = [4][4]f64{
        .{ 1, 0, 0, 0 },
        .{ 0, 1, 0, 0 },
        .{ 0, 0, 1, 0 },
        .{ 5, 0, 0, 1 },
    };

    try xform.setTransformSample(0, m0);
    try xform.setTransformSample(1, m1);

    const out = "test_anim_xform.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "xformOp:transform.timeSamples");
    try expect(content, "xformOpOrder");
}

test "point instancer" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{
        .start_time_code = 0,
        .end_time_code = 1,
    });
    defer stage.deinit();

    const instancer = try stage.definePrim("/Debris", .point_instancer);

    const proto_indices = [_]i32{ 0, 0, 1, 0 };
    try instancer.setProtoIndices(&proto_indices);
    try instancer.setPrototypeRel(&.{ "/Debris/Prototypes/Rock", "/Debris/Prototypes/Shard" });

    // Frame 0
    const pos0 = [_][3]f32{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 2, 0, 0 }, .{ 3, 0, 0 } };
    const orient0 = [_][4]f32{ .{ 1, 0, 0, 0 }, .{ 1, 0, 0, 0 }, .{ 1, 0, 0, 0 }, .{ 1, 0, 0, 0 } };
    const scale0 = [_][3]f32{ .{ 1, 1, 1 }, .{ 1, 1, 1 }, .{ 0.5, 0.5, 0.5 }, .{ 1, 1, 1 } };
    try instancer.setPointsSample(0, &pos0);
    try instancer.setOrientationsSample(0, &orient0);
    try instancer.setScalesSample(0, &scale0);

    // Frame 1
    const pos1 = [_][3]f32{ .{ 0, 1, 0 }, .{ 1, 1, 0 }, .{ 2, 1, 0 }, .{ 3, 1, 0 } };
    try instancer.setPointsSample(1, &pos1);

    // Prototypes scope
    _ = try stage.definePrim("/Debris/Prototypes", .scope);
    _ = try stage.definePrim("/Debris/Prototypes/Rock", .xform);
    _ = try stage.definePrim("/Debris/Prototypes/Shard", .xform);

    const out = "test_instancer.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "def PointInstancer \"Debris\"");
    try expect(content, "int[] protoIndices = [");
    try expect(content, "rel prototypes = [");
    try expect(content, "</Debris/Prototypes/Rock>");
    try expect(content, "</Debris/Prototypes/Shard>");
    try expect(content, "points.timeSamples");
    try expect(content, "orientations.timeSamples");
    try expect(content, "scales.timeSamples");
    try expect(content, "def Scope \"Prototypes\"");
    try expect(content, "def Xform \"Rock\"");
    try expect(content, "def Xform \"Shard\"");
}

test "material system" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{
        .default_prim = "World",
    });
    defer stage.deinit();

    // Create material scope and a material
    _ = try stage.definePrim("/Materials", .scope);
    const mat = try stage.definePrim("/Materials/RedMetal", .material);
    try mat.setShaderConnection("outputs:surface.connect", "/Materials/RedMetal/PBR.outputs:surface");

    // Create shader child
    const shader = try stage.definePrim("/Materials/RedMetal/PBR", .shader);
    try shader.setShaderId("UsdPreviewSurface");
    try shader.setDiffuseColor(.{ 0.8, 0.2, 0.1 });
    try shader.setMetallic(0.9);
    try shader.setRoughness(0.3);
    try shader.setOpacity(1.0);
    try shader.setShaderOutput("outputs:surface");

    // Create mesh and bind material
    const mesh = try stage.definePrim("/World/Cube", .mesh);
    const points = [_][3]f32{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 } };
    const counts = [_]i32{3};
    const indices = [_]i32{ 0, 1, 2 };
    try mesh.setPoints(&points);
    try mesh.setFaceVertexCounts(&counts);
    try mesh.setFaceVertexIndices(&indices);
    try mesh.bindMaterial("/Materials/RedMetal");

    const out = "test_material.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "def Scope \"Materials\"");
    try expect(content, "def Material \"RedMetal\"");
    try expect(content, "def Shader \"PBR\"");
    try expect(content, "UsdPreviewSurface");
    try expect(content, "inputs:diffuseColor");
    try expect(content, "inputs:metallic");
    try expect(content, "inputs:roughness");
    try expect(content, "inputs:opacity");
    try expect(content, "outputs:surface");
    try expect(content, "rel material:binding = </Materials/RedMetal>");
}

test "skel root with nested skeleton" {
    const alloc = std.testing.allocator;

    var stage = try Stage.init(alloc, .{});
    defer stage.deinit();

    // SkelRoot container
    _ = try stage.definePrim("/Character", .skel_root);

    // Nested Skeleton
    const skel = try stage.definePrim("/Character/Skel", .skeleton);

    const joints = [_][]const u8{ "Root", "Root/Spine", "Root/Spine/Head" };
    const identity = [4][4]f64{
        .{ 1, 0, 0, 0 },
        .{ 0, 1, 0, 0 },
        .{ 0, 0, 1, 0 },
        .{ 0, 0, 0, 1 },
    };
    const transforms = [_][4][4]f64{ identity, identity, identity };

    try skel.setJoints(&joints);
    try skel.setBindTransforms(&transforms);
    try skel.setRestTransforms(&transforms);

    const out = "test_skelroot.usda";
    try stage.save(out);
    defer std.fs.cwd().deleteFile(out) catch {};

    const content = try readTestFile(alloc, out);
    defer alloc.free(content);

    try expect(content, "def SkelRoot \"Character\"");
    try expect(content, "def Skeleton \"Skel\"");
    try expect(content, "\"Root\"");
    try expect(content, "\"Root/Spine\"");
    try expect(content, "\"Root/Spine/Head\"");
    try expect(content, "bindTransforms");
    try expect(content, "restTransforms");
}

// ===========================================================================
// Test helpers
// ===========================================================================

fn readTestFile(alloc: std.mem.Allocator, path: []const u8) ![]u8 {
    const file = try std.fs.cwd().openFile(path, .{});
    defer file.close();
    return try file.readToEndAlloc(alloc, 1024 * 1024);
}

fn expect(content: []const u8, needle: []const u8) !void {
    if (std.mem.indexOf(u8, content, needle) == null) {
        std.debug.print("\n=== EXPECTED TO FIND ===\n{s}\n=== IN OUTPUT ===\n{s}\n========================\n", .{ needle, content });
        return error.TestExpectedEqual;
    }
}
