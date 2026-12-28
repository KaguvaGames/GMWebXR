# Testing GMWebXR

## 1. Automated, in the emulator (laptop)

Headless Edge with Meta's IWER (Immersive Web Emulation Runtime, npm `iwer` 2.9.2) as `navigator.xr`, an emulated
Quest 3, and a flat floor at y = 0 for AR hit tests. Needs GameMaker + runtime 2024.14.4.268, Node and Edge.

```powershell
bash tools/web/run_web.sh tools/web/plan_tests.json Autotest
```
```powershell
bash tools/web/run_web.sh tools/web/plan_tests.json Autotest "?xr_fbo=1800,1000&xr_pause_window=1"
```
```powershell
bash tools/web/run_web.sh tools/web/plan_demo.json Default "?xr_fbo=1800,1000&xr_pause_window=1"
```

- The first two run the autotest room; the result line is `GMXR: RESULT pass=N fail=0 skip=0`.
- The second adds two headset behaviours the emulator lacks: `xr_fbo=W,H` gives the XR layer its own framebuffer
  of another size than the canvas (copied to an overlay so screenshots show it), and `xr_pause_window=1` stops
  `window.requestAnimationFrame` during the session, as Quest Browser does.
- The demo plan clicks Enter VR, aims the right controller at Saturn, takes it with the trigger and lets go, switches to hands,
  presses B to leave, enters AR, places two solar systems with the trigger, and checks that the AR frame is transparent.
- Screenshots and `console.txt` go to `D:/gmx_webxr/<config>/run_<time>/` (`GMWEBXR_WORK` changes the folder).
  `NOBUILD=1` reuses the last build.

`tools/web/plan_film.json` records a film of the VR room picture by picture; the environment variable `XR_GPU=1` lets Edge use the graphics card.

Last results (2026-12-28): autotest **146 passed, 0 failed, 0 skipped** in both modes; the demo plan reaches every
step (Saturn taken and let go, two solar systems placed, AR alpha 0 in the corners and centre).

## 2. On a real Meta Quest (not done yet: needs you)

WebXR needs **https** (or `localhost`). Two easy ways:

- Upload the HTML5 build of the `Default` config to an https folder you own and open it in Quest Browser, or
- serve it on the laptop and use `adb reverse tcp:8080 tcp:8080` with the Quest on USB, then open
  `http://localhost:8080/` in Quest Browser.

Checklist (write down pass / fail and anything odd):

**Menu**
- [ ] Both lines say `supported` (Quest 3/3S/Pro: VR and AR; Quest 2: AR = passthrough, black and white).
- [ ] Pointing at *Enter VR* with the controller and pulling the trigger starts VR (this checks that the browser
      accepts the session request from GameMaker's step after the click).

**VR room**
- [ ] The room is upright, at the right scale (the table top at about hip height), and stays still when you move
      your head (no swimming, no lag).
- [ ] Both eyes look right (no double image, nothing missing in one eye). Close one eye, then the other.
- [ ] Sky is light blue. Frame rate feels smooth (Quest's overlay: 72/90 fps).
- [ ] Rays come out of both controllers; the trigger changes a cube's colour, with a short buzz.
- [ ] Left stick walks where you look; right stick turns 30° per flick.
- [ ] Put the controllers down: hands appear as joint cubes; a pinch paints a cube.
- [ ] B or Y returns to the menu; the menu looks like before (size, no stretching).
- [ ] The Quest button (system menu) and back: the game pauses and resumes; no errors.

**AR room** (Quest 3/3S/Pro passthrough)
- [ ] Your real room is visible around the game (not black, not white).
- [ ] A reticle sits on the floor or a table where you point; the trigger places a cube there.
- [ ] Walk around: the cubes stay where they were placed (anchors).
- [ ] B or Y returns to the menu.

**Android phone (Chrome, ARCore), optional**
- [ ] Enter AR shows the camera; tapping the screen places a cube on the floor (screen-space input,
      transient hit test).

If something fails, the remote console helps: Quest on USB, `chrome://inspect` on the laptop, then copy the
`GMWebXR:` lines and any error.

## What the emulator can't prove

- Real GPU timing, the real `XRWebGLLayer` framebuffer (multisampled, opaque), foveation, refresh-rate changes.
- User-activation rules for `requestSession` (the emulator accepts any call).
- Real hit tests (the emulator's floor is a plane at y = 0), anchor drift and persistence, hand-tracking accuracy.
- `makeXRCompatible()` context loss on laptops with two GPUs.
