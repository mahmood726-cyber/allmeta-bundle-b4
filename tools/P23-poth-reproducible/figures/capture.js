// Figure capture for paper 23: the real POTH page (archive snapshot app/fixed) in headless Microsoft Edge, driven over the
// DevTools protocol. Serves the snapshot on 127.0.0.1, types the worked-example values into the page's textarea exactly as a
// user would paste them, fires the page's own input handler and screenshots. Only #hub-back (floating hub link) is hidden.
//   node figures/capture.js <msedge.exe> <snapshot dir> <out dir>
"use strict";
const http = require("http"), fs = require("fs"), path = require("path"), { spawn } = require("child_process"), os = require("os");
const [EDGE, ROOT, OUT] = process.argv.slice(2).map((p, i) => (i ? path.resolve(p) : p));
const TYPES = { ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8" };
const CASES = [
  { file: "fig1A", text: "68.4, ISDN\n62.7, Nitroglycerin\n66.2, nitroprusside\n36.3, rhBNP\n40.4, Urapidil\n26, placebo" },
  { file: "fig1B", text: "68.4, ISDN\n62.7, Nitroglycerin\n66.2, nitroprusside\n36.3, rhBNP\n4O.4, Urapidil\n26, placebo" },
];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
(async () => {
  const srv = http.createServer((q, s) => {
    const p = path.join(ROOT, decodeURIComponent(new URL(q.url, "http://x").pathname));
    if (!p.startsWith(ROOT) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { s.writeHead(404); return s.end(); }
    s.writeHead(200, { "Content-Type": TYPES[path.extname(p)] || "application/octet-stream" }); fs.createReadStream(p).pipe(s);
  }).listen(0, "127.0.0.1");
  await new Promise((r) => srv.once("listening", r));
  const port = srv.address().port, prof = fs.mkdtempSync(path.join(os.tmpdir(), "p23-edge-"));
  const edge = spawn(EDGE, ["--headless=new", "--disable-gpu", "--no-first-run", "--no-default-browser-check", "--remote-debugging-port=0",
    "--user-data-dir=" + prof, "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
  let wsUrl = null, buf = "";
  edge.stderr.on("data", (d) => { buf += d; const m = buf.match(/DevTools listening on (ws:\/\/\S+)/); if (m) wsUrl = m[1]; });
  for (let i = 0; i < 100 && !wsUrl; i++) await sleep(100);
  if (!wsUrl) throw new Error("Edge did not start");
  const browser = new WebSocket(wsUrl); await new Promise((r) => (browser.onopen = r));
  let id = 0; const pend = {};
  browser.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && pend[m.id]) { pend[m.id](m); delete pend[m.id]; } };
  const send = (method, params = {}, sessionId) => new Promise((r) => { const i = ++id; pend[i] = r; browser.send(JSON.stringify({ id: i, method, params, sessionId })); });
  const { result: { targetId } } = await send("Target.createTarget", { url: "about:blank" });
  const { result: { sessionId } } = await send("Target.attachToTarget", { targetId, flatten: true });
  const S = (m, p) => send(m, p, sessionId).then((r) => { if (r.error) throw new Error(m + ": " + r.error.message); return r.result; });
  await S("Page.enable"); await S("Runtime.enable");
  await S("Emulation.setDeviceMetricsOverride", { width: 1100, height: 900, deviceScaleFactor: 3, mobile: false });
  await S("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: "light" }] });
  const version = (await send("Browser.getVersion")).result.product;
  const log = { edge: version, url: `http://127.0.0.1/poth/index.html`, viewport: "1100 CSS px, deviceScaleFactor 3", shots: [] };
  for (const c of CASES) {
    await S("Page.navigate", { url: `http://127.0.0.1:${port}/poth/index.html` }); await sleep(1500);
    const ev = await S("Runtime.evaluate", { returnByValue: true, expression: `(() => {
      document.getElementById('hub-back').style.display = 'none';
      const t = document.getElementById('data'); t.value = ${JSON.stringify(c.text)};
      t.dispatchEvent(new Event('input', { bubbles: true }));
      return { out: document.getElementById('out').innerText, build: (window.AlmBuildInfo || {}).sha };
    })()` });
    await sleep(400);
    const m = (await S("Runtime.evaluate", { returnByValue: true, expression: `(() => { const r = document.querySelector('main').getBoundingClientRect(); return [r.x, r.y, r.width, r.height]; })()` })).result.value;
    const shot = await S("Page.captureScreenshot", { format: "png", captureBeyondViewport: true, clip: { x: m[0], y: m[1], width: m[2], height: m[3], scale: 1 } });
    fs.writeFileSync(path.join(OUT, c.file + ".png"), Buffer.from(shot.data, "base64"));
    log.shots.push({ file: c.file + ".png", input: c.text, page_text: ev.result.value.out, build_sha: ev.result.value.build });
  }
  fs.writeFileSync(path.join(OUT, "capture_log.json"), JSON.stringify(log, null, 1) + "\n");
  console.log("captured", log.shots.map((s) => s.file).join(", "), "with", version);
  browser.close(); edge.kill(); srv.close();
})().catch((e) => { console.error(e); process.exit(1); });
