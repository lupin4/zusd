// Prim.zig — USD prim with typed attribute setters
// Copyright (c) 2026 David Clabaugh — MIT License

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("types.zig");

const Value = types.Value;
const TimeSample = types.TimeSample;
const Attribute = types.Attribute;
const Interpolation = types.Interpolation;
const CustomDataEntry = types.CustomDataEntry;

const Self = @This();

// ---------------------------------------------------------------------------
// Fields
// ---------------------------------------------------------------------------

allocator: Allocator,
name: []const u8,
path: []const u8,
prim_type: types.PrimType,
children: std.ArrayListUnmanaged(*Self) = .empty,
attributes: std.ArrayListUnmanaged(Attribute) = .empty,
api_schemas: std.ArrayListUnmanaged([]const u8) = .empty,
custom_data: std.ArrayListUnmanaged(CustomDataEntry) = .empty,

// ---------------------------------------------------------------------------
// Lifecycle
// ---------------------------------------------------------------------------

pub fn init(allocator: Allocator, name: []const u8, path: []const u8, prim_type: types.PrimType) Self {
    return .{
        .allocator = allocator,
        .name = name,
        .path = path,
        .prim_type = prim_type,
    };
}

pub fn deinit(self: *Self) void {
    for (self.children.items) |child| {
        child.deinit();
        self.allocator.destroy(child);
    }
    self.children.deinit(self.allocator);

    for (self.attributes.items) |*attr| {
        self.freeAttribute(attr);
    }
    self.attributes.deinit(self.allocator);

    for (self.api_schemas.items) |schema| {
        self.allocator.free(schema);
    }
    self.api_schemas.deinit(self.allocator);

    for (self.custom_data.items) |*entry| {
        self.allocator.free(entry.key);
        self.freeValue(&entry.value);
    }
    self.custom_data.deinit(self.allocator);

    self.allocator.free(self.name);
    self.allocator.free(self.path);
}

// ---------------------------------------------------------------------------
// UsdGeomMesh
// ---------------------------------------------------------------------------

pub fn setPoints(self: *Self, pts: []const [3]f32) !void {
    try self.setStaticAttr("points", "point3f[]", .{ .float3_array = pts });
}

pub fn setPointsSample(self: *Self, time: f64, pts: []const [3]f32) !void {
    try self.addTimeSample("points", "point3f[]", time, .{ .float3_array = pts });
}

pub fn setFaceVertexCounts(self: *Self, counts: []const i32) !void {
    try self.setStaticAttr("faceVertexCounts", "int[]", .{ .int_array = counts });
}

pub fn setFaceVertexIndices(self: *Self, indices: []const i32) !void {
    try self.setStaticAttr("faceVertexIndices", "int[]", .{ .int_array = indices });
}

pub fn setNormals(self: *Self, normals: []const [3]f32, interp: Interpolation) !void {
    const attr = try self.findOrCreateAttr("normals", "normal3f[]");
    if (attr.value) |*old| self.freeValue(old);
    attr.value = try self.dupeValue(.{ .float3_array = normals });
    attr.interpolation = interp;
}

pub fn setUVs(self: *Self, uvs: []const [2]f32, interp: Interpolation) !void {
    const attr = try self.findOrCreateAttr("primvars:st", "texCoord2f[]");
    if (attr.value) |*old| self.freeValue(old);
    attr.value = try self.dupeValue(.{ .float2_array = uvs });
    attr.interpolation = interp;
}

// ---------------------------------------------------------------------------
// UsdGeomPoints
// ---------------------------------------------------------------------------

pub fn setWidths(self: *Self, widths: []const f32) !void {
    try self.setStaticAttr("widths", "float[]", .{ .float_array = widths });
}

pub fn setVelocities(self: *Self, vels: []const [3]f32) !void {
    try self.setStaticAttr("velocities", "vector3f[]", .{ .float3_array = vels });
}

pub fn setVelocitiesSample(self: *Self, time: f64, vels: []const [3]f32) !void {
    try self.addTimeSample("velocities", "vector3f[]", time, .{ .float3_array = vels });
}

// ---------------------------------------------------------------------------
// UsdGeomBasisCurves
// ---------------------------------------------------------------------------

pub fn setCurveVertexCounts(self: *Self, counts: []const i32) !void {
    try self.setStaticAttr("curveVertexCounts", "int[]", .{ .int_array = counts });
}

pub fn setCurveType(self: *Self, t: types.CurveType) !void {
    try self.setUniformToken("type", t.toToken());
}

pub fn setCurveBasis(self: *Self, b: types.CurveBasis) !void {
    try self.setUniformToken("basis", b.toToken());
}

pub fn setCurveWrap(self: *Self, w: types.CurveWrap) !void {
    try self.setUniformToken("wrap", w.toToken());
}

// ---------------------------------------------------------------------------
// UsdGeomXform
// ---------------------------------------------------------------------------

pub fn setTransform(self: *Self, mat: [4][4]f64) !void {
    try self.setStaticAttr("xformOp:transform", "matrix4d", .{ .matrix4d = mat });
    try self.ensureXformOpOrder();
}

pub fn setTransformSample(self: *Self, time: f64, mat: [4][4]f64) !void {
    try self.addTimeSample("xformOp:transform", "matrix4d", time, .{ .matrix4d = mat });
    try self.ensureXformOpOrder();
}

fn ensureXformOpOrder(self: *Self) !void {
    for (self.attributes.items) |attr| {
        if (std.mem.eql(u8, attr.name, "xformOpOrder")) return;
    }
    // Create xformOpOrder with a single token
    const token_slice = try self.allocator.alloc([]const u8, 1);
    token_slice[0] = try self.allocator.dupe(u8, "xformOp:transform");
    const attr = try self.findOrCreateAttr("xformOpOrder", "uniform token[]");
    attr.value = .{ .token_array = token_slice };
    attr.is_uniform = true;
}

// ---------------------------------------------------------------------------
// UsdSkel
// ---------------------------------------------------------------------------

pub fn setJoints(self: *Self, joints: []const []const u8) !void {
    const attr = try self.findOrCreateAttr("joints", "uniform token[]");
    if (attr.value) |*old| self.freeValue(old);
    attr.value = try self.dupeValue(.{ .token_array = joints });
    attr.is_uniform = true;
}

pub fn setBindTransforms(self: *Self, transforms: []const [4][4]f64) !void {
    const attr = try self.findOrCreateAttr("bindTransforms", "uniform matrix4d[]");
    if (attr.value) |*old| self.freeValue(old);
    attr.value = try self.dupeValue(.{ .matrix4d_array = transforms });
    attr.is_uniform = true;
}

pub fn setRestTransforms(self: *Self, transforms: []const [4][4]f64) !void {
    const attr = try self.findOrCreateAttr("restTransforms", "uniform matrix4d[]");
    if (attr.value) |*old| self.freeValue(old);
    attr.value = try self.dupeValue(.{ .matrix4d_array = transforms });
    attr.is_uniform = true;
}

// ---------------------------------------------------------------------------
// UsdPhysics
// ---------------------------------------------------------------------------

pub fn setMass(self: *Self, mass: f64) !void {
    try self.setStaticAttr("physics:mass", "float", .{ .float_val = mass });
    try self.addApiSchema("PhysicsMassAPI");
}

pub fn applyCollision(self: *Self) !void {
    try self.addApiSchema("PhysicsCollisionAPI");
}

pub fn applyRigidBody(self: *Self) !void {
    try self.addApiSchema("PhysicsRigidBodyAPI");
}

// ---------------------------------------------------------------------------
// Custom metadata & generic attributes
// ---------------------------------------------------------------------------

pub fn setCustomData(self: *Self, key: []const u8, value: Value) !void {
    // Check for existing key and replace
    for (self.custom_data.items) |*entry| {
        if (std.mem.eql(u8, entry.key, key)) {
            self.freeValue(&entry.value);
            entry.value = try self.dupeValue(value);
            return;
        }
    }
    try self.custom_data.append(self.allocator, .{
        .key = try self.allocator.dupe(u8, key),
        .value = try self.dupeValue(value),
    });
}

pub fn setAttribute(self: *Self, name: []const u8, type_name: []const u8, value: Value) !void {
    try self.setStaticAttr(name, type_name, value);
}

pub fn setAttributeSample(self: *Self, name: []const u8, type_name: []const u8, time: f64, value: Value) !void {
    try self.addTimeSample(name, type_name, time, value);
}

// ---------------------------------------------------------------------------
// Internal helpers
// ---------------------------------------------------------------------------

fn setStaticAttr(self: *Self, name: []const u8, type_name: []const u8, value: Value) !void {
    const attr = try self.findOrCreateAttr(name, type_name);
    if (attr.value) |*old| self.freeValue(old);
    attr.value = try self.dupeValue(value);
}

fn setUniformToken(self: *Self, name: []const u8, token: []const u8) !void {
    const attr = try self.findOrCreateAttr(name, "uniform token");
    if (attr.value) |*old| self.freeValue(old);
    attr.value = .{ .token = try self.allocator.dupe(u8, token) };
    attr.is_uniform = true;
}

fn addTimeSample(self: *Self, name: []const u8, type_name: []const u8, time: f64, value: Value) !void {
    const attr = try self.findOrCreateAttr(name, type_name);
    try attr.time_samples.append(self.allocator, .{
        .time = time,
        .value = try self.dupeValue(value),
    });
}

fn findOrCreateAttr(self: *Self, name: []const u8, type_name: []const u8) !*Attribute {
    for (self.attributes.items) |*attr| {
        if (std.mem.eql(u8, attr.name, name)) return attr;
    }
    try self.attributes.append(self.allocator, .{
        .name = try self.allocator.dupe(u8, name),
        .type_name = try self.allocator.dupe(u8, type_name),
    });
    return &self.attributes.items[self.attributes.items.len - 1];
}

fn addApiSchema(self: *Self, schema: []const u8) !void {
    for (self.api_schemas.items) |existing| {
        if (std.mem.eql(u8, existing, schema)) return;
    }
    try self.api_schemas.append(self.allocator, try self.allocator.dupe(u8, schema));
}

fn freeAttribute(self: *Self, attr: *Attribute) void {
    self.allocator.free(attr.name);
    self.allocator.free(attr.type_name);
    if (attr.value) |*v| self.freeValue(v);
    for (attr.time_samples.items) |*ts| {
        self.freeValue(&ts.value);
    }
    attr.time_samples.deinit(self.allocator);
}

fn dupeValue(self: *Self, val: Value) !Value {
    return switch (val) {
        .bool_val, .int_val, .float_val, .float2, .float3, .matrix4d => val,
        .int_array => |arr| .{ .int_array = try self.allocator.dupe(i32, arr) },
        .float_array => |arr| .{ .float_array = try self.allocator.dupe(f32, arr) },
        .float2_array => |arr| .{ .float2_array = try self.allocator.dupe([2]f32, arr) },
        .float3_array => |arr| .{ .float3_array = try self.allocator.dupe([3]f32, arr) },
        .token => |s| .{ .token = try self.allocator.dupe(u8, s) },
        .token_array => |arr| {
            const duped = try self.allocator.alloc([]const u8, arr.len);
            var i: usize = 0;
            errdefer {
                for (duped[0..i]) |s| self.allocator.free(s);
                self.allocator.free(duped);
            }
            while (i < arr.len) : (i += 1) {
                duped[i] = try self.allocator.dupe(u8, arr[i]);
            }
            return .{ .token_array = duped };
        },
        .matrix4d_array => |arr| .{ .matrix4d_array = try self.allocator.dupe([4][4]f64, arr) },
    };
}

fn freeValue(self: *Self, val: *Value) void {
    switch (val.*) {
        .bool_val, .int_val, .float_val, .float2, .float3, .matrix4d => {},
        .int_array => |arr| self.allocator.free(arr),
        .float_array => |arr| self.allocator.free(arr),
        .float2_array => |arr| self.allocator.free(arr),
        .float3_array => |arr| self.allocator.free(arr),
        .token => |s| self.allocator.free(s),
        .token_array => |arr| {
            for (arr) |s| self.allocator.free(s);
            self.allocator.free(arr);
        },
        .matrix4d_array => |arr| self.allocator.free(arr),
    }
}
