// types.zig — Core type definitions for zusd
// Copyright (c) 2026 David Clabaugh — MIT License

const std = @import("std");

// ---------------------------------------------------------------------------
// Enums
// ---------------------------------------------------------------------------

pub const UpAxis = enum {
    x,
    y,
    z,

    pub fn toToken(self: UpAxis) []const u8 {
        return switch (self) {
            .x => "X",
            .y => "Y",
            .z => "Z",
        };
    }
};

pub const PrimType = enum {
    scope,
    xform,
    mesh,
    points,
    basis_curves,
    skeleton,
    skel_root,
    point_instancer,
    material,
    shader,

    pub fn toSpecifier(self: PrimType) []const u8 {
        return switch (self) {
            .scope => "Scope",
            .xform => "Xform",
            .mesh => "Mesh",
            .points => "Points",
            .basis_curves => "BasisCurves",
            .skeleton => "Skeleton",
            .skel_root => "SkelRoot",
            .point_instancer => "PointInstancer",
            .material => "Material",
            .shader => "Shader",
        };
    }
};

pub const Interpolation = enum {
    constant,
    uniform,
    varying,
    vertex,
    face_varying,

    pub fn toToken(self: Interpolation) []const u8 {
        return switch (self) {
            .constant => "constant",
            .uniform => "uniform",
            .varying => "varying",
            .vertex => "vertex",
            .face_varying => "faceVarying",
        };
    }
};

pub const CurveType = enum {
    linear,
    cubic,

    pub fn toToken(self: CurveType) []const u8 {
        return switch (self) {
            .linear => "linear",
            .cubic => "cubic",
        };
    }
};

pub const CurveBasis = enum {
    bezier,
    bspline,
    catmull_rom,

    pub fn toToken(self: CurveBasis) []const u8 {
        return switch (self) {
            .bezier => "bezier",
            .bspline => "bspline",
            .catmull_rom => "catmullRom",
        };
    }
};

pub const CurveWrap = enum {
    nonperiodic,
    periodic,
    pinned,

    pub fn toToken(self: CurveWrap) []const u8 {
        return switch (self) {
            .nonperiodic => "nonperiodic",
            .periodic => "periodic",
            .pinned => "pinned",
        };
    }
};

// ---------------------------------------------------------------------------
// Value — tagged union for all USD attribute value types
// ---------------------------------------------------------------------------

pub const Value = union(enum) {
    bool_val: bool,
    int_val: i32,
    float_val: f64,
    float2: [2]f32,
    float3: [3]f32,
    float4: [4]f32,
    int_array: []const i32,
    float_array: []const f32,
    float2_array: []const [2]f32,
    float3_array: []const [3]f32,
    float4_array: []const [4]f32,
    token: []const u8,
    token_array: []const []const u8,
    matrix4d: [4][4]f64,
    matrix4d_array: []const [4][4]f64,
};

// ---------------------------------------------------------------------------
// Attribute storage
// ---------------------------------------------------------------------------

pub const TimeSample = struct {
    time: f64,
    value: Value,
};

pub const Attribute = struct {
    name: []const u8,
    type_name: []const u8,
    value: ?Value = null,
    time_samples: std.ArrayListUnmanaged(TimeSample) = .empty,
    interpolation: ?Interpolation = null,
    is_uniform: bool = false,
};

pub const CustomDataEntry = struct {
    key: []const u8,
    value: Value,
};

pub const Relationship = struct {
    name: []const u8,
    target: ?[]const u8 = null,
    targets: std.ArrayListUnmanaged([]const u8) = .empty,
};

// ---------------------------------------------------------------------------
// Stage metadata
// ---------------------------------------------------------------------------

pub const StageMetadata = struct {
    up_axis: ?UpAxis = .y,
    meters_per_unit: ?f64 = null,
    default_prim: ?[]const u8 = null,
    start_time_code: ?f64 = null,
    end_time_code: ?f64 = null,
    time_codes_per_second: ?f64 = null,
    doc: ?[]const u8 = null,
};
