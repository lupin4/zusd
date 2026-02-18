# zusd

Native Zig implementation of OpenUSD with zero C++ dependencies.

Write USDA (ASCII) files with proper prim hierarchy, time sampling, and schema support. Built for robotics simulation pipelines, edge deployment, and anywhere the full Pixar SDK is too heavy.

## Status

**Phase 1 (USDA Writer)** — Complete

- UsdGeomMesh (points, faceVertexCounts, faceVertexIndices, normals, UVs)
- UsdGeomPoints (points, velocities, widths)
- UsdGeomBasisCurves (points, curveVertexCounts, type, basis, wrap)
- UsdGeomXform (xformOp:transform, static and time-sampled)
- UsdGeomPointInstancer (protoIndices, prototypes, orientations, scales)
- UsdSkel / UsdSkelRoot (joints, bindTransforms, restTransforms, nested skeleton)
- UsdShade (Material, Shader, UsdPreviewSurface, material binding)
- UsdPhysics (mass, collisionShape, rigidBody via apiSchemas)
- Custom metadata via customData dict
- Relationships (material binding, prototype targets)
- Prim hierarchy with auto-created intermediate Xform prims
- Time-sampled attributes

Phase 2 (USDA Reader) and Phase 3 (USDC Binary) are planned.

## Usage

```zig
const zusd = @import("zusd");

var stage = try zusd.Stage.init(allocator, .{
    .up_axis = .y,
    .meters_per_unit = 0.01,
    .default_prim = "World",
});
defer stage.deinit();

const mesh = try stage.definePrim("/World/Mesh", .mesh);
try mesh.setPoints(&vertices);
try mesh.setFaceVertexCounts(&counts);
try mesh.setFaceVertexIndices(&indices);
try mesh.setNormals(&normals, .face_varying);

try stage.save("output.usda");
```

### Time-sampled animation

```zig
const mesh = try stage.definePrim("/Animated", .mesh);
try mesh.setPointsSample(0, &frame0_verts);
try mesh.setPointsSample(1, &frame1_verts);
try mesh.setPointsSample(2, &frame2_verts);
```

### Skeleton

```zig
const skel = try stage.definePrim("/Skeleton", .skeleton);
try skel.setJoints(&.{ "Root", "Root/Spine", "Root/Spine/Head" });
try skel.setBindTransforms(&transforms);
try skel.setRestTransforms(&transforms);
```

### Physics

```zig
const body = try stage.definePrim("/Body", .mesh);
try body.setMass(1.5);
try body.applyCollision();
try body.applyRigidBody();
```

## Build

Requires **Zig 0.15.2**.

```sh
zig build test     # run tests
zig build example  # generate examples/hello_cube.usda
zig build          # build static library
```

### As a dependency

In your `build.zig.zon`:

```zig
.dependencies = .{
    .zusd = .{
        .url = "https://github.com/forKernels/zusd/archive/refs/heads/main.tar.gz",
        .hash = "...",
    },
},
```

In your `build.zig`:

```zig
const zusd_dep = b.dependency("zusd", .{ .target = target, .optimize = optimize });
my_module.addImport("zusd", zusd_dep.module("zusd"));
```

## Architecture

```
src/
  zusd.zig      # Public API + integration tests
  Stage.zig     # Stage (scene container, prim hierarchy)
  Prim.zig      # Prim with typed attribute setters
  types.zig     # Enums, Value union, Attribute, StageMetadata
  usda.zig      # USDA text serialization
```

## License

MIT — David Clabaugh / The Fantastic Planet
