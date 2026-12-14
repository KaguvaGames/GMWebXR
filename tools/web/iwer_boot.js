// Test-only: installs Meta's Immersive Web Emulation Runtime (IWER) as navigator.xr before the game loads, with an
// emulated Meta Quest 3 and a tiny synthetic environment (a floor at y = 0 of the emulator's space) for AR hit tests.
// Injected after iwer.min.js by tools/web/xr_cdp.mjs ("inject" in the plan). window.__xrdev is the device, for steps.
// Options (URL query): ?xr_device=quest2|quest3|questpro  ?xr_stereo=0  ?xr_fbo=W,H  ?xr_pause_window=1 (see below)
(function () {
  "use strict";
  if (!window.IWER) { console.log("IWER-BOOT: IWER missing"); return; }
  var q = new URLSearchParams(location.search);
  var cfg = { quest2: IWER.metaQuest2, quest3: IWER.metaQuest3, questpro: IWER.metaQuestPro }[q.get("xr_device") || "quest3"];
  var dev = new IWER.XRDevice(cfg, { stereoEnabled: q.get("xr_stereo") !== "0" });

  function FloorEnvironment(device) {
    this.version = "gmwebxr-test-floor";
    this.planesVisible = false; this.boundingBoxesVisible = false; this.meshesVisible = false;
    this._canvas = document.createElement("canvas");
    this._canvas.width = 2; this._canvas.height = 2;
    this.hitTests = 0;
  }
  FloorEnvironment.prototype.render = function () {};
  FloorEnvironment.prototype.loadEnvironment = function () {};
  FloorEnvironment.prototype.loadDefaultEnvironment = function () { return Promise.resolve(); };
  Object.defineProperty(FloorEnvironment.prototype, "environmentCanvas", { get: function () { return this._canvas; } });
  Object.defineProperty(FloorEnvironment.prototype, "trackedPlanes", { get: function () { return new Set(); } });
  Object.defineProperty(FloorEnvironment.prototype, "trackedMeshes", { get: function () { return new Set(); } });
  FloorEnvironment.prototype.deleteAll = function () {};
  FloorEnvironment.prototype.computeDepthBuffer = function () { return null; };
  // rayMatrix: the ray in global space (origin = translation, direction = -Z axis). Hit: the plane y = 0.
  FloorEnvironment.prototype.computeHitTestResults = function (m) {
    this.hitTests++;
    var ox = m[12], oy = m[13], oz = m[14], dx = -m[8], dy = -m[9], dz = -m[10];
    if (dy > -1e-6) return [];
    var t = -oy / dy;
    if (t < 0) return [];
    var r = new Float32Array(16);
    // a pose on the floor: Y up (plane normal), identity rotation
    r[0] = 1; r[5] = 1; r[10] = 1; r[15] = 1;
    r[12] = ox + dx * t; r[13] = 0; r[14] = oz + dz * t;
    return [r];
  };
  dev.installSEM(FloorEnvironment);
  dev.installRuntime({ forceInstall: true });
  window.__xrdev = dev;

  // ?xr_fbo=W,H : act like a real headset, where XRWebGLLayer.framebuffer is its own framebuffer (not the canvas) with
  // its own size. The layer gets an FBO of W x H, viewports are its two halves, and after every XR frame its pixels
  // are copied (readPixels) to an overlay 2D canvas so screenshots show what the headset would show.
  var fbo = q.get("xr_fbo");
  if (fbo) {
    var fw = parseInt(fbo.split(",")[0], 10), fh = parseInt(fbo.split(",")[1], 10);
    var L = IWER.XRWebGLLayer.prototype, sim = null, overlay = null;
    var protoBind = WebGLRenderingContext.prototype.bindFramebuffer;
    function make(gl) {
      var f = gl.createFramebuffer(), t = gl.createTexture(), d = gl.createRenderbuffer();
      var prevFb = gl.getParameter(gl.FRAMEBUFFER_BINDING), prevTex = gl.getParameter(gl.TEXTURE_BINDING_2D),
          prevRb = gl.getParameter(gl.RENDERBUFFER_BINDING);
      gl.bindTexture(gl.TEXTURE_2D, t);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, fw, fh, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.bindRenderbuffer(gl.RENDERBUFFER, d);
      gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT16, fw, fh);
      protoBind.call(gl, gl.FRAMEBUFFER, f);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0);
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, d);
      console.log("IWER-BOOT: simulated XR framebuffer " + fw + "x" + fh + " status " + gl.checkFramebufferStatus(gl.FRAMEBUFFER));
      protoBind.call(gl, gl.FRAMEBUFFER, prevFb);
      gl.bindTexture(gl.TEXTURE_2D, prevTex);
      gl.bindRenderbuffer(gl.RENDERBUFFER, prevRb);
      return { fb: f, gl: gl, pixels: new Uint8Array(fw * fh * 4), frames: 0 };
    }
    Object.defineProperty(L, "framebuffer", { get: function () { if (!sim) sim = make(this.context); return sim.fb; } });
    Object.defineProperty(L, "framebufferWidth", { get: function () { return fw; } });
    Object.defineProperty(L, "framebufferHeight", { get: function () { return fh; } });
    var gv = L.getViewport;
    L.getViewport = function (view) {
      var r = gv.call(this, view);
      var right = view.eye === "right";
      return { x: right ? fw / 2 : 0, y: 0, width: r.width > 0 ? fw / 2 : 0, height: fh };
    };
    // copy the FBO to the overlay after the page's frame callbacks
    var rafProto = IWER.XRSession.prototype, rq = rafProto.requestAnimationFrame;
    rafProto.requestAnimationFrame = function (cb) {
      var xrSession = this;
      return rq.call(this, function (t, frame) {
        cb(t, frame);
        if (!sim) return;
        var gl = sim.gl, prev = gl.getParameter(gl.FRAMEBUFFER_BINDING);
        protoBind.call(gl, gl.FRAMEBUFFER, sim.fb);
        gl.readPixels(0, 0, fw, fh, gl.RGBA, gl.UNSIGNED_BYTE, sim.pixels);
        protoBind.call(gl, gl.FRAMEBUFFER, prev);
        if (!overlay) {
          overlay = document.createElement("canvas");
          overlay.width = fw; overlay.height = fh;
          overlay.style.cssText = "position:fixed;left:0;top:0;width:100vw;height:100vh;z-index:100000;pointer-events:none";
          document.body.appendChild(overlay);
        }
        if (overlay.__session !== xrSession) {
          // a new session: show the overlay; in AR, a grey checkerboard stands in for the camera image behind it
          var session = xrSession;
          overlay.__session = session;
          overlay.style.display = "block";
          overlay.style.background = session.environmentBlendMode === "opaque" ? "none"
            : "repeating-conic-gradient(#8a8f96 0% 25%, #6d7178 0% 50%) 0 0 / 80px 80px";
          session.addEventListener("end", function () { if (overlay.__session === session) overlay.style.display = "none"; });
        }
        if (++sim.frames % 4 !== 1) return;   // readback is slow in SwiftShader: show every 4th frame
        var c = overlay.getContext("2d"), img = c.createImageData(fw, fh), row = fw * 4;
        for (var y = 0; y < fh; y++) img.data.set(sim.pixels.subarray((fh - 1 - y) * row, (fh - y) * row), y * row);
        c.putImageData(img, 0, 0);
      });
    };
    dev.__fboSim = function () { return sim ? { frames: sim.frames } : null; };
  }

  // ?xr_pause_window=1 : like the Quest browser, window.requestAnimationFrame stops firing while an immersive session
  // runs (the callbacks are held and run once it ends).
  if (q.get("xr_pause_window") === "1") {
    var wr = window.requestAnimationFrame.bind(window), held = [];
    window.requestAnimationFrame = function (cb) {
      var s = dev.activeSession;
      // IWER drives its own emulated frames through window.requestAnimationFrame: let those through
      if (s && cb !== s[IWER.P_SESSION].onDeviceFrame) { held.push(cb); return 0; }
      return wr(cb);
    };
    setInterval(function () {
      if (!dev.activeSession && held.length) { var h = held; held = []; h.forEach(function (cb) { wr(cb); }); }
    }, 50);
  }
  console.log("IWER-BOOT: " + dev.name + " installed, IWER " + (IWER.VERSION || ""));
})();
