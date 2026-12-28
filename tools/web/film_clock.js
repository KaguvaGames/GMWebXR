// Test-only, injected first: with ?film=1 the page's clock stands still until __film.step(ms) lets one frame happen. A slow computer then
// makes the same film as a fast one.
(function () {
  "use strict";
  var now = 1000, on = false, queue = [], real = window.requestAnimationFrame.bind(window), began = performance.now.bind(performance), date = Date.now, id = 1e6;
  window.requestAnimationFrame = function (cb) { if (!on) return real(cb); queue.push([++id, cb]); return id; };
  var cancel = window.cancelAnimationFrame.bind(window);
  window.cancelAnimationFrame = function (i) { queue = queue.filter(function (q) { return q[0] !== i; }); cancel(i); };
  performance.now = function () { return on ? now : began(); };
  Date.now = function () { return on ? date.zero + now : date.call(Date); };
  window.__film = {
    start: function () { now = began(); date.zero = date.call(Date) - now; on = true; },
    step: function (ms) { now += ms; var q = queue; queue = []; q.forEach(function (c) { try { c[1](now); } catch (e) { console.error(String(e && e.stack || e)); } }); return q.length; }
  };
})();
