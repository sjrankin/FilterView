# Plan: BumpCamG's functionality as a 3D filter category in FilterView

Written December 13, 2026. Nothing in this plan is implemented yet.

BumpCamG draws a camera feed or a still image as a grid of lit 3D shapes, each colored and raised by one grid cell of the source. This plan adds that to FilterView as a **3D** category, with two ways to build it:

- **Route A:** no Godot. A native Metal renderer written in Swift.
- **Route B:** with Godot. BumpCamG's Godot project embedded in FilterView.

The choice is made once, at implementation time. It is not a user setting.

**Decided December 13, 2026: Route A (native Metal).** Route B stays below for the record.

## 1. What has to be present

Taken from BumpCamG's scripts and shaders as they are on disk, including the uncommitted "Colorfulness" height mode.

"Have" means FilterView already does it. "New" means it has to be built.

### Input and output

| BumpCamG | FilterView today | Work |
|---|---|---|
| Camera input | Default camera only | New: camera picker listing every camera |
| Camera permission message and retry | Asks for permission; a failure is only printed to the console | New: show the message and allow a retry |
| Mirror camera (camera only) | None | New |
| Flip vertical | None | New |
| Image input, drag and drop | Have | None |
| EXIF orientation, HEIC, 4096-pixel limit | Have | None |
| Demo pattern input | Built-in picture only | New: generate the same 320 x 180 gradient and disc |
| Reopen the last image and input kind | Starts on the built-in picture | New: save a security-scoped bookmark and the input kind |
| Save the 3D view as PNG or JPEG (quality 0.92) | PNG | New: JPEG choice |

### Shapes and color

| Setting | Values | Default |
|---|---|---|
| Shape | Blocks, Spheres, Cones, Floating Cones, Pyramids, Domed Pyramids, Cylinders, Domed Cylinders, Pointed Cylinders, Rings, Squares, Extruded Circles, Triangles, Diamonds, Hexagons, Stars, Hue Pointers, Wireframe, Filled Wireframe | Blocks |
| Columns | 16, 32, 48, 64, 96, 128, 192 (rows follow the source's aspect ratio) | 64 |
| Shape size | 0.2 to 1.2 | 0.95 |
| Height from | None, Brightness, Red, Green, Blue, Saturation, Colorfulness, Hue | Brightness |
| Invert height | On, off | Off |
| Height | 0 to 6 | 2 |
| Color mode | Color, Grayscale, Posterized | Color |
| Levels | 2 to 16 | 4 |
| Background | Color | Black |

Brightness here is 0.299 R + 0.587 G + 0.114 B. FilterView's other filters use Rec. 709 weights. Keep BumpCamG's so the output matches.

### Lighting

| Setting | Values | Default |
|---|---|---|
| Material | Matte (metallic 0, roughness 0.95), Satin (0, 0.55), Glossy (0, 0.15), Metallic (0.9, 0.3), Custom | Satin |
| Metallic | 0 to 1 | 0 |
| Roughness | 0.05 to 1 | 0.55 |
| Light | 0 to 3 | 1 |
| Shadows | On, off | On |

Choosing a material moves both sliders. Moving a slider changes the material name to the matching preset, or Custom.

### View and app behavior

| BumpCamG | Work in FilterView |
|---|---|
| Drag to rotate; Command-drag, right drag or middle drag to move; wheel or pinch to zoom; trackpad scroll to pan | New in the 3D viewport. It replaces the 2D zoom container for 3D filters |
| Double-click, or Reset View, glides back in 0.75 s | New |
| Refit on window or source size change, unless the user has moved the view | New |
| Tour: a 240 s low flight that visits every part of a 4 x 3 split, clears the tallest shapes, and stops on any input | New |
| Frames-per-second readout | New (FilterView has a frame-rate limit, not a readout) |
| Minimize the controls | New: hide and show the control stack |
| Settings remembered between launches | Have, through `FilterOptionStore` |
| Launch options `--image`, `--shape`, `--height`, `--invert-height`, `--columns`, `--mode`, `--orbit`, `--shot`, `--shot-ui`, `--delay` | New, macOS only. The App Sandbox limits `--image` and `--shot` to paths the app may access |

BumpCamG's "not yet ported" list (compound shapes, saving videos, per-shape dialogs, particles, image metadata) is out of scope. FilterView's recording gives video saving at no extra cost.

## 2. Design shared by both routes

### The category

- Add `ImageFilterTypes.ThreeD` and put it in `ListOrder`.
- Add a top-level **3D** group to `FilterTree.json`.
- Register one filter, **3D Grid**, with Shape as a parameter. Fifteen separate filters would repeat the same parameter list 15 times and lose settings when the shape changes.
- Use `EnabledWhen` for Levels (Posterized only) and Shape size (not for the two wireframes).

### Still filter and interactive view

FilterView's filters turn one `CGImage` into another. A 3D scene also needs a view the user can move. So there are two entry points over one renderer:

1. **The filter** renders the scene offscreen from a given camera pose and returns a `CGImage`. This is what makes pipelines, split regions, batch mode, video, recording, and export work.
2. **The viewport** is a live view shown in `ImagePane` when a 3D filter is selected. Moving it writes the pose (yaw, pitch, distance, target) back into the filter's options, so Save produces what is on screen.

Decisions built into this:

- Output has the source's aspect ratio and, by default, its pixel size.
- In a split region or batch, each image is rendered with the saved pose. There is no tour there.
- In a pipeline, a 3D stage outputs a flat picture. Later stages see only that picture.
- On iOS, use drag to rotate, two-finger drag to move, pinch to zoom, and double-tap to reset. BumpCamG runs only on macOS, so this is new behavior to approve.

## 3. Route A: without Godot (native Metal)

### Why Metal

SceneKit is deprecated. RealityKit could draw this, but the per-cell height, the bar stretching, and the wireframes would all need custom materials and mesh instancing, with less control over offscreen rendering. BumpCamG's look lives in about 200 lines of shader code that translates almost line for line into Metal, and FilterView already runs Metal kernels.

### Translation

| BumpCamG | Swift and Metal |
|---|---|
| `pixellate.gdshader` in a SubViewport | Compute kernel that averages the source to one pixel per cell (same 6 x 6 taps and mip level) |
| `bumps.gdshader` on a MultiMesh | Instanced draw; the vertex function reads its cell from the reduced texture |
| `wireframe.gdshader`, `filled_wireframe.gdshader` | Line and triangle pipelines with the same neighbor-offset vertices |
| `height.gdshaderinc` | Shared Metal header |
| `shape_library.gd` | Vertex buffers generated in Swift (box, sphere, cone, pyramid, cylinder, prisms) |
| Godot's material and lights | GGX metallic/roughness lighting, one directional light at (-25, 18, 0) degrees, ambient 0.45 |
| Godot shadows | Shadow map pass |
| 2x MSAA, 40 degree field of view | Same |
| `orbit_camera.gd`, `height_field.gd` | Plain Swift types with unit tests |
| Camera YCbCr handling | Not needed; FilterView's camera already delivers `CGImage` frames |

### Phases

Each phase ends with something runnable.

1. **Still render.** Category, filter, cell reduction, Blocks, fixed camera. Exit: the filter works in the main view and a pipeline.
2. **All shapes and color.** The other 14 shapes, height modes, color modes, background. Exit: each matches a BumpCamG screenshot made with `--shot`.
3. **Lighting.** Materials, light, shadows.
4. **Viewport.** Orbit, pan, zoom, reset, refit, pose saved to options, iOS gestures.
5. **Tour.** Port the route planner and height field.
6. **App gaps.** Camera picker, mirror, flip, demo pattern, JPEG save, FPS readout, hide controls, launch options.
7. **Video.** Keep the reduced texture and draw on the GPU without a `CGImage` round trip in the live view; only recording reads frames back.

### Risks

- Lighting and shadows will look close to Godot's, not identical.
- The tour code is the largest piece of logic to port. Seed its random generator in tests.
- At 192 columns on a tall image there are tens of thousands of shapes. Measure spheres on an older iPhone early.

## 4. Route B: with Godot

### How Godot gets inside

| Option | Verdict |
|---|---|
| **B1. LibGodot through SwiftGodotKit** (Godot as a library with a SwiftUI view) | The only workable choice |
| B2. Export BumpCamG as a helper app and talk to it from FilterView | Rejected: no iOS, awkward under the App Sandbox, and a second window instead of a FilterView view |

SwiftGodotKit is a third-party MIT package, so adding it needs your approval.

What its public pages say (read December 13, 2026; none of it tried here):

- SwiftUI use is `GodotApp(packFile:)` with `GodotAppView()`.
- There can be only one Godot app, and one engine instance, per process.
- Its 4.7 engine builds are release candidates, not stable releases. Godot installed here is 4.7.2.
- On macOS, the template library usually offers only the `macos` and `headless` display drivers. Drawing inside a SwiftUI view may need a custom library build.
- It requires Swift 6.3 or later.
- The App Sandbox is not mentioned, and reports on iOS Simulator support conflict.

### Phase 0: prove it before building on it

A throwaway app, outside FilterView, that must show all of these:

1. A Godot scene drawn inside a SwiftUI view on macOS, with the App Sandbox on.
2. The same on a physical iPhone.
3. Swift sends an image and settings; Godot sends back a rendered image at a chosen size.
4. Mouse and touch input reach the camera.
5. The view can be removed and shown again without restarting the engine.
6. App size and launch time are measured and acceptable.

Also record whether the simulator works. If any of 1 to 5 fails, use Route A.

### Project layout

- `Godot/`: a copy of BumpCamG trimmed to the renderer.
- A script in `Scripts/` exports it to `BumpCam3D.pck`, which is bundled with the app.
- Decide whether BumpCamG stays a separate app. If it does, the two copies will drift unless the renderer becomes a shared submodule.

### What happens to BumpCamG's code

| Keep | Change | Remove (FilterView does it) |
|---|---|---|
| `shaders/*`, `shape_library.gd`, `height_field.gd`, `surface_materials.gd` | `grid_view.gd` (source comes from Swift), `orbit_camera.gd` (input forwarded, pose reported), `main.gd` (becomes the bridge) | `control_panel.gd`, `image_loader.gd`, `fps_label.gd`, dialogs, camera handling, settings file |

### Bridge

A small Swift actor owns the single engine instance. Calls: set source, set settings, set pose, start or stop tour, render to image. Signals back: pose changed, tour ended, frame rate.

Because there is one instance, pipeline stages, split regions, batch images, and the live view take turns. The actor has to queue them and restore the viewport's state after each offscreen render.

### Phases

0. Proof (above).
1. Godot project, export script, bridge, still render through the filter.
2. All settings from `FilterTree.json` sent to Godot.
3. Viewport in `ImagePane`, input, pose saving, tour.
4. App gaps (same list as Route A, phase 6).
5. Live video. Measure the cost of copying each camera frame into Godot.

### Risks

- The embedding layer is young and changes between Godot releases.
- One engine instance limits how 3D stages can run at the same time.
- Reading frames back for video, recording, and pipelines may be slow.
- Unit tests cannot easily cover the Godot side.

## 5. Comparison

| | A: Metal | B: Godot |
|---|---|---|
| Reuses BumpCamG code | Ports it | Runs most of it |
| Matches BumpCamG's look | Close | Exact |
| Third-party dependency | None | SwiftGodotKit and an engine binary |
| App size | Barely changes | Much larger (not measured) |
| Pipelines, batch, split, video | Natural fit | Serialized through one instance |
| iOS | Straightforward | Unproven here |
| Testable in Swift | Yes | Mostly no |
| Main risk | Porting effort | Embedding may not work as needed |

Route B saves porting about 1,500 lines of scripts and shaders, but replaces that with embedding, bridging, and export work whose outcome is uncertain. Route A is predictable and fits how FilterView already processes images. Choose B if you expect to keep developing the 3D side in Godot, such as adding particles or compound shapes there.

## 6. Testing (both routes)

- Settings parsing and defaults, material preset matching, demo pattern pixels.
- Cell reduction and each height and color mode on tiny known images.
- Route A: camera math, height field, and tour route (stays in bounds, visits all 12 regions, never dips below clearance).
- Every registered 3D filter appears in the tree and returns an image of the expected size.
- Side-by-side comparison with BumpCamG `--shot` output for each shape.
- Manual: gestures on macOS and a physical iPhone, live video, recording.

## 7. Decisions needed before coding

Settled: Route A, so SwiftGodotKit is not needed.

Still open. Until you say otherwise, implementation follows the assumption noted on each.

1. One **3D Grid** filter with a Shape control, or one tree entry per shape. Assumed: one filter.
2. Whether the general additions (camera picker, mirror, flip, JPEG save, FPS readout, hide controls) apply to all filters or only 3D ones. Assumed: all filters.
3. Whether the launch options are still wanted. Assumed: yes, on macOS.
4. Whether BumpCamG continues as its own app. Assumed: yes, and FilterView does not change it.
5. Whether 3D is needed on iOS in the first release. Assumed: yes.

## Sources

- [SwiftGodotKit](https://github.com/migueldeicaza/SwiftGodotKit) and its [releases](https://github.com/migueldeicaza/SwiftGodotKit/releases)
- [migeran/libgodot](https://github.com/migeran/libgodot)
