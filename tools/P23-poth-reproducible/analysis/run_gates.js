// Runs the five archived gate runs (original, fixed, planted P1-P3) against reference/reference.json and writes
// results/results-*.json and results/gate-*.log.   node analysis/run_gates.js   (from the archive root)
"use strict";
const { spawnSync } = require("child_process"), fs = require("fs");
const runs = [["original", "app/original"], ["fixed", "app/fixed"], ["plant-P1", "app/fixed", "P1"], ["plant-P2", "app/fixed", "P2"], ["plant-P3", "app/fixed", "P3"]];
for (const [name, app, plant] of runs) {
  const a = ["analysis/harness.js", "--app", app, "--ref", "reference/reference.json", "--out", `results/results-${name}.json`].concat(plant ? ["--plant", plant] : []);
  const r = spawnSync(process.execPath, a, { encoding: "utf8" });
  fs.writeFileSync(`results/gate-${name}.log`, `$ node ${a.join(" ")}\n${r.stdout}${r.stderr}exit status ${r.status}\n`);
  console.log(name.padEnd(9), "exit", r.status, "|", r.stdout.trim().split("\n").pop());
}
