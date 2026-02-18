const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Public module for downstream consumers
    const zusd_mod = b.addModule("zusd", .{
        .root_source_file = b.path("src/zusd.zig"),
        .target = target,
        .optimize = optimize,
    });

    // Static library
    const lib = b.addLibrary(.{
        .name = "zusd",
        .root_module = zusd_mod,
    });
    b.installArtifact(lib);

    // Tests
    const test_mod = b.createModule(.{
        .root_source_file = b.path("src/zusd.zig"),
        .target = target,
        .optimize = optimize,
    });
    const tests = b.addTest(.{
        .root_module = test_mod,
    });
    const run_tests = b.addRunArtifact(tests);

    const test_step = b.step("test", "Run zusd tests");
    test_step.dependOn(&run_tests.step);

    // Example: hello_cube
    const example_mod = b.createModule(.{
        .root_source_file = b.path("examples/hello_cube.zig"),
        .target = target,
        .optimize = optimize,
    });
    example_mod.addImport("zusd", zusd_mod);
    const example = b.addExecutable(.{
        .name = "hello_cube",
        .root_module = example_mod,
    });
    b.installArtifact(example);

    const run_example = b.addRunArtifact(example);
    run_example.setCwd(b.path("."));
    const example_step = b.step("example", "Run hello_cube example");
    example_step.dependOn(&run_example.step);
}
