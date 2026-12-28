// Runs the GMWebXR HTML5 export in headless Edge (or Chrome) and collects the console.
//   node tools/web/xr_cdp.mjs <url> <outdir> <plan.json>
// plan.json: {"timeout": ms, "inject": ["file.js", ...], "pre": [steps], "steps": [steps]}
//   inject: scripts added before any page script runs (Page.addScriptToEvaluateOnNewDocument), e.g. the WebXR
//           emulator bundle (tools/web/iwer/iwer_boot.js) that installs a fake headset.
// Steps:
//   {"wait": ms}
//   {"eval": "js"}                     result to console.txt (awaits promises)
//   {"click": [x, y]}                  real mouse click (counts as a user gesture), CSS pixels
//   {"key": "Enter", "code": "Enter", "keyCode": 13}   key press held 300 ms
//   {"shot": "name"}                   screenshot -> name.png
//   {"until": "text", "timeout": ms}   wait until a console line contains text
//   {"film": seconds, "every": n}      with ?film=1 (film_clock.js) and film_demo.js: plays the person's visit, 30 pictures a second, and
//                                      keeps every n-th as film/0000.jpg... ("every": 0 keeps none; "at": {"name": seconds} keeps name.png)
//   {"cdp": ["Domain.method", {params}]}
// Writes <outdir>/console.txt.
import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

const [url, out, planFile] = process.argv.slice(2);
const plan = JSON.parse(fs.readFileSync(planFile, "utf8"));
const planDir = path.dirname(path.resolve(planFile));
fs.mkdirSync(out, { recursive: true });
const port = 9500 + Math.floor(Math.random() * 400);
const profile = path.join(out, "profile_" + Date.now());
const browser = process.env.XR_BROWSER || "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe";
const proc = spawn(browser, [
  "--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`, "--no-first-run",
  ...(process.env.XR_GPU ? ["--use-angle=d3d11"] : ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"]), "--ignore-gpu-blocklist", "--mute-audio", "--hide-scrollbars",
  "--window-size=1280,720", "about:blank"], { stdio: "ignore" });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const logs = [];
const save = () => fs.writeFileSync(path.join(out, "console.txt"), logs.join("\n") + "\n");
setTimeout(() => { logs.push("[timeout] whole run"); save(); proc.kill(); process.exit(1); }, plan.timeout || 180000);
let target;
for (let i = 0; i < 300 && !target; i++) {
  await sleep(200);
  try { target = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === "page"); } catch {}
}
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((r) => ws.addEventListener("open", r));
let id = 0; const pending = new Map();
ws.addEventListener("message", (m) => {
  const msg = JSON.parse(m.data);
  if (msg.id && pending.has(msg.id)) { pending.get(msg.id)(msg); pending.delete(msg.id); }
  if (msg.method === "Runtime.consoleAPICalled")
    logs.push(`[${msg.params.type}] ` + msg.params.args.map((a) => a.value ?? a.description ?? "").join(" "));
  if (msg.method === "Runtime.exceptionThrown")
    logs.push("[exception] " + (msg.params.exceptionDetails.exception?.description || msg.params.exceptionDetails.text));
});
const send = (method, params = {}) => new Promise((r) => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const mouse = (type, x, y) => send("Input.dispatchMouseEvent", { type, x, y, button: "left", clickCount: 1 });

async function run(steps) {
  if (process.env.XR_TRACE) console.error("run", steps.length);
  for (const s of steps) {
    if (s.wait) await sleep(s.wait);
    if (s.cdp) {
      const r = await send(s.cdp[0], s.cdp[1] || {});
      if (r.error) logs.push(`[cdp-error] ${s.cdp[0]}: ${JSON.stringify(r.error)}`);
    }
    if (s.eval) {
      const r = await send("Runtime.evaluate", { expression: s.eval, awaitPromise: true, returnByValue: true, userGesture: !!s.gesture });
      logs.push("[eval] " + JSON.stringify(r.result?.result?.value ?? r.result?.exceptionDetails?.exception?.description ?? r.result?.exceptionDetails?.text));
    }
    if (s.click) { await mouse("mouseMoved", ...s.click); await sleep(50); await mouse("mousePressed", ...s.click); await sleep(300); await mouse("mouseReleased", ...s.click); }
    if (s.key) {
      const k = { key: s.key, code: s.code || s.key, windowsVirtualKeyCode: s.keyCode || 0, nativeVirtualKeyCode: s.keyCode || 0 };
      await send("Input.dispatchKeyEvent", { type: "rawKeyDown", ...k }); await sleep(s.hold || 300);
      await send("Input.dispatchKeyEvent", { type: "keyUp", ...k });
    }
    if (s.until) {
      const t0 = Date.now();
      while (!logs.some((l) => l.includes(s.until)) && Date.now() - t0 < (s.timeout || 60000)) await sleep(200);
      if (!logs.some((l) => l.includes(s.until))) logs.push(`[timeout] waiting for "${s.until}"`);
    }
    if (s.shot) {
      const r = await send("Page.captureScreenshot", { format: "png" });
      if (r.result?.data) fs.writeFileSync(path.join(out, s.shot + ".png"), Buffer.from(r.result.data, "base64"));
    }
    if (s.film) {
      const dir = path.join(out, "film"), at = Object.entries(s.at || {});
      fs.mkdirSync(dir, { recursive: true });
      let kept = 0;
      for (let i = 0; i < s.film * 30; i++) {
        const t = i / 30;
        const r = await send("Runtime.evaluate", { expression: `__pose(${t}); __words(${t}); __film.step(1000 / 60); __film.step(1000 / 60)`, returnByValue: true });
        if (r.result?.exceptionDetails) { logs.push("[error] film: " + (r.result.exceptionDetails.exception?.description || r.result.exceptionDetails.text)); break; }
        const name = at.find(([, sec]) => Math.round(sec * 30) === i)?.[0], keep = s.every && i % s.every === 0;
        if (!name && !keep) continue;
        const p = await send("Page.captureScreenshot", keep ? { format: "jpeg", quality: 92 } : { format: "png" });
        if (!p.result?.data) continue;
        fs.writeFileSync(keep ? path.join(dir, String(kept++).padStart(4, "0") + ".jpg") : path.join(out, name + ".png"), Buffer.from(p.result.data, "base64"));
      }
    }
    save();
  }
}

if (process.env.XR_TRACE) console.error("target", target.url);
await send("Runtime.enable"); await send("Page.enable");
if (process.env.XR_TRACE) console.error("enabled");
await send("Emulation.setDeviceMetricsOverride", { width: 1280, height: 720, deviceScaleFactor: 1, mobile: false });
for (const f of plan.inject || [])
  await send("Page.addScriptToEvaluateOnNewDocument", { source: fs.readFileSync(path.resolve(planDir, f), "utf8") });
await run(plan.pre || []);
await send("Page.navigate", { url });
await run(plan.steps || []);
save();
ws.close();
proc.kill();
process.exit(0);
