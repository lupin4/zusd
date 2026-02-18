// usda.zig — USDA (ASCII) serialization
// Copyright (c) 2026 David Clabaugh — MIT License

const std = @import("std");
const types = @import("types.zig");
const Prim = @import("Prim.zig");
const Stage = @import("Stage.zig");

const Value = types.Value;

// ---------------------------------------------------------------------------
// Public entry point
// ---------------------------------------------------------------------------

pub fn writeStage(stage: *const Stage, path: []const u8) !void {
    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(stage.allocator);

    const w = buf.writer(stage.allocator);

    try writeHeader(w, &stage.metadata);
    try w.writeAll("\n");

    for (stage.root_prims.items) |prim| {
        try writePrim(w, prim, 0);
        try w.writeAll("\n");
    }

    const file = try std.fs.cwd().createFile(path, .{});
    defer file.close();
    try file.writeAll(buf.items);
}

// ---------------------------------------------------------------------------
// Stage header
// ---------------------------------------------------------------------------

fn writeHeader(w: anytype, meta: *const types.StageMetadata) !void {
    try w.writeAll("#usda 1.0\n(\n");

    if (meta.default_prim) |dp| {
        try w.print("    defaultPrim = \"{s}\"\n", .{dp});
    }
    if (meta.doc) |d| {
        try w.print("    doc = \"\"\"{s}\"\"\"\n", .{d});
    }
    if (meta.meters_per_unit) |m| {
        try writeMetaFloat(w, "metersPerUnit", m);
    }
    if (meta.up_axis) |ua| {
        try w.print("    upAxis = \"{s}\"\n", .{ua.toToken()});
    }
    if (meta.start_time_code) |t| {
        try writeMetaFloat(w, "startTimeCode", t);
    }
    if (meta.end_time_code) |t| {
        try writeMetaFloat(w, "endTimeCode", t);
    }
    if (meta.time_codes_per_second) |t| {
        try writeMetaFloat(w, "timeCodesPerSecond", t);
    }

    try w.writeAll(")\n");
}

fn writeMetaFloat(w: anytype, key: []const u8, val: f64) !void {
    try w.print("    {s} = ", .{key});
    try writeFloat(w, val);
    try w.writeAll("\n");
}

// ---------------------------------------------------------------------------
// Prim serialization
// ---------------------------------------------------------------------------

fn writePrim(w: anytype, prim: *const Prim, depth: u32) !void {
    try writeIndent(w, depth);
    try w.print("def {s} \"{s}\"", .{ prim.prim_type.toSpecifier(), prim.name });

    // Prim metadata (api schemas, custom data)
    const has_schemas = prim.api_schemas.items.len > 0;
    const has_custom = prim.custom_data.items.len > 0;

    if (has_schemas or has_custom) {
        try w.writeAll("\n");
        try writeIndent(w, depth);
        try w.writeAll("(\n");

        if (has_schemas) {
            try writeIndent(w, depth + 1);
            try w.writeAll("prepend apiSchemas = [");
            for (prim.api_schemas.items, 0..) |schema, i| {
                if (i > 0) try w.writeAll(", ");
                try w.print("\"{s}\"", .{schema});
            }
            try w.writeAll("]\n");
        }

        if (has_custom) {
            try writeIndent(w, depth + 1);
            try w.writeAll("customData = {\n");
            for (prim.custom_data.items) |entry| {
                try writeIndent(w, depth + 2);
                try writeCustomDataEntry(w, &entry);
                try w.writeAll("\n");
            }
            try writeIndent(w, depth + 1);
            try w.writeAll("}\n");
        }

        try writeIndent(w, depth);
        try w.writeAll(")\n");
    } else {
        try w.writeAll("\n");
    }

    try writeIndent(w, depth);
    try w.writeAll("{\n");

    // Relationships
    for (prim.relationships.items) |*rel| {
        try writeRelationship(w, rel, depth + 1);
    }

    // Attributes
    for (prim.attributes.items) |*attr| {
        try writeAttribute(w, attr, depth + 1);
    }

    // Children
    for (prim.children.items) |child| {
        try w.writeAll("\n");
        try writePrim(w, child, depth + 1);
    }

    try writeIndent(w, depth);
    try w.writeAll("}\n");
}

// ---------------------------------------------------------------------------
// Attribute serialization
// ---------------------------------------------------------------------------

fn writeAttribute(w: anytype, attr: *const types.Attribute, depth: u32) !void {
    const has_samples = attr.time_samples.items.len > 0;

    if (has_samples) {
        // Time-sampled attribute
        try writeIndent(w, depth);
        try w.print("{s} {s}.timeSamples = {{\n", .{ attr.type_name, attr.name });

        for (attr.time_samples.items) |*ts| {
            try writeIndent(w, depth + 1);
            try writeTimeCode(w, ts.time);
            try w.writeAll(": ");
            try writeValue(w, &ts.value, depth + 1);
            try w.writeAll(",\n");
        }

        try writeIndent(w, depth);
        try w.writeAll("}\n");
    } else if (attr.value) |*val| {
        // Static attribute
        try writeIndent(w, depth);

        // The type_name may already contain "uniform" prefix
        if (attr.is_uniform and !std.mem.startsWith(u8, attr.type_name, "uniform")) {
            try w.print("uniform {s} {s} = ", .{ attr.type_name, attr.name });
        } else {
            try w.print("{s} {s} = ", .{ attr.type_name, attr.name });
        }

        try writeValue(w, val, depth);

        // Interpolation metadata written inline after value
        if (attr.interpolation) |interp| {
            try w.writeAll(" (\n");
            try writeIndent(w, depth + 1);
            try w.print("interpolation = \"{s}\"\n", .{interp.toToken()});
            try writeIndent(w, depth);
            try w.writeAll(")\n");
        } else {
            try w.writeAll("\n");
        }
    }
}

// ---------------------------------------------------------------------------
// Value formatting
// ---------------------------------------------------------------------------

fn writeValue(w: anytype, val: *const Value, depth: u32) !void {
    switch (val.*) {
        .bool_val => |v| try w.writeAll(if (v) "true" else "false"),
        .int_val => |v| try w.print("{d}", .{v}),
        .float_val => |v| try writeFloat(w, v),
        .float2 => |v| {
            try w.writeAll("(");
            try writeF32(w, v[0]);
            try w.writeAll(", ");
            try writeF32(w, v[1]);
            try w.writeAll(")");
        },
        .float3 => |v| {
            try w.writeAll("(");
            try writeF32(w, v[0]);
            try w.writeAll(", ");
            try writeF32(w, v[1]);
            try w.writeAll(", ");
            try writeF32(w, v[2]);
            try w.writeAll(")");
        },
        .float4 => |v| {
            try w.writeAll("(");
            try writeF32(w, v[0]);
            try w.writeAll(", ");
            try writeF32(w, v[1]);
            try w.writeAll(", ");
            try writeF32(w, v[2]);
            try w.writeAll(", ");
            try writeF32(w, v[3]);
            try w.writeAll(")");
        },
        .int_array => |arr| {
            try w.writeAll("[");
            for (arr, 0..) |v, i| {
                if (i > 0) try w.writeAll(", ");
                try w.print("{d}", .{v});
            }
            try w.writeAll("]");
        },
        .float_array => |arr| {
            try w.writeAll("[");
            for (arr, 0..) |v, i| {
                if (i > 0) try w.writeAll(", ");
                try writeF32(w, v);
            }
            try w.writeAll("]");
        },
        .float2_array => |arr| {
            try w.writeAll("[");
            for (arr, 0..) |v, i| {
                if (i > 0) try w.writeAll(", ");
                try w.writeAll("(");
                try writeF32(w, v[0]);
                try w.writeAll(", ");
                try writeF32(w, v[1]);
                try w.writeAll(")");
            }
            try w.writeAll("]");
        },
        .float3_array => |arr| {
            try w.writeAll("[");
            for (arr, 0..) |v, i| {
                if (i > 0) try w.writeAll(", ");
                try w.writeAll("(");
                try writeF32(w, v[0]);
                try w.writeAll(", ");
                try writeF32(w, v[1]);
                try w.writeAll(", ");
                try writeF32(w, v[2]);
                try w.writeAll(")");
            }
            try w.writeAll("]");
        },
        .float4_array => |arr| {
            try w.writeAll("[");
            for (arr, 0..) |v, i| {
                if (i > 0) try w.writeAll(", ");
                try w.writeAll("(");
                try writeF32(w, v[0]);
                try w.writeAll(", ");
                try writeF32(w, v[1]);
                try w.writeAll(", ");
                try writeF32(w, v[2]);
                try w.writeAll(", ");
                try writeF32(w, v[3]);
                try w.writeAll(")");
            }
            try w.writeAll("]");
        },
        .token => |s| try w.print("\"{s}\"", .{s}),
        .token_array => |arr| {
            try w.writeAll("[");
            for (arr, 0..) |s, i| {
                if (i > 0) try w.writeAll(", ");
                try w.print("\"{s}\"", .{s});
            }
            try w.writeAll("]");
        },
        .matrix4d => |m| try writeMatrix(w, &m),
        .matrix4d_array => |arr| {
            try w.writeAll("[\n");
            for (arr, 0..) |*m, i| {
                try writeIndent(w, depth + 1);
                try writeMatrix(w, m);
                if (i < arr.len - 1) try w.writeAll(",");
                try w.writeAll("\n");
            }
            try writeIndent(w, depth);
            try w.writeAll("]");
        },
    }
}

fn writeMatrix(w: anytype, m: *const [4][4]f64) !void {
    try w.writeAll("( ");
    for (m, 0..) |*row, ri| {
        if (ri > 0) try w.writeAll(", ");
        try w.writeAll("(");
        for (row, 0..) |val, ci| {
            if (ci > 0) try w.writeAll(", ");
            try writeFloat(w, val);
        }
        try w.writeAll(")");
    }
    try w.writeAll(" )");
}

fn writeFloat(w: anytype, val: f64) !void {
    if (std.math.isNan(val)) {
        try w.writeAll("nan");
    } else if (std.math.isInf(val)) {
        try w.writeAll(if (val < 0) "-inf" else "inf");
    } else if (val == @floor(val) and @abs(val) < 1e18) {
        try w.print("{d}", .{@as(i64, @intFromFloat(val))});
    } else {
        try w.print("{d}", .{val});
    }
}

fn writeF32(w: anytype, val: f32) !void {
    if (std.math.isNan(val)) {
        try w.writeAll("nan");
    } else if (std.math.isInf(val)) {
        try w.writeAll(if (val < 0) "-inf" else "inf");
    } else if (val == @floor(val) and @abs(val) < 1e7) {
        try w.print("{d}", .{@as(i32, @intFromFloat(val))});
    } else {
        try w.print("{d}", .{val});
    }
}

fn writeTimeCode(w: anytype, time: f64) !void {
    try writeFloat(w, time);
}

// ---------------------------------------------------------------------------
// Relationship serialization
// ---------------------------------------------------------------------------

fn writeRelationship(w: anytype, rel: *const types.Relationship, depth: u32) !void {
    try writeIndent(w, depth);
    if (rel.target) |target| {
        try w.print("rel {s} = <{s}>\n", .{ rel.name, target });
    } else if (rel.targets.items.len > 0) {
        try w.print("rel {s} = [", .{rel.name});
        for (rel.targets.items, 0..) |target, i| {
            if (i > 0) try w.writeAll(", ");
            try w.print("<{s}>", .{target});
        }
        try w.writeAll("]\n");
    }
}

// ---------------------------------------------------------------------------
// Custom data
// ---------------------------------------------------------------------------

fn writeCustomDataEntry(w: anytype, entry: *const types.CustomDataEntry) !void {
    const type_str = switch (entry.value) {
        .bool_val => "bool",
        .int_val => "int",
        .float_val => "double",
        .token => "string",
        else => "string",
    };

    try w.print("{s} {s} = ", .{ type_str, entry.key });

    switch (entry.value) {
        .token => |s| try w.print("\"{s}\"", .{s}),
        else => try writeValue(w, &entry.value, 0),
    }
}

// ---------------------------------------------------------------------------
// Indentation
// ---------------------------------------------------------------------------

fn writeIndent(w: anytype, depth: u32) !void {
    for (0..depth) |_| {
        try w.writeAll("    ");
    }
}
