// Test-only: a person in the tower, for the demo's test and its film. __pose(t) puts the emulated head and hands where they are after t seconds
// in the VR room. In the room's meters; the demo starts the player 1.4 m behind the middle.
(function () {
  "use strict";
  var START = [200, 330, 95, 120, 328], TURN = [58, 34, 25, 14, 9], AWAY = [0.30, 0.44, 0.60, 0.80, 1.02];
  function planet(i, t) { var a = (START[i] + TURN[i] * t) * Math.PI / 180; return [Math.cos(a) * AWAY[i], 1.3, -0.35 + Math.sin(a) * AWAY[i]]; }
  function sub(a, b) { return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]; }
  function mix(a, b, k) { return [0, 1, 2].map(function (i) { return a[i] + (b[i] - a[i]) * k; }); }
  function unit(a) { var l = Math.hypot(a[0], a[1], a[2]); return [a[0] / l, a[1] / l, a[2] / l]; }
  function cross(a, b) { return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]; }
  function soft(k) { k = Math.max(0, Math.min(1, k)); return k * k * (3 - 2 * k); }
  // the turn that makes -z look along d
  function facing(d) {
    var z = unit([-d[0], -d[1], -d[2]]), x = unit(cross([0, 1, 0], z)), y = cross(z, x), t = x[0] + y[1] + z[2], s;
    if (t > 0) { s = 0.5 / Math.sqrt(t + 1); return [(y[2] - z[1]) * s, (z[0] - x[2]) * s, (x[1] - y[0]) * s, 0.25 / s]; }
    if (x[0] > y[1] && x[0] > z[2]) { s = 2 * Math.sqrt(1 + x[0] - y[1] - z[2]); return [s / 4, (y[0] + x[1]) / s, (z[0] + x[2]) / s, (y[2] - z[1]) / s]; }
    if (y[1] > z[2]) { s = 2 * Math.sqrt(1 + y[1] - x[0] - z[2]); return [(y[0] + x[1]) / s, s / 4, (z[1] + y[2]) / s, (z[0] - x[2]) / s]; }
    s = 2 * Math.sqrt(1 + z[2] - x[0] - y[1]); return [(z[0] + x[2]) / s, (z[1] + y[2]) / s, s / 4, (x[1] - y[0]) / s];
  }
  function put(thing, at, look) { var q = facing(sub(look, at)); thing.position.set(at[0], at[1], at[2] - 1.4); thing.quaternion.set(q[0], q[1], q[2], q[3]); }
  function along(keys, t) {
    for (var i = 1; i < keys.length; i++) if (t < keys[i][0]) { var a = keys[i - 1], b = keys[i], k = soft((t - a[0]) / (b[0] - a[0])); return [mix(a[1], b[1], k), mix(a[2], b[2], k)]; }
    var e = keys[keys.length - 1]; return [e[1], e[2]];
  }
  // seconds, where the head is, what it looks at
  var HEAD = [[0, [-0.35, 1.62, 2.45], [0, 1.45, -1]], [3.4, [0.0, 1.62, 2.25], [0, 1.5, -1]], [5.6, [0.0, 1.6, 1.9], [0.1, 3.4, -1.6]], [7.2, [0.0, 1.6, 1.7], [0.35, 5.2, -1.4]],
    [9.4, [0.05, 1.6, 1.42], [0.25, 1.22, 0.1]], [11.4, [0.05, 1.6, 1.42], [0.3, 1.25, 0.2]], [12.4, [0.05, 1.6, 1.40], [0.06, 1.46, 0.85]], [14.9, [0.02, 1.6, 1.40], [0.08, 1.46, 0.85]],
    [15.8, [0.05, 1.6, 1.42], [0.5, 1.45, -0.6]], [17.4, [0.4, 1.6, 1.2], [0.7, 1.3, -0.4]], [19.8, [1.12, 1.62, -0.55], [0.05, 1.75, -2.1]], [21.6, [1.12, 1.62, -0.75], [0.1, 3.0, -2.7]],
    [24.0, [1.05, 1.62, -0.35], [2.3, 0.95, 0.45]], [25.2, [1.12, 1.6, -0.2], [2.3, 0.95, 0.45]], [28.0, [0.25, 1.6, 1.35], [0.05, 1.28, 0.0]], [29.6, [0.1, 1.6, 1.32], [0.02, 1.3, 0.1]],
    [30.6, [0.05, 1.6, 1.32], [0.05, 1.47, 0.85]], [33.0, [0.0, 1.6, 1.32], [0.05, 1.47, 0.85]], [35.0, [0.0, 1.66, 2.35], [0, 1.5, -1]], [38.0, [0.2, 1.68, 2.45], [0, 1.6, -1]]];
  var SATURN = 11.0, THROW = 15.35, HANDS = 26.5, EARTH = 29.6, OPEN = 33.0;
  window.__film_length = 38;
  window.__pose = function (t) {
    var dev = window.__xrdev, h = along(HEAD, t), head = h[0], ahead = unit(sub(h[1], h[0])), side = unit(cross(ahead, [0, 1, 0]));
    dev.stereoEnabled = t < 3.4;
    dev.fovy = 1.22;
    dev.primaryInputMode = t < HANDS ? "controller" : "hand";
    put(dev, head, h[1]);
    var flat = unit([ahead[0], 0, ahead[2]]), bob = Math.sin(t * 1.7) * 0.006;
    function rest(s) { return [head[0] + flat[0] * 0.42 + side[0] * s, 1.24 + bob * (s > 0 ? 1 : -1), head[2] + flat[2] * 0.42 + side[2] * s]; }
    var left = rest(-0.23), right = rest(0.23);
    var restLook = function (p, s) { return [p[0] + flat[0] - side[0] * s * 0.9, p[1] + 0.18, p[2] + flat[2] - side[2] * s * 0.9]; };
    var hand = t < HANDS ? dev.controllers : dev.hands;
    put(hand.left, left, restLook(left, -0.23));
    var at = right, look = restLook(right, 0.23), k, close = [0.05, 1.475, 0.86];
    function hold(from, to, off) {                       // brings what is held in front of the eyes
      var p = [close[0] + 0.05 * Math.sin((t - from) * 1.1), close[1] + 0.02 * Math.sin((t - from) * 1.7), close[2]], g = [0.19, 1.30, 1.08];
      return [g, p];
    }
    if (t > 9.4 && t < 17) {
      var aim = planet(4, t), wait = [0.24, 1.22, 1.02], b = hold(SATURN, THROW);
      k = soft((t - 9.6) / 0.9); at = mix(right, wait, k); look = mix(look, aim, k);
      if (t > SATURN) { k = soft((t - SATURN - 0.15) / 1.1); at = mix(wait, b[0], k); look = mix(planet(4, SATURN), b[1], k); }
      if (t > THROW - 0.35) { k = Math.min(1.25, Math.pow(Math.max(0, (t - THROW + 0.35) / 0.35), 1.6)); at = mix(b[0], [0.42, 1.40, 0.72], k); look = mix(b[1], [0.72, 1.62, 0.1], k); }
      if (t > THROW + 0.1) { k = soft((t - THROW - 0.1) / 1.3); at = mix([0.45, 1.41, 0.68], right, k); look = mix([0.78, 1.64, 0.0], restLook(right, 0.23), k); }
    }
    if (t > HANDS) {
      var e = planet(1, t), w = [0.17, 1.24, 0.92], c = hold(EARTH, OPEN);
      k = soft((t - HANDS - 0.9) / 1.4); at = mix(right, w, k); look = mix(look, e, k);
      if (t > EARTH) { k = soft((t - EARTH - 0.15) / 1.1); at = mix(w, c[0], k); look = mix(planet(1, EARTH), c[1], k); }
      if (t > OPEN + 0.4) { k = soft((t - OPEN - 0.4) / 1.4); at = mix(c[0], right, k); look = mix(c[1], restLook(right, 0.23), k); }
    }
    put(hand.right, at, look);
    if (t < HANDS) dev.controllers.right.updateButtonValue("trigger", t > SATURN && t < THROW ? 1 : 0);
    else dev.hands.right.updatePinchValue(t > EARTH && t < OPEN ? 1 : 0);
  };
  // for plan_demo.json: the right controller keeps pointing at planet i (its place is worked out from the time since the VR room opened)
  var aiming, seen = 0, log = console.log;
  console.log = function (m) { if (String(m).indexOf("GMXR-DEMO: VR room") >= 0) seen = performance.now(); return log.apply(console, arguments); };
  window.__film_aim = function (kind, i) {
    clearInterval(aiming);
    if (!kind) return;
    aiming = setInterval(function () { put(window.__xrdev[kind].right, [0.24, 1.22, 1.02], planet(i, (performance.now() - seen) / 1000)); }, 30);
  };
  // the words of the film
  var WORDS = [[0.2, 3.3, "One picture for each eye, as the headset shows them"], [3.9, 7.4, "A room to walk through in VR, made with GameMaker"], [8.6, 11.0, "Point at a planet and pull the trigger"], [11.4, 14.8, "It comes to your hand"], [15.2, 17.6, "Let go, and it flies back to its orbit"],
    [18.6, 25.0, "The light is baked: the whole tower is one draw call"], [27.2, 29.6, "Hands work too: pinch to take the Earth"], [34.2, 38, "GMWebXR: VR and AR for GameMaker's HTML5 export"]];
  var div;
  window.__words = function (t) {
    if (!div) { div = document.createElement("div"); div.style.cssText = "position:fixed;left:0;right:0;bottom:26px;text-align:center;font:500 27px 'Noto Sans','Segoe UI',sans-serif;color:#fff;text-shadow:0 0 6px #000,0 1px 10px #000,0 0 18px #000;z-index:200000;pointer-events:none"; document.body.appendChild(div); }
    var w = WORDS.find(function (w) { return t >= w[0] && t < w[1]; }); div.textContent = w ? w[2] : "";
    div.style.opacity = w ? Math.min(1, (t - w[0]) * 4, (w[1] - t) * 4 + (w[1] >= 38 ? 9 : 0)) : 0;
  };
})();
