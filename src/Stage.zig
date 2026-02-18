// Stage.zig — USD stage (top-level scene container)
// Copyright (c) 2026 David Clabaugh — MIT License

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("types.zig");
const Prim = @import("Prim.zig");
const usda = @import("usda.zig");

const Self = @This();

// ---------------------------------------------------------------------------
// Fields
// ---------------------------------------------------------------------------

allocator: Allocator,
metadata: types.StageMetadata,
root_prims: std.ArrayListUnmanaged(*Prim),
prim_map: std.StringHashMapUnmanaged(*Prim),

// ---------------------------------------------------------------------------
// Lifecycle
// ---------------------------------------------------------------------------

pub fn init(allocator: Allocator, metadata: types.StageMetadata) !Self {
    return .{
        .allocator = allocator,
        .metadata = .{
            .up_axis = metadata.up_axis,
            .meters_per_unit = metadata.meters_per_unit,
            .default_prim = if (metadata.default_prim) |dp| try allocator.dupe(u8, dp) else null,
            .doc = if (metadata.doc) |d| try allocator.dupe(u8, d) else null,
            .start_time_code = metadata.start_time_code,
            .end_time_code = metadata.end_time_code,
            .time_codes_per_second = metadata.time_codes_per_second,
        },
        .root_prims = .empty,
        .prim_map = .empty,
    };
}

pub fn deinit(self: *Self) void {
    self.prim_map.deinit(self.allocator);

    for (self.root_prims.items) |prim| {
        prim.deinit();
        self.allocator.destroy(prim);
    }
    self.root_prims.deinit(self.allocator);

    if (self.metadata.default_prim) |dp| self.allocator.free(dp);
    if (self.metadata.doc) |d| self.allocator.free(d);
}

// ---------------------------------------------------------------------------
// Prim creation
// ---------------------------------------------------------------------------

/// Define a prim at the given SDF path. Intermediate prims are auto-created
/// as Xform. If the path already exists, updates its type and returns it.
pub fn definePrim(self: *Self, path: []const u8, prim_type: types.PrimType) !*Prim {
    if (path.len < 2 or path[0] != '/') return error.InvalidPath;

    // Fast path: already exists
    if (self.prim_map.get(path)) |existing| {
        existing.prim_type = prim_type;
        return existing;
    }

    // Parse path components: "/World/Mesh" -> ["World", "Mesh"]
    var components: [64][]const u8 = undefined;
    var count: usize = 0;
    var iter = std.mem.splitScalar(u8, path[1..], '/');
    while (iter.next()) |comp| {
        if (comp.len == 0) continue;
        if (count >= 64) return error.PathTooDeep;
        components[count] = comp;
        count += 1;
    }
    if (count == 0) return error.InvalidPath;

    // Walk/create the hierarchy
    var current_parent: ?*Prim = null;
    var path_buf = std.ArrayListUnmanaged(u8){};
    defer path_buf.deinit(self.allocator);

    for (components[0..count], 0..) |comp, i| {
        try path_buf.appendSlice(self.allocator, "/");
        try path_buf.appendSlice(self.allocator, comp);

        if (self.prim_map.get(path_buf.items)) |existing| {
            if (i == count - 1) {
                existing.prim_type = prim_type;
                return existing;
            }
            current_parent = existing;
        } else {
            const is_leaf = (i == count - 1);
            const pt = if (is_leaf) prim_type else .xform;

            const prim = try self.allocator.create(Prim);
            prim.* = Prim.init(
                self.allocator,
                try self.allocator.dupe(u8, comp),
                try self.allocator.dupe(u8, path_buf.items),
                pt,
            );

            if (current_parent) |parent| {
                try parent.children.append(self.allocator, prim);
            } else {
                try self.root_prims.append(self.allocator, prim);
            }

            try self.prim_map.put(self.allocator, prim.path, prim);
            current_parent = prim;

            if (is_leaf) return prim;
        }
    }

    unreachable;
}

// ---------------------------------------------------------------------------
// Serialization
// ---------------------------------------------------------------------------

/// Write the stage as a USDA (ASCII) file.
pub fn save(self: *const Self, path: []const u8) !void {
    try usda.writeStage(self, path);
}
