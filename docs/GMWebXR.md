# GMWebXR API reference (1.0.0)

WebXR (immersive VR, immersive AR, inline) for GameMaker **HTML5** games. All functions are `webxr_*` GML script
functions in `scripts/GMWebXR_API`. On every other target they return `WEBXR_ERROR_NOT_SUPPORTED`, `false`, `0`, `""`
or `[]`, and every callback still runs once on the next frame with `success: 0`, so a game can call them anywhere.

## Conventions

- **World space is WebXR's**: meters, +X right, +Y up, **-Z forward**, right-handed. The origin is the reference
  space's (the floor under the player's start position for `local-floor`).
- **Matrices** are GameMaker arrays of 16 (column-major, the same layout as `matrix_build`, `matrix_set`,
  `camera_set_view_mat`). **Positions** are `[x, y, z]`, **orientations** quaternions `[x, y, z, w]`.
- **Pose functions return `[]`** when there is no pose this frame (tracking lost, no session); matrix functions
  return the identity instead. Check `array_length(...) > 0` or the matching `*_is_tracked`.
- **Callbacks** get one struct. They run at the start of the next frame (before Begin Step), on the game thread,
  exactly once. Bind them to a struct or an instance that will still exist: `method(id, fn)`, `method({...}, fn)`.
- **Results**: functions that act return `WEBXR_OK` (0) or a negative code; `webxr_last_error()` has the text.

| Code | Value | Meaning |
|---|---|---|
| `WEBXR_OK` | 0 | done |
| `WEBXR_ERROR_NOT_SUPPORTED` | -1 | not HTML5, no WebXR, or the device lacks the feature |
| `WEBXR_ERROR_NO_SESSION` | -2 | needs a running session |
| `WEBXR_ERROR_BUSY` | -3 | a session is already running or being requested |
| `WEBXR_ERROR_INVALID_ARGUMENT` | -4 | bad mode, option or value |
| `WEBXR_ERROR_INVALID_HANDLE` | -5 | unknown input, hit test or anchor |
| `WEBXR_ERROR_NOT_IN_FRAME` | -6 | needs the current XR frame (call it from an event while the session runs) |
| `WEBXR_ERROR_FAILED` | -7 | the browser refused; see `webxr_last_error()` |

## Availability

| Function | Returns |
|---|---|
| `webxr_get_version()` | `"1.0.0"` |
| `webxr_last_error()` | text of the last error |
| `webxr_is_available()` | the browser has `navigator.xr` on a secure page (https or localhost) |
| `webxr_is_secure_context()` | `false` on plain http from another machine (WebXR is then hidden) |
| `webxr_is_session_supported(mode, cb)` | `cb({success, mode, supported, error})` |

Modes: `WEBXR_MODE_VR` (`"immersive-vr"`), `WEBXR_MODE_AR` (`"immersive-ar"`), `WEBXR_MODE_INLINE` (`"inline"`).

## Sessions

### `webxr_session_request(mode, [options], [callback])`

Browsers only start an immersive session **right after a user gesture**: call it in the step of a click, tap or key
press (a mouse *released* check is the safest: the browser counts the release as the gesture). Returns `WEBXR_OK`,
or `WEBXR_ERROR_BUSY` / `WEBXR_ERROR_INVALID_ARGUMENT` / `WEBXR_ERROR_NOT_SUPPORTED`. The callback gets:

```
{ success, error, mode, reference_space, framebuffer_width, framebuffer_height, framebuffer_is_canvas,
  blend_mode, interaction_mode, frame_rate, features }
```

Options (all optional):

| Option | Default | |
|---|---|---|
| `reference_space` | `"local-floor"` | tried first |
| `reference_space_fallback` | `["local-floor", "local", "viewer"]` | tried in order when the first is refused |
| `required_features` | `[]` | e.g. `["hit-test"]`: the session fails without them |
| `optional_features` | `[]` | e.g. `"hand-tracking"`, `"anchors"`, `"bounded-floor"`; reference spaces are added for you |
| `manage_rendering` | `true` | see *Rendering*; `false` for inline sessions |
| `use_application_surface` | `false` | `true` keeps the application surface (one extra copy per frame) |
| `uncap_game_speed` | `true` | `game_set_speed(1000)`: the headset paces the game |
| `framebuffer_scale` | `0` | browser default (1); lower is faster, higher is sharper |
| `antialias` / `depth_buffer` / `stencil_buffer` | `true` / `true` / `false` | of the XR framebuffer |
| `depth_near` / `depth_far` | `0.05` / `1000` | meters, used by the projection matrices |
| `frame_rate` | `0` | ask for a refresh rate (one of the supported ones) |
| `clear_colour` | VR: none, AR: `[0,0,0,0]` | `[r, g, b, a]` 0-1, see `webxr_set_clear` |

### Session state

| Function | |
|---|---|
| `webxr_session_end()` | `WEBXR_OK` or `WEBXR_ERROR_NO_SESSION`; the `"end"` event follows |
| `webxr_session_is_active()` / `webxr_session_is_requesting()` | |
| `webxr_session_get_mode()` | `""` without a session |
| `webxr_session_get_visibility()` | `"visible"`, `"visible-blurred"` (a system menu is open: pause input), `"hidden"` |
| `webxr_session_get_blend_mode()` | `"opaque"` (VR), `"alpha-blend"` (passthrough AR), `"additive"` (see-through AR) |
| `webxr_session_get_interaction_mode()` | `"world-space"` (headsets) or `"screen-space"` (AR on a phone) |
| `webxr_session_get_frame_rate()` / `webxr_session_get_supported_frame_rates()` | |
| `webxr_session_set_frame_rate(rate, [cb])` | `cb({success, error, frame_rate})` |
| `webxr_session_get_features()` / `webxr_session_has_feature(name)` | what the browser granted |
| `webxr_framebuffer_get_width()` / `webxr_framebuffer_get_height()` | the XR framebuffer (all eyes side by side) |

### Events: `webxr_set_event_callback(callback)`

One callback for the session's events (`undefined` stops them). Field `type`:

| type | fields |
|---|---|
| `"select"`, `"selectstart"`, `"selectend"` | `input`, `input_id`, `handedness`, `target_ray_mode` (trigger, pinch, screen tap) |
| `"squeeze"`, `"squeezestart"`, `"squeezeend"` | same (grip button) |
| `"inputsourceschange"` | `added`, `removed`, `count` |
| `"visibilitychange"` | `visibility` |
| `"frameratechange"` | `frame_rate` |
| `"reset"` | the reference space was re-centred by the user |
| `"end"` | `by_app` (1 when `webxr_session_end` ended it, 0 when the user or the browser did) |

`input` is the input's index when the event fired (it can change if a source comes or goes before delivery); `input_id` is stable (`webxr_input_get_id`).

## Rendering

With `manage_rendering` (the default), while a session runs:

- **The whole GameMaker frame (Begin Step to Draw GUI End) runs inside the XR frame**, so poses read in Step are the
  ones the frame is drawn with.
- The window is resized to the XR framebuffer, the application surface is turned off (drawing goes straight into the
  XR framebuffer, `use_application_surface` keeps it), and the game speed is uncapped. All of it is restored after
  the session (before the `"end"` event reaches the game).
- At the start of every XR frame `webxr_views_apply()` sets **views 0..n-1 to the eyes**: view ports, and cameras
  with each eye's view and projection matrices. **The Draw event runs once per eye**: draw the 3D scene there exactly
  as for one camera. Turn on the depth test yourself (`gpu_set_ztestenable(true)`, `gpu_set_zwriteenable(true)`).
- **Draw GUI** draws once over the whole framebuffer (both eyes): keep HUDs in 3D (a quad in front of the player)
  for a headset.
- The projection matrices are flipped vertically for GameMaker (it draws with +Y down). This also flips the winding
  of triangles, so if you enable back-face culling, check which mode keeps your front faces (the demo draws with
  `cull_noculling`).

| Function | |
|---|---|
| `webxr_frame_is_active()` | true while GameMaker runs inside an XR frame |
| `webxr_frame_get_time()` | the XR frame's time stamp (ms) |
| `webxr_view_get_count()` | 2 on headsets, 1 on phones, 0 without a pose |
| `webxr_view_get_eye(v)` | `"left"`, `"right"`, `"none"` |
| `webxr_view_get_viewport(v)` | `[x, y, w, h]` in GameMaker view-port coordinates (y from the top) |
| `webxr_view_get_view_matrix(v)` / `webxr_view_get_projection_matrix(v)` | for `camera_set_view_mat` / `camera_set_proj_mat` |
| `webxr_view_get_matrix(v)` / `_position(v)` / `_orientation(v)` | the eye's pose in the world |
| `webxr_view_get_camera(v)` | the camera `webxr_views_apply` uses |
| `webxr_views_apply()` | sets the views; call it yourself only with `manage_rendering: false` |
| `webxr_set_clear(enabled, [colour], [alpha])` | the colour the XR framebuffer is cleared to each frame |
| `webxr_set_foveation(level)` | 0 to 1: lower resolution at the edges of each eye (Quest) |

**Clearing.** `webxr_set_clear(true, colour, alpha)` clears the XR framebuffer before GameMaker draws. While it is
on, GameMaker's own colour clears *of the XR framebuffer* (room and view backgrounds, `draw_clear`, the runner's
end-of-frame alpha fill) are dropped and only their depth/stencil part runs: this is what keeps **AR transparent**
(alpha 0 shows the real world) and what makes the VR sky colour show. AR sessions start with it on (black, alpha 0).
Turn it off in VR to let the room's background colour clear each eye. Surfaces are never affected.

## Viewer (head) and reference space

| Function | |
|---|---|
| `webxr_viewer_is_tracked()` / `webxr_viewer_is_emulated()` | no pose / estimated position (3DoF) |
| `webxr_viewer_get_matrix()` / `_position()` / `_orientation()` / `_forward()` | |
| `webxr_reference_space_get_type()` | the space the session got (`"local-floor"`, `"local"`...) |
| `webxr_reference_space_set_origin(x, y, z, yaw)` | place the player in the game world (teleport, snap turn); yaw in degrees, counterclockwise from above. Everything returned afterwards is in game-world coordinates |
| `webxr_reference_space_get_origin()` | `[x, y, z, yaw]` |
| `webxr_reference_space_get_bounds()` | play area outline `[x0, z0, x1, z1, ...]` (`"bounded-floor"` only) |

## Input sources

Controllers, hands, gaze and screen taps. Indexes `0..webxr_input_get_count()-1` can change when a source comes or
goes; `webxr_input_find("left" | "right")` gives the current index by hand.

| Function | |
|---|---|
| `webxr_input_get_count()`, `webxr_input_find(handedness)`, `webxr_input_get_id(i)` | |
| `webxr_input_get_handedness(i)`, `_get_target_ray_mode(i)`, `_get_profiles(i)` | |
| `webxr_input_has_grip(i)`, `_is_hand(i)`, `_has_gamepad(i)`, `_is_tracked(i)` | |
| `webxr_input_get_ray_matrix(i)` / `_position` / `_orientation` / `_direction` | the pointing ray (along its -Z) |
| `webxr_input_get_grip_matrix(i)` / `_position` / `_orientation` | where a held object sits |
| `webxr_input_get_button_count(i)`, `webxr_input_button_check(i, b)`, `_check_pressed`, `_check_released`, `_is_touched`, `_get_value` | pressed/released are true for one frame |
| `webxr_input_get_axis_count(i)`, `webxr_input_get_axis(i, a)` | -1 to 1; pushing a stick up is negative Y |
| `webxr_input_haptic_pulse(i, intensity, ms)` | `WEBXR_ERROR_NOT_SUPPORTED` without haptics |

Buttons and axes use the `xr-standard` mapping: `WEBXR_BUTTON_TRIGGER` 0, `_SQUEEZE` 1, `_TOUCHPAD` 2,
`_THUMBSTICK` 3, `_A`/`_X` 4, `_B`/`_Y` 5; `WEBXR_AXIS_TOUCHPAD_X/Y` 0/1, `WEBXR_AXIS_THUMBSTICK_X/Y` 2/3.

### Hands (`"hand-tracking"` feature)

| Function | |
|---|---|
| `webxr_hand_get_joint_count(i)` | 25 for a tracked hand this frame |
| `webxr_hand_get_joint_matrix(i, j)` / `_position(i, j)` / `_radius(i, j)` | `WEBXR_JOINT_WRIST` ... `WEBXR_JOINT_PINKY_TIP` |
| `webxr_hand_get_joints(i)` | all 25 as `[x, y, z, radius, ...]` (one call per hand per frame) |

A pinch is a `"select"` event; hands have no gamepad.

## AR: hit tests and anchors

| Function | |
|---|---|
| `webxr_hit_test_create_viewer(cb)` | a ray from the centre of the view, every frame |
| `webxr_hit_test_create_input(i, cb)` | a ray along a controller's target ray |
| `webxr_hit_test_create_transient(profile, cb)` | rays from screen taps (phones: `"generic-touchscreen"`) |
| `webxr_hit_test_exists(h)`, `_is_ready(h)`, `_get_result_count(h)` | results are this frame's, nearest first |
| `webxr_hit_test_get_result_matrix(h, k)` / `_position` / `_orientation` | +Y of the result is the surface normal |
| `webxr_hit_test_destroy(h)` | hit tests also end with the session |
| `webxr_anchor_create(position, orientation, cb)` | needs the current XR frame |
| `webxr_anchor_create_from_hit_test(h, k, cb)` | an anchor tied to the surface (preferred) |
| `webxr_anchor_exists(a)`, `_is_tracked(a)`, `_get_matrix(a)`, `_get_position(a)`, `_get_orientation(a)`, `_destroy(a)` | anchors also end with the session |

The create functions return a handle at once (or a negative code); the callback (`{success, error, hit_test}` /
`{success, error, anchor}`) says when it is live. Hit tests need `"hit-test"` in the features, anchors `"anchors"`.

## Helpers

`webxr_matrix_from_pose(position, orientation, [scale])`: a world matrix for drawing a model at a pose.

## Example

```gml
// Create (a menu room): enter VR on a click
on_start = function(_e) { if (_e.success) room_goto(rm_vr); else show_debug_message(_e.error); };

// Step
if (mouse_check_button_released(mb_left) && webxr_is_available())
    webxr_session_request(WEBXR_MODE_VR, { optional_features: ["hand-tracking"] }, on_start);

// rm_vr: Draw (runs once per eye)
gpu_set_ztestenable(true); gpu_set_zwriteenable(true);
vertex_submit(world_vb, pr_trianglelist, -1);
var _r = webxr_input_find("right");
if (_r >= 0 && webxr_input_is_tracked(_r)) {
    matrix_set(matrix_world, webxr_input_get_grip_matrix(_r));
    vertex_submit(controller_vb, pr_trianglelist, -1);
    matrix_set(matrix_world, matrix_build_identity());
}
```

The demo objects (`obj_xr_vr`, `obj_xr_ar`) are complete examples.
