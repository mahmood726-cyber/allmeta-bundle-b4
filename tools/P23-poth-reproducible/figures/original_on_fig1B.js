// What the ORIGINAL page (app/original, allmeta 1cb3f84) shows for the Figure 1B input, run in Node as in analysis/harness.js.
//   node figures/original_on_fig1B.js > figures/original_on_fig1B.json
"use strict";
const fs = require("fs"), path = require("path"), vm = require("vm");
const text = "68.4, ISDN\n62.7, Nitroglycerin\n66.2, nitroprusside\n36.3, rhBNP\n4O.4, Urapidil\n26, placebo";
const out = {};
for (const snap of ["original", "fixed"]) {
  const page = path.join("app", snap, "poth", "index.html"), html = fs.readFileSync(page, "utf8"), els = {};
  const el = (id) => (els[id] = { value: "", innerHTML: "", _l: {}, addEventListener(t, f) { (this._l[t] = this._l[t] || []).push(f); } });
  ["data", "out", "btn-run", "btn-example"].forEach(el);
  const ctx = vm.createContext({ document: { readyState: "complete", getElementById: (id) => els[id] || null, querySelectorAll: () => [], addEventListener() {} } });
  ctx.window = ctx; const re = /<script\b([^>]*)>([\s\S]*?)<\/script>/g; let m;
  while ((m = re.exec(html))) { const s = (m[1].match(/src="([^"]+)"/) || [])[1]; vm.runInContext(s ? fs.readFileSync(path.resolve(path.dirname(page), s), "utf8") : m[2], ctx); }
  els.data.value = text; els.data._l.input.forEach((f) => f());
  out[snap] = els.out.innerHTML.replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim();
}
console.log(JSON.stringify({ input: text, page_text: out }, null, 1));
