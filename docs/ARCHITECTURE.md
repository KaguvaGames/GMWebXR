# GMWebXR architecture

## Files

| File | |
|---|---|
| `source/GMWebXR_gml/extensions/GMWebXR/GMWebXR.js` | the implementation: a plain JS extension file (HTML5 only). Its functions are `__webxr_*` and hidden from the IDE's autocomplete |
| `source/GMWebXR_gml/scripts/GMWebXR_API/GMWebXR_API.gml` | the public API: `webxr_*` GML functions and `WEBXR_*` macros. They check `os_browser` first, so other targets get "not supported" without calling JS |
| `source/GMWebXR_gml/objects/obj_xr_menu`, `obj_xr_vr`, `obj_xr_ar` | the demo |
| `source/GMWebXR_gml/objects/obj_xr_tests` | the autotest (config `Autotest`) |
| `tools/gen_project.py` | writes the .yy / .yyp files from the folders (never `gm-cli resourcetool`) |
| `tools/web/` | the headless test rig: `run_web.sh`, `xr_cdp.mjs`, `iwer_boot.js`, plans |

Why GML wrappers and not extgen: the extension is HTML5-only and has no native code; the wrappers give one place for
"not on the web" behaviour, JSON parsing of callback payloads, and the managed-rendering steps that must be GML
(window size, application surface, views, game speed).

## Frame loop

```
window rAF ──► onWinFrame: flush callbacks ─► GameMaker tick
                   │ session starts (switchLoop: cancel the pending window frame)
                   ▼
XRSession rAF ─► onXRFrame: readFrame (views, viewer, inputs, hit tests, anchors)
                            ─► flush callbacks ─► frame hook (GML: webxr_views_apply)
                            ─► bind XR framebuffer ─► clear ─► GameMaker tick (inside the XR frame)
```

- `init()` finds every `window` property that equals `window.requestAnimationFrame` (the runner keeps its own
  reference under a minified name) and replaces it with `schedule`, which asks the session for the next frame while
  one runs, and the window otherwise.
- Everything the game reads (`webxr_view_*`, `webxr_input_*`...) is a snapshot taken by `readFrame` at the start of the
  XR frame, so values are stable through the whole GameMaker frame. Button pressed/released edges come from the
  previous snapshot.

## Drawing

- `gl.bindFramebuffer(target, null)` is overridden on the context instance: inside an XR frame, `null` becomes
  `XRWebGLLayer.framebuffer`. Surfaces bind their own framebuffers and are untouched.
- `gl.clear` is overridden on the instance: while `webxr_set_clear` is on, colour clears of the XR framebuffer that
  don't come from the extension lose `COLOR_BUFFER_BIT` (depth / stencil stay). This keeps AR transparent against the
  runner's per-view background clear and its end-of-frame alpha fill.
- The projection is flipped vertically (GameMaker draws +Y down) and view ports are converted to GameMaker's
  top-left origin.

## Callbacks

JS never calls GML from inside a browser event. Results and events are queued and delivered at the start of the
next frame (window or XR), as `cb(undefined, undefined, json)`; the GML wrapper parses the JSON and calls the user's
function with a struct. Off the web the wrapper calls the user's function once with `{success: 0}` via
`call_later`. There are no polling functions for events.

## HTML5 export traps met here

- A struct key named `name` did not read back in the HTML5 export (renamed `cb_name`).
- `self` inside a struct literal in an instance event was not the instance on HTML5 (use `id`).
- The script and the extension can't share a name (`GMWebXR`): the script is `GMWebXR_API`.
- The built JS has no duplicate field names in its name table (checked with the global CLAUDE.md command).

## Reuse for GMAR / GMOpenXR

The API is written in terms that native XR runtimes share: sessions with modes and features, reference spaces with
an origin, views with view/projection matrices and view ports, input sources with ray/grip poses, `xr-standard`
buttons and axes, 25 hand joints, hit tests and anchors with handles and callbacks. A native GMOpenXR or GMAR can keep
the same function names and payloads with its own backend.
