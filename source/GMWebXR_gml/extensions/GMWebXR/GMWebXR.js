/*
 * GMWebXR 1.0.0 - WebXR (immersive VR and AR) for GameMaker HTML5 games.
 *
 * The GML scripts in scripts/GMWebXR are the public API (webxr_*); the functions below (__webxr_*) are internal.
 *
 * How it works (see docs/ARCHITECTURE.md):
 *  - Frame loop: the runner keeps a private copy of window.requestAnimationFrame (a minified window property that
 *    changes from build to build) and calls it at the start of every tick. Every window property holding the native
 *    function is replaced by a scheduler that asks XRSession.requestAnimationFrame for the next frame while a session
 *    runs, and the window otherwise. So the whole GameMaker tick (step + draw) runs inside the XR frame callback, where
 *    the XRFrame is valid.
 *  - Drawing: during an XR frame, gl.bindFramebuffer(null) ("the screen" for the runner) binds the XR layer's
 *    framebuffer instead. The GML layer sizes the window to the framebuffer and draws each eye through a view.
 *  - Events: browser events and async results are queued and delivered as GML callbacks at the start of the next
 *    frame (XR or window), before the runner's step: the same contract as extgen's callbacks.
 */
var GMWebXR_state = (function () {
  "use strict";

  var VERSION = "1.0.0";
  // result codes (keep in step with the WEBXR_* macros in scripts/GMWebXR)
  var OK = 0, E_NOT_SUPPORTED = -1, E_NO_SESSION = -2, E_BUSY = -3, E_INVALID_ARGUMENT = -4,
      E_INVALID_HANDLE = -5, E_NOT_IN_FRAME = -6, E_FAILED = -7;

  var S = {
    version: VERSION,
    initialized: false, lastError: "",
    gl: null, canvas: null, webgl2: false, rafKeys: [], protoBind: null,
    nativeRaf: window.requestAnimationFrame.bind(window), nativeCaf: window.cancelAnimationFrame.bind(window),
    loopCb: null, pending: 0, pendingMode: "",
    // session
    session: null, requesting: false, mode: "", layer: null, baseRef: null, refSpace: null, refType: "",
    viewerSpace: null, origin: [0, 0, 0, 0], features: [], clear: null, endedByApp: false,
    // frame
    frame: null, inFrame: false, ownClear: false, droppedClears: 0, frameCount: 0, xrFrames: 0, frameTime: 0, tickMs: 0, views: [],
    viewer: null, viewerEmulated: false,
    // input
    inputs: [], nextInputId: 1,
    // hit tests and anchors
    hitTests: {}, anchors: {}, nextHandle: 1,
    // GML callbacks
    eventCb: null, frameHook: null, queue: [],
    stats: { events: 0, callbacks: 0, callbackErrors: 0 }
  };

  function log(s) { console.log("GMWebXR: " + s); }
  function fail(code, msg) { S.lastError = msg; return code; }
  function errText(e) { return String(e && e.name && e.message ? e.name + ": " + e.message : (e && e.message) || e); }

  // ---- callbacks -------------------------------------------------------------------------------------------------
  // cb is a GML method made by the GML wrapper; it takes one JSON string.
  function post(cb, payload) { if (cb) S.queue.push([cb, payload]); }
  function event(payload) { S.stats.events++; if (S.eventCb) S.queue.push([S.eventCb, payload]); }
  function flush() {
    if (!S.queue.length) return;
    var q = S.queue; S.queue = [];
    for (var i = 0; i < q.length; i++) {
      try { S.stats.callbacks++; q[i][0](undefined, undefined, JSON.stringify(q[i][1])); }
      catch (e) { S.stats.callbackErrors++; console.error("GMWebXR: callback failed: " + (e && e.stack || e)); }
    }
  }

  // ---- runner hooks ----------------------------------------------------------------------------------------------
  function init() {
    if (S.initialized) return true;
    S.canvas = document.getElementById("canvas") || document.querySelector("canvas");
    if (!S.canvas) return false;
    // getContext returns the runner's existing context (WebGL 1 in GameMaker 2024.14); asking for the other kind
    // returns null, so try both.
    S.gl = S.canvas.getContext("webgl2") || S.canvas.getContext("webgl") || S.canvas.getContext("experimental-webgl");
    if (!S.gl) return false;
    S.webgl2 = typeof WebGL2RenderingContext !== "undefined" && S.gl instanceof WebGL2RenderingContext;
    var native = window.requestAnimationFrame;
    for (var k in window) {
      if (k === "requestAnimationFrame") continue;
      var v;
      try { v = window[k]; } catch (e) { continue; }
      if (v === native) S.rafKeys.push(k);
    }
    if (!S.rafKeys.length) log("warning: the runner's frame loop was not found; immersive sessions will not animate");
    S.rafKeys.forEach(function (key) { window[key] = schedule; });
    var bind = Object.getPrototypeOf(S.gl).bindFramebuffer;
    S.protoBind = bind;
    S.gl.bindFramebuffer = function (target, fb) {
      if (fb === null && S.inFrame && S.layer && S.layer.framebuffer) fb = S.layer.framebuffer;
      return bind.call(this, target, fb);
    };
    // While the extension clears the XR framebuffer itself (webxr_set_clear; on by default in AR), the runner's own
    // colour clears of that framebuffer are dropped: its per-view background clear would paint over the sky or the
    // camera image, and its end-of-frame "alpha = 1" pass would make AR opaque. Depth and stencil clears are kept,
    // and clears of surfaces (their own framebuffers) are untouched.
    var clear = Object.getPrototypeOf(S.gl).clear;
    S.protoClear = clear;
    S.gl.clear = function (mask) {
      if (S.inFrame && S.clear && S.layer && !S.ownClear && (mask & this.COLOR_BUFFER_BIT) &&
          this.getParameter(this.FRAMEBUFFER_BINDING) === (S.layer.framebuffer || null)) {
        mask &= ~this.COLOR_BUFFER_BIT;
        S.droppedClears++;
        if (!mask) return;
      }
      return clear.call(this, mask);
    };
    S.initialized = true;
    log(VERSION + " ready (" + (S.webgl2 ? "WebGL 2" : "WebGL 1") + ", frame loop " + S.rafKeys.join(",") + ")");
    return true;
  }

  function schedule(cb) {
    S.loopCb = cb;
    if (S.pending) return S.pending;
    return request();
  }
  function request() {
    if (S.session && S.layer) { S.pendingMode = "xr"; S.pending = S.session.requestAnimationFrame(onXRFrame); }
    else { S.pendingMode = "win"; S.pending = S.nativeRaf(onWinFrame); }
    return S.pending;
  }
  function switchLoop() {
    if (S.pending && S.pendingMode === "win") S.nativeCaf(S.pending);
    S.pending = 0;
    if (S.loopCb) request();
  }
  function onWinFrame(t) {
    S.pending = 0; S.frameCount++;
    flush();
    if (S.loopCb) S.loopCb(t);
  }
  function onXRFrame(t, frame) {
    S.pending = 0; S.frameCount++;
    if (frame.session !== S.session) { if (S.loopCb && !S.pending) request(); return; }   // an ended session's frame
    S.xrFrames++;
    var t0 = performance.now();
    S.frame = frame; S.inFrame = true; S.frameTime = t;
    try {
      readFrame(frame);
      flush();
      if (S.frameHook) { try { S.frameHook(undefined, undefined); } catch (e) { console.error("GMWebXR: frame hook failed: " + (e && e.stack || e)); } }
      // the runner may believe null is still bound since the last frame: bind the XR framebuffer for it
      if (S.layer && S.layer.framebuffer) S.protoBind.call(S.gl, S.gl.FRAMEBUFFER, S.layer.framebuffer);
      clearFramebuffer();
      if (S.loopCb) S.loopCb(t);
    } finally {
      S.inFrame = false; S.frame = null;
      S.tickMs = performance.now() - t0;
    }
  }

  // Clear the XR framebuffer before the runner draws (alpha 0 lets the real world show through in AR).
  function clearFramebuffer() {
    if (!S.clear || !S.layer) return;
    var gl = S.gl, c = S.clear;
    var scissor = gl.isEnabled(gl.SCISSOR_TEST), cc = gl.getParameter(gl.COLOR_CLEAR_VALUE),
        cm = gl.getParameter(gl.COLOR_WRITEMASK), dm = gl.getParameter(gl.DEPTH_WRITEMASK), dc = gl.getParameter(gl.DEPTH_CLEAR_VALUE);
    if (!S.layer.framebuffer) S.protoBind.call(gl, gl.FRAMEBUFFER, null);
    if (scissor) gl.disable(gl.SCISSOR_TEST);
    gl.colorMask(true, true, true, true); gl.depthMask(true);
    gl.clearColor(c[0], c[1], c[2], c[3]); gl.clearDepth(1);
    S.ownClear = true;
    try { gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT); } finally { S.ownClear = false; }
    gl.clearColor(cc[0], cc[1], cc[2], cc[3]); gl.clearDepth(dc);
    gl.colorMask(cm[0], cm[1], cm[2], cm[3]); gl.depthMask(dm);
    if (scissor) gl.enable(gl.SCISSOR_TEST);
  }

  // ---- math helpers ----------------------------------------------------------------------------------------------
  function arr(m) { return Array.prototype.slice.call(m); }
  function poseOf(transform) {
    var p = transform.position, o = transform.orientation;
    return { m: arr(transform.matrix), p: [p.x, p.y, p.z], q: [o.x, o.y, o.z, o.w] };
  }
  // GameMaker's projections map +Y to the screen's down: flip clip-space Y (row 1 of the column-major matrix).
  function gmProjection(m) {
    var r = arr(m);
    r[1] = -r[1]; r[5] = -r[5]; r[9] = -r[9]; r[13] = -r[13];
    return r;
  }

  // ---- per frame -------------------------------------------------------------------------------------------------
  function readFrame(frame) {
    var ref = S.refSpace, pose = ref ? frame.getViewerPose(ref) : null;
    S.views = [];
    S.viewer = null;
    if (pose) {
      S.viewer = poseOf(pose.transform);
      S.viewerEmulated = !!pose.emulatedPosition;
      for (var i = 0; i < pose.views.length; i++) {
        var v = pose.views[i], vp = S.layer.getViewport(v);
        if (!vp || vp.width <= 0 || vp.height <= 0) continue;   // e.g. IWER's mono mode: a 0-wide right eye
        S.views.push({ eye: v.eye, vp: [vp.x, vp.y, vp.width, vp.height], proj: gmProjection(v.projectionMatrix),
          projGL: arr(v.projectionMatrix), view: arr(v.transform.inverse.matrix), pose: poseOf(v.transform) });
      }
    }
    readInputs(frame);
    readHitTests(frame);
    readAnchors(frame);
  }

  function inputIndex(src) { for (var i = 0; i < S.inputs.length; i++) if (S.inputs[i].src === src) return i; return -1; }
  function readInputs(frame) {
    var ref = S.refSpace;
    for (var i = 0; i < S.inputs.length; i++) {
      var r = S.inputs[i], src = r.src;
      var rp = ref ? frame.getPose(src.targetRaySpace, ref) : null;
      r.ray = rp ? poseOf(rp.transform) : null;
      var gp = src.gripSpace && ref ? frame.getPose(src.gripSpace, ref) : null;
      r.grip = gp ? poseOf(gp.transform) : null;
      // buttons: keep last frame's pressed states for the edge checks
      var g = src.gamepad;
      r.prev = r.pressed;
      r.pressed = []; r.touched = []; r.values = []; r.axes = [];
      if (g) {
        for (var b = 0; b < g.buttons.length; b++) {
          r.pressed.push(!!g.buttons[b].pressed); r.touched.push(!!g.buttons[b].touched); r.values.push(g.buttons[b].value);
        }
        for (var a = 0; a < g.axes.length; a++) r.axes.push(g.axes[a]);
      }
      // hand joints (25 per hand, in the WebXR Hand Input order)
      r.joints = 0;
      if (src.hand && ref && frame.fillPoses) {
        var spaces = r.jointSpaces || (r.jointSpaces = Array.from(src.hand.values())), n = spaces.length;
        if (!r.jointMats || r.jointMats.length !== n * 16) { r.jointMats = new Float32Array(n * 16); r.jointRadii = new Float32Array(n); }
        try { if (frame.fillPoses(spaces, ref, r.jointMats) && frame.fillJointRadii(spaces, r.jointRadii)) r.joints = n; }
        catch (e) { r.joints = 0; }
      }
    }
  }

  function readHitTests(frame) {
    for (var id in S.hitTests) {
      var h = S.hitTests[id];
      h.results = []; h.raw = [];
      if (!h.source) continue;
      var list = [];
      try {
        if (h.transient) {
          var per = frame.getHitTestResultsForTransientInput(h.source);
          for (var k = 0; k < per.length; k++) for (var j = 0; j < per[k].results.length; j++) list.push(per[k].results[j]);
        } else list = frame.getHitTestResults(h.source);
      } catch (e) { list = []; }
      for (var i = 0; i < list.length; i++) {
        var p = list[i].getPose(S.refSpace);
        if (p) { h.results.push(poseOf(p.transform)); h.raw.push(list[i]); }
      }
    }
  }

  function readAnchors(frame) {
    var tracked = frame.trackedAnchors;
    for (var id in S.anchors) {
      var a = S.anchors[id];
      if (!a.anchor) continue;
      var p = null;
      if (!tracked || tracked.has(a.anchor)) { try { p = frame.getPose(a.anchor.anchorSpace, S.refSpace); } catch (e) { p = null; } }
      a.tracked = !!p;
      if (p) a.pose = poseOf(p.transform);
    }
  }

  // ---- session ---------------------------------------------------------------------------------------------------
  function addInput(src) {
    var r = { id: S.nextInputId++, src: src, ray: null, grip: null, pressed: [], prev: [], touched: [], values: [], axes: [], joints: 0 };
    S.inputs.push(r);
    return r;
  }

  function onInputSourcesChange(e) {
    var added = [], removed = [];
    for (var i = 0; i < e.removed.length; i++) {
      var k = inputIndex(e.removed[i]);
      if (k >= 0) { removed.push(S.inputs[k].id); S.inputs.splice(k, 1); }
    }
    for (var j = 0; j < e.added.length; j++) added.push(addInput(e.added[j]).id);
    event({ type: "inputsourceschange", added: added, removed: removed, count: S.inputs.length });
  }

  function onInputEvent(e) {
    var k = inputIndex(e.inputSource);
    event({ type: e.type, input: k, input_id: k >= 0 ? S.inputs[k].id : -1, handedness: e.inputSource.handedness || "none",
      target_ray_mode: e.inputSource.targetRayMode });
  }

  function referenceSpaceFallback(session, order) {
    var i = 0, tried = [];
    function next() {
      while (i < order.length && tried.indexOf(order[i]) >= 0) i++;
      if (i >= order.length) return Promise.reject(new Error("none of the reference spaces " + tried.join(", ") + " is supported"));
      var t = order[i++];
      tried.push(t);
      return session.requestReferenceSpace(t).then(function (s) { return { space: s, type: t }; }, next);
    }
    return next();
  }

  function sessionEnded() {
    S.session = null; S.layer = null; S.baseRef = null; S.refSpace = null; S.viewerSpace = null; S.views = []; S.viewer = null;
    S.inputs = []; S.mode = ""; S.refType = ""; S.features = []; S.clear = null;
    for (var id in S.hitTests) { var h = S.hitTests[id]; if (h.source) try { h.source.cancel(); } catch (e) {} }
    S.hitTests = {};
    S.anchors = {};
    switchLoop();
  }

  function attach(session, o, cb) {
    S.session = session;
    session.addEventListener("end", function () {
      if (session !== S.session) return;
      var byApp = S.endedByApp;
      S.endedByApp = false;
      sessionEnded();
      event({ type: "end", by_app: byApp ? 1 : 0 });
      log("session ended");
    });
    session.addEventListener("visibilitychange", function () { event({ type: "visibilitychange", visibility: session.visibilityState }); });
    session.addEventListener("inputsourceschange", onInputSourcesChange);
    ["select", "selectstart", "selectend", "squeeze", "squeezestart", "squeezeend"].forEach(function (t) {
      session.addEventListener(t, onInputEvent);
    });
    session.addEventListener("frameratechange", function () { event({ type: "frameratechange", frame_rate: session.frameRate || 0 }); });
    for (var i = 0; i < session.inputSources.length; i++) addInput(session.inputSources[i]);

    var compatible = S.gl.makeXRCompatible ? S.gl.makeXRCompatible() : Promise.resolve();
    return compatible.then(function () {
      var li = { antialias: o.antialias !== false, depth: o.depth_buffer !== false, stencil: !!o.stencil_buffer, alpha: true, ignoreDepthValues: false };
      if (o.framebuffer_scale > 0) li.framebufferScaleFactor = o.framebuffer_scale;
      S.layer = new XRWebGLLayer(session, S.gl, li);
      var rs = { baseLayer: S.layer };
      if (o.depth_near > 0) rs.depthNear = o.depth_near;
      if (o.depth_far > 0) rs.depthFar = o.depth_far;
      session.updateRenderState(rs);
      return referenceSpaceFallback(session, [o.reference_space || "local-floor"].concat(o.reference_space_fallback || ["local-floor", "local", "viewer"]));
    }).then(function (r) {
      S.baseRef = r.space; S.refType = r.type; S.origin = [0, 0, 0, 0]; S.refSpace = r.space;
      if (S.baseRef.addEventListener) S.baseRef.addEventListener("reset", function () { event({ type: "reset" }); });
      return session.requestReferenceSpace("viewer").then(function (v) { S.viewerSpace = v; }, function () { S.viewerSpace = null; });
    }).then(function () {
      if (o.frame_rate > 0 && session.updateTargetFrameRate) return session.updateTargetFrameRate(o.frame_rate).catch(function () {});
    }).then(function () {
      if (session !== S.session) throw new Error("the session ended while it was starting");
      S.features = session.enabledFeatures ? Array.from(session.enabledFeatures) : [];
      S.clear = o.clear_colour && o.clear_colour.length === 4 ? o.clear_colour : (S.mode === "immersive-ar" ? [0, 0, 0, 0] : null);
      switchLoop();
      post(cb, { success: 1, error: "", mode: S.mode, reference_space: S.refType,
        framebuffer_width: S.layer.framebufferWidth, framebuffer_height: S.layer.framebufferHeight,
        framebuffer_is_canvas: S.layer.framebuffer ? 0 : 1,
        blend_mode: session.environmentBlendMode || "opaque", interaction_mode: session.interactionMode || "world-space",
        frame_rate: session.frameRate || 0, features: S.features });
      log("session started: " + S.mode + ", " + S.refType + ", framebuffer " + S.layer.framebufferWidth + "x" + S.layer.framebufferHeight +
        (S.layer.framebuffer ? "" : " (the canvas)") + ", features " + S.features.join(","));
    });
  }

  var MODES = ["inline", "immersive-vr", "immersive-ar"];
  var api = {
    available: function () { return (init() && !!navigator.xr && window.isSecureContext !== false) ? 1 : 0; },

    isSessionSupported: function (mode, cb) {
      init();
      if (MODES.indexOf(mode) < 0) { post(cb, { success: 0, mode: mode, supported: 0, error: "unknown mode " + mode }); return fail(E_INVALID_ARGUMENT, "unknown mode " + mode); }
      if (!navigator.xr) { post(cb, { success: 0, mode: mode, supported: 0, error: "WebXR is not available (an older browser, or the page is not served over https)" }); return fail(E_NOT_SUPPORTED, "no navigator.xr"); }
      navigator.xr.isSessionSupported(mode).then(function (ok) { post(cb, { success: 1, mode: mode, supported: ok ? 1 : 0, error: "" }); },
        function (e) { post(cb, { success: 0, mode: mode, supported: 0, error: errText(e) }); });
      return OK;
    },

    request: function (mode, optsJson, cb) {
      if (!init()) { post(cb, { success: 0, error: "the runner's WebGL context was not found" }); return fail(E_FAILED, "no WebGL context"); }
      if (!navigator.xr) { post(cb, { success: 0, error: "WebXR is not available (an older browser, or the page is not served over https)" }); return fail(E_NOT_SUPPORTED, "no navigator.xr"); }
      if (S.session || S.requesting) { post(cb, { success: 0, error: "a session is already running or being requested" }); return fail(E_BUSY, "a session is already running or being requested"); }
      var o;
      try { o = optsJson ? JSON.parse(optsJson) : {}; } catch (e) { o = null; }
      if (!o || typeof o !== "object" || MODES.indexOf(mode) < 0) {
        post(cb, { success: 0, error: "invalid mode or options" }); return fail(E_INVALID_ARGUMENT, "invalid mode or options");
      }
      var req = (o.required_features || []).slice(), opt = (o.optional_features || []).slice();
      // reference spaces are features too: ask for the wanted ones as optional so the fallback can still work
      [o.reference_space || "local-floor"].concat(o.reference_space_fallback || ["local-floor", "local"]).forEach(function (f) {
        if (f !== "viewer" && req.indexOf(f) < 0 && opt.indexOf(f) < 0) opt.push(f);
      });
      S.requesting = true; S.mode = mode;
      var p;
      try { p = navigator.xr.requestSession(mode, { requiredFeatures: req, optionalFeatures: opt }); }
      catch (e) { S.requesting = false; S.mode = ""; post(cb, { success: 0, error: errText(e) }); return fail(E_FAILED, errText(e)); }
      p.then(function (session) {
        return attach(session, o, cb).catch(function (e) {
          if (S.session === session) { sessionEnded(); try { session.end(); } catch (e2) {} }
          throw e;
        });
      }).catch(function (e) {
        S.mode = S.session ? S.mode : "";
        var msg = errText(e);
        if (/activation|gesture/i.test(msg)) msg += " (call webxr_session_request within a few seconds of a click, tap or key press)";
        S.lastError = msg;
        post(cb, { success: 0, error: msg });
        log("session request failed: " + msg);
      }).then(function () { S.requesting = false; });
      return OK;
    },

    end: function () {
      if (!S.session) return fail(E_NO_SESSION, "no session");
      S.endedByApp = true;
      S.session.end().catch(function () {});
      return OK;
    }
  };

  S.api = api; S.init = init; S.flush = flush; S.post = post; S.event = event; S.fail = fail;
  S.codes = { OK: OK, E_NOT_SUPPORTED: E_NOT_SUPPORTED, E_NO_SESSION: E_NO_SESSION, E_BUSY: E_BUSY,
    E_INVALID_ARGUMENT: E_INVALID_ARGUMENT, E_INVALID_HANDLE: E_INVALID_HANDLE, E_NOT_IN_FRAME: E_NOT_IN_FRAME, E_FAILED: E_FAILED };
  return S;
})();

// =====================================================================================================================
// Internal functions called by the GML wrappers (scripts/GMWebXR). Arrays returned here arrive as GML arrays.
// =====================================================================================================================
var __webxr_S = GMWebXR_state, __webxr_C = GMWebXR_state.codes;
function __webxr_pick(p, what) { return !p ? [] : what === 0 ? p.m.slice() : what === 1 ? p.p.slice() : what === 2 ? p.q.slice() : [-p.m[8], -p.m[9], -p.m[10]]; }

function __webxr_version() { return __webxr_S.version; }
function __webxr_last_error() { return __webxr_S.lastError; }
function __webxr_available() { return __webxr_S.api.available(); }
function __webxr_secure_context() { return window.isSecureContext === false ? 0 : 1; }
function __webxr_set_event_callback(cb) { __webxr_S.init(); __webxr_S.eventCb = cb || null; return 0; }
function __webxr_set_frame_hook(cb) { __webxr_S.init(); __webxr_S.frameHook = cb || null; return 0; }
function __webxr_is_session_supported(mode, cb) { return __webxr_S.api.isSessionSupported(mode, cb); }
function __webxr_session_request(mode, opts, cb) { return __webxr_S.api.request(mode, opts, cb); }
function __webxr_session_end() { return __webxr_S.api.end(); }
function __webxr_session_is_active() { return __webxr_S.session ? 1 : 0; }
function __webxr_session_is_requesting() { return __webxr_S.requesting ? 1 : 0; }
function __webxr_session_get_mode() { return __webxr_S.session ? __webxr_S.mode : ""; }
function __webxr_session_get_visibility() { return __webxr_S.session ? __webxr_S.session.visibilityState : ""; }
function __webxr_session_get_blend_mode() { return __webxr_S.session ? (__webxr_S.session.environmentBlendMode || "opaque") : ""; }
function __webxr_session_get_interaction_mode() { return __webxr_S.session ? (__webxr_S.session.interactionMode || "world-space") : ""; }
function __webxr_session_get_frame_rate() { var s = __webxr_S.session; return s && s.frameRate ? s.frameRate : 0; }
function __webxr_session_get_supported_frame_rates() { var s = __webxr_S.session; return s && s.supportedFrameRates ? Array.prototype.slice.call(s.supportedFrameRates) : []; }
function __webxr_session_set_frame_rate(rate, cb) {
  var S = __webxr_S, s = S.session;
  if (!s) { S.post(cb, { success: 0, error: "no session", frame_rate: 0 }); return S.fail(__webxr_C.E_NO_SESSION, "no session"); }
  if (!s.updateTargetFrameRate) { S.post(cb, { success: 0, error: "this browser cannot change the frame rate", frame_rate: s.frameRate || 0 }); return S.fail(__webxr_C.E_NOT_SUPPORTED, "updateTargetFrameRate is missing"); }
  s.updateTargetFrameRate(rate).then(function () { S.post(cb, { success: 1, error: "", frame_rate: s.frameRate || rate }); },
    function (e) { S.post(cb, { success: 0, error: String(e && e.message || e), frame_rate: s.frameRate || 0 }); });
  return 0;
}
function __webxr_session_get_features() { return __webxr_S.session ? __webxr_S.features.slice() : []; }
function __webxr_session_has_feature(f) { return __webxr_S.session && __webxr_S.features.indexOf(f) >= 0 ? 1 : 0; }
function __webxr_framebuffer_size() { var l = __webxr_S.layer; return l ? [l.framebufferWidth, l.framebufferHeight, l.framebuffer ? 0 : 1] : [0, 0, 0]; }
function __webxr_set_clear(r, g, b, a, on) { __webxr_S.clear = on ? [r, g, b, a] : null; return 0; }
function __webxr_set_foveation(level) {
  var l = __webxr_S.layer;
  if (!l) return __webxr_S.fail(__webxr_C.E_NO_SESSION, "no session");
  if (l.fixedFoveation === undefined || l.fixedFoveation === null) return __webxr_S.fail(__webxr_C.E_NOT_SUPPORTED, "this browser has no fixed foveation");
  l.fixedFoveation = Math.max(0, Math.min(1, level));
  return 0;
}

// frame
function __webxr_frame_is_active() { return __webxr_S.inFrame ? 1 : 0; }
function __webxr_frame_get_time() { return __webxr_S.frameTime; }
function __webxr_frame_get_stats() {
  var S = __webxr_S;
  return [S.frameCount, S.xrFrames, S.tickMs, S.stats.events, S.stats.callbacks, S.stats.callbackErrors, S.droppedClears];
}
function __webxr_view_count() { return __webxr_S.views.length; }
function __webxr_view_get(i, what) {
  var v = __webxr_S.views[i];
  if (!v) return [];
  switch (what) {
    case 0: return v.vp.slice();
    case 1: return v.view.slice();
    case 2: return v.proj.slice();
    case 3: return v.pose.m.slice();
    case 4: return v.pose.p.slice();
    case 5: return v.pose.q.slice();
    case 6: return v.projGL.slice();
  }
  return [];
}
function __webxr_view_get_eye(i) { var v = __webxr_S.views[i]; return v ? v.eye : ""; }
function __webxr_viewer_get(what) { return __webxr_pick(__webxr_S.viewer, what); }
function __webxr_viewer_is_tracked() { return __webxr_S.viewer ? 1 : 0; }
function __webxr_viewer_is_emulated() { return __webxr_S.viewerEmulated ? 1 : 0; }

// reference space
function __webxr_reference_space_get_type() { return __webxr_S.refType; }
function __webxr_reference_space_set_origin(x, y, z, yaw) {
  var S = __webxr_S;
  if (!S.baseRef) return S.fail(__webxr_C.E_NO_SESSION, "no session");
  // The player's tracking origin is placed at (x, y, z) in the game world, turned by yaw degrees around +Y
  // (counterclockwise seen from above). The offset space's origin, given in the base space, is the inverse placement.
  var a = yaw * Math.PI / 180, c = Math.cos(a), s = Math.sin(a), h = -a / 2;
  // inverse rotation R(-yaw) applied to -t
  var ix = -(c * x - s * z), iz = -(s * x + c * z);
  S.refSpace = S.baseRef.getOffsetReferenceSpace(new XRRigidTransform({ x: ix, y: -y, z: iz, w: 1 }, { x: 0, y: Math.sin(h), z: 0, w: Math.cos(h) }));
  S.origin = [x, y, z, yaw];
  return 0;
}
function __webxr_reference_space_get_origin() { return __webxr_S.origin.slice(); }
function __webxr_reference_space_get_bounds() {
  var r = __webxr_S.baseRef, out = [];
  if (r && r.boundsGeometry) for (var i = 0; i < r.boundsGeometry.length; i++) out.push(r.boundsGeometry[i].x, r.boundsGeometry[i].z);
  return out;
}

// input
function __webxr_input_count() { return __webxr_S.inputs.length; }
function __webxr_input_find(handedness) {
  var a = __webxr_S.inputs;
  for (var i = 0; i < a.length; i++) if (a[i].src.handedness === handedness) return i;
  return -1;
}
function __webxr_input_info(i, what) {
  var r = __webxr_S.inputs[i];
  if (!r) return what === 3 ? [] : (what === 1 || what === 2 ? "" : (what === 0 ? -1 : 0));
  switch (what) {
    case 0: return r.id;
    case 1: return r.src.handedness || "none";
    case 2: return r.src.targetRayMode;
    case 3: return Array.prototype.slice.call(r.src.profiles || []);
    case 4: return r.src.gripSpace ? 1 : 0;
    case 5: return r.src.hand ? 1 : 0;
    case 6: return r.src.gamepad ? 1 : 0;
    case 7: return r.ray ? 1 : 0;
    case 8: return r.grip ? 1 : 0;
  }
  return 0;
}
function __webxr_input_pose(i, grip, what) { var r = __webxr_S.inputs[i]; return __webxr_pick(r ? (grip ? r.grip : r.ray) : null, what); }
function __webxr_input_button(i, b, what) {
  var r = __webxr_S.inputs[i];
  if (!r) return 0;
  switch (what) {
    case 0: return r.pressed.length;
    case 1: return r.pressed[b] ? 1 : 0;
    case 2: return r.touched[b] ? 1 : 0;
    case 3: return r.values[b] || 0;
    case 4: return r.pressed[b] && !r.prev[b] ? 1 : 0;
    case 5: return !r.pressed[b] && r.prev[b] ? 1 : 0;
    case 6: return r.axes.length;
    case 7: return r.axes[b] || 0;
  }
  return 0;
}
function __webxr_input_haptic(i, intensity, ms) {
  var r = __webxr_S.inputs[i], S = __webxr_S;
  if (!r) return S.fail(__webxr_C.E_INVALID_HANDLE, "no input " + i);
  var g = r.src.gamepad, act = g && g.hapticActuators && g.hapticActuators[0];
  intensity = Math.max(0, Math.min(1, intensity));
  try {
    if (act && act.pulse) { act.pulse(intensity, ms); return 0; }
    if (g && g.vibrationActuator && g.vibrationActuator.playEffect) {
      g.vibrationActuator.playEffect("dual-rumble", { duration: ms, strongMagnitude: intensity, weakMagnitude: intensity });
      return 0;
    }
  } catch (e) { return S.fail(__webxr_C.E_FAILED, String(e)); }
  return S.fail(__webxr_C.E_NOT_SUPPORTED, "this input source has no haptics");
}
function __webxr_hand_joint_count(i) { var r = __webxr_S.inputs[i]; return r ? r.joints : 0; }
function __webxr_hand_joint(i, j, what) {
  var r = __webxr_S.inputs[i];
  if (what === 2) {   // every joint as [x, y, z, radius] * count
    var out = [];
    if (r && r.joints) for (var k = 0; k < r.joints; k++) out.push(r.jointMats[k * 16 + 12], r.jointMats[k * 16 + 13], r.jointMats[k * 16 + 14], r.jointRadii[k]);
    return out;
  }
  if (!r || !r.joints || j < 0 || j >= r.joints) return what === 3 ? 0 : [];
  var o = j * 16, m = r.jointMats;
  if (what === 0) return Array.prototype.slice.call(m, o, o + 16);
  if (what === 1) return [m[o + 12], m[o + 13], m[o + 14]];
  return r.jointRadii[j];
}

// hit tests (immersive-ar with the "hit-test" feature)
function __webxr_hit_test_create(kind, arg, cb) {
  var S = __webxr_S, s = S.session;
  if (!s) { S.post(cb, { success: 0, error: "no session", hit_test: -1 }); return S.fail(__webxr_C.E_NO_SESSION, "no session"); }
  if (!s.requestHitTestSource) { S.post(cb, { success: 0, error: "hit tests are not supported (ask for the hit-test feature in an immersive-ar session)", hit_test: -1 }); return S.fail(__webxr_C.E_NOT_SUPPORTED, "no hit tests"); }
  var p;
  try {
    if (kind === "viewer") {
      if (!S.viewerSpace) throw new Error("the viewer reference space is not available");
      p = s.requestHitTestSource({ space: S.viewerSpace });
    } else if (kind === "input") {
      var r = S.inputs[arg];
      if (!r) { S.post(cb, { success: 0, error: "no input " + arg, hit_test: -1 }); return S.fail(__webxr_C.E_INVALID_HANDLE, "no input " + arg); }
      p = s.requestHitTestSource({ space: r.src.targetRaySpace });
    } else if (kind === "transient") {
      if (!s.requestHitTestSourceForTransientInput) throw new Error("transient input hit tests are not supported");
      p = s.requestHitTestSourceForTransientInput({ profile: arg || "generic-touchscreen" });
    } else { S.post(cb, { success: 0, error: "unknown hit test kind " + kind, hit_test: -1 }); return S.fail(__webxr_C.E_INVALID_ARGUMENT, "unknown hit test kind " + kind); }
  } catch (e) { S.post(cb, { success: 0, error: String(e && e.message || e), hit_test: -1 }); return S.fail(__webxr_C.E_FAILED, String(e)); }
  var id = S.nextHandle++, rec = { id: id, kind: kind, source: null, results: [], raw: [], transient: kind === "transient" };
  S.hitTests[id] = rec;
  p.then(function (src) {
    if (S.hitTests[id] !== rec) { try { src.cancel(); } catch (e) {} S.post(cb, { success: 0, error: "destroyed before it was ready", hit_test: id }); return; }
    rec.source = src;
    S.post(cb, { success: 1, error: "", hit_test: id });
  }, function (e) {
    delete S.hitTests[id];
    S.post(cb, { success: 0, error: String(e && e.message || e), hit_test: id });
  });
  return id;
}
function __webxr_hit_test_exists(h) { return __webxr_S.hitTests[h] ? 1 : 0; }
function __webxr_hit_test_is_ready(h) { var r = __webxr_S.hitTests[h]; return r && r.source ? 1 : 0; }
function __webxr_hit_test_result_count(h) { var r = __webxr_S.hitTests[h]; return r ? r.results.length : 0; }
function __webxr_hit_test_result(h, k, what) { var r = __webxr_S.hitTests[h]; return __webxr_pick(r && r.results[k], what); }
function __webxr_hit_test_destroy(h) {
  var S = __webxr_S, r = S.hitTests[h];
  if (!r) return S.fail(__webxr_C.E_INVALID_HANDLE, "no hit test " + h);
  if (r.source) try { r.source.cancel(); } catch (e) {}
  delete S.hitTests[h];
  return 0;
}
function __webxr_hit_test_count() { return Object.keys(__webxr_S.hitTests).length; }

// anchors (the "anchors" feature)
function __webxr_anchor_track(promise, cb) {
  var S = __webxr_S, id = S.nextHandle++, rec = { id: id, anchor: null, pose: null, tracked: false };
  S.anchors[id] = rec;
  promise.then(function (anchor) {
    if (S.anchors[id] !== rec) { try { anchor.delete(); } catch (e) {} S.post(cb, { success: 0, error: "destroyed before it was ready", anchor: id }); return; }
    rec.anchor = anchor;
    S.post(cb, { success: 1, error: "", anchor: id });
  }, function (e) {
    delete S.anchors[id];
    S.post(cb, { success: 0, error: String(e && e.message || e), anchor: id });
  });
  return id;
}
function __webxr_anchor_check(cb) {
  var S = __webxr_S;
  if (!S.session) { S.post(cb, { success: 0, error: "no session", anchor: -1 }); return S.fail(__webxr_C.E_NO_SESSION, "no session"); }
  if (!S.frame) { S.post(cb, { success: 0, error: "call it from a step or draw event while the session runs", anchor: -1 }); return S.fail(__webxr_C.E_NOT_IN_FRAME, "not in an XR frame"); }
  if (!S.frame.createAnchor) { S.post(cb, { success: 0, error: "anchors are not supported (ask for the anchors feature)", anchor: -1 }); return S.fail(__webxr_C.E_NOT_SUPPORTED, "no anchors"); }
  return 0;
}
function __webxr_anchor_create(px, py, pz, qx, qy, qz, qw, cb) {
  var S = __webxr_S, c = __webxr_anchor_check(cb);
  if (c !== 0) return c;
  var p;
  try { p = S.frame.createAnchor(new XRRigidTransform({ x: px, y: py, z: pz, w: 1 }, { x: qx, y: qy, z: qz, w: qw }), S.refSpace); }
  catch (e) { S.post(cb, { success: 0, error: String(e && e.message || e), anchor: -1 }); return S.fail(__webxr_C.E_FAILED, String(e)); }
  return __webxr_anchor_track(p, cb);
}
function __webxr_anchor_create_from_hit(h, k, cb) {
  var S = __webxr_S, r = S.hitTests[h], c = __webxr_anchor_check(cb);
  if (c !== 0) return c;
  if (!r || !r.raw[k]) { S.post(cb, { success: 0, error: "hit test " + h + " has no result " + k + " this frame", anchor: -1 }); return S.fail(__webxr_C.E_INVALID_HANDLE, "no hit test result"); }
  if (!r.raw[k].createAnchor) { S.post(cb, { success: 0, error: "anchors are not supported (ask for the anchors feature)", anchor: -1 }); return S.fail(__webxr_C.E_NOT_SUPPORTED, "no anchors"); }
  var p;
  try { p = r.raw[k].createAnchor(); } catch (e) { S.post(cb, { success: 0, error: String(e && e.message || e), anchor: -1 }); return S.fail(__webxr_C.E_FAILED, String(e)); }
  return __webxr_anchor_track(p, cb);
}
function __webxr_anchor_exists(a) { return __webxr_S.anchors[a] ? 1 : 0; }
function __webxr_anchor_is_tracked(a) { var r = __webxr_S.anchors[a]; return r && r.anchor && r.tracked ? 1 : 0; }
function __webxr_anchor_pose(a, what) { var r = __webxr_S.anchors[a]; return __webxr_pick(r && r.pose, what); }
function __webxr_anchor_destroy(a) {
  var S = __webxr_S, r = S.anchors[a];
  if (!r) return S.fail(__webxr_C.E_INVALID_HANDLE, "no anchor " + a);
  if (r.anchor) try { r.anchor.delete(); } catch (e) {}
  delete S.anchors[a];
  return 0;
}
function __webxr_anchor_count() { return Object.keys(__webxr_S.anchors).length; }
