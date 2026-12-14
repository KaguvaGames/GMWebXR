# Rendering prototype: findings (2026-12-10)

The hard part of WebXR in GameMaker is rendering: the headset gives a framebuffer, two view ports and two cameras
per frame, from inside `XRSession.requestAnimationFrame`, while GameMaker's HTML5 runner drives itself with
`window.requestAnimationFrame` and draws to "the screen" (framebuffer `null`). The prototype (kept outside the repo,
then grown into `GMWebXR.js`) answered these questions in headless Edge with Meta's IWER emulator.

## What was tried, what works

| Question | Answer | How it was checked |
|---|---|---|
| Can GameMaker's whole frame run inside the XR frame callback? | **Yes.** The runner's loop is a property of `window` equal to `requestAnimationFrame` (found by scanning `window`, the name is minified). Replacing it with a scheduler that calls `XRSession.requestAnimationFrame` while a session runs moves the whole GameMaker tick (step, draw, GUI) into the XR frame, so `XRFrame.getViewerPose` is valid in Step and Draw. | 145+ autotests read poses in Step and Draw. |
| Does it still work when the browser stops `window.requestAnimationFrame` during the session (Quest Browser does)? | **Yes**, once the scheduler cancels its pending window frame when it switches loops. | `?xr_pause_window=1` simulation holds every window frame while the session runs. |
| Where does GameMaker draw? | The runner binds framebuffer `null` for the screen. An instance override of `gl.bindFramebuffer` maps `null` to `XRWebGLLayer.framebuffer` while inside an XR frame; surfaces keep their own framebuffers. At the start of each XR frame the XR framebuffer is bound explicitly (the runner caches its last binding). | `?xr_fbo=1800,1000`: the emulated layer gets its own framebuffer of a different size than the canvas (like a Quest), copied to an overlay for screenshots. Both eyes draw correctly. |
| Application surface or straight into the XR framebuffer? | **Straight in** (application surface off) is the default: no extra full-screen copy, and the headset's multisampling applies. Both paths give the same image; the application surface stays available as an option. | The prototype drew the same scene both ways; screenshots matched. |
| Views and cameras | GameMaker views 0..1 with view ports from `XRWebGLLayer.getViewport` (Y flipped: GameMaker's ports are from the top) and cameras with the eye's view and projection matrices. Draw runs once per eye with no special code. The window must be resized to the framebuffer size, or GameMaker scales the ports. | Screenshots: left and right eyes match the headset's two view ports. |
| Matrix layout | WebXR's `Float32Array(16)` is column-major, the same as GameMaker's matrix arrays: no transpose. The projection must be flipped vertically (indices 1, 5, 9, 13 negated) because GameMaker renders +Y down; without it the image is upside down. | Autotests: view matrix x pose matrix = identity; projection flip checked. |
| Game speed | GameMaker's own frame limiter must be off (`game_set_speed(1000)`): the headset paces the loop. | Frame rate followed the session's (90, then 120 after `updateTargetFrameRate`). |
| Cost | The extension's per-frame work (read poses, inputs, hit tests; flush callbacks) took **about 1-3 ms per frame** including GameMaker's tick of a small scene, in SwiftShader (software GL) on the laptop. The emulator's frame rate was limited by the screenshot readback of the simulation, not by the game. | `frame_get_stats()[2]` (tick ms) logged every second. |

## Problems found and fixed on the way

- **Mono emulation** reported a right eye 0 pixels wide: IWER needs `stereoEnabled`; the extension skips 0-size views.
- **IWER would not install** over Edge's own `navigator.xr`: `installRuntime({ forceInstall: true })`.
- **AR was opaque.** GameMaker clears each view port to its background colour, and at the end of every frame the
  runner fills the alpha channel with 1 (`colorMask(false,false,false,true)` + `clear`). Both hit the XR framebuffer.
  Fix: while the extension owns the clear (`webxr_set_clear`, on by default in AR), the runner's colour clears of the
  XR framebuffer are dropped and only their depth/stencil part runs. Result: alpha 0 everywhere the game draws
  nothing (checked on the simulated framebuffer). The same fix lets the VR sky colour show.

## What is not known yet (needs a real headset)

- Real Quest Browser timing (90/120 Hz with a real GPU), and whether its `XRWebGLLayer.framebuffer` behaves exactly
  like the simulation (multisampled, opaque framebuffer; the runner reading from it would fail, which it doesn't do).
- `makeXRCompatible()` on machines with two GPUs (it can lose and restore the context: untested).
- How long after a click the browser still accepts `requestSession` from GameMaker's Step (the demo calls it in the
  same frame as the mouse release; the emulator doesn't enforce user activation).
- Real hit tests and anchors (Quest passthrough, Android Chrome AR). See [TESTING.md](../TESTING.md).
