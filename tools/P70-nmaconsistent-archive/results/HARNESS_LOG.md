# P70 harness log (what went wrong in the harness, in order; nothing here changes a protocol item)

- 2 Dec, before any tool run: R/reference.R first used `netmeta::pairwise` (pairwise is in meta) and then passed vectors without
  `data =` to `meta::pairwise()` for arm-level data sets; both failed inside build_network and were fixed (PREREG A4). A Python
  edit during that fix overwrote the constructed-network branch of build_network; caught at once by a parse error
  ("unexpected end of input"), repaired, and the references were rebuilt from scratch.
- R/reference.R first accumulated one data.frame per value and was very slow; changed to preallocated vectors (same output).
- The first 3.6-1 tool run was started with `--descriptive` into results/; it was stopped after 4 networks (no output written)
  and split into a primary run (results/) and a separate descriptive run (_tmp/desc -> results/descriptive.csv), because the
  descriptive calls take up to 120 s each on this machine. The primary run's calls are identical.
- R/score.R stopped on its first run (3.7-0) when a tool call had returned no value (`as.numeric(NULL)` has length 0);
  fixed to treat a missing value as NA (status from the call: error). No reference, tolerance, fixture or denominator changed.
- The descriptive calls (PREREG 6, A3) were first run inside run_tool.R with `setTimeLimit()`. That limit did not stop
  them: the package's own tryCatch() blocks catch the time-limit error, and a transient limit is then gone, so one call ran
  for more than 20 minutes. That run was stopped (no output written). R/descriptive.R now runs each call in its own R process
  (R/desc_one.R) and kills it 120 s after the process reports that R, netmeta, the package and the network are loaded (a
  ".ready" marker; the network fit is cached in _tmp/desc1 so that set-up is not counted); a set-up longer than 900 s is
  recorded as such. The calls and arguments are those of PREREG 6.
- R/descriptive.R stopped after writing results/descriptive.csv, at the last line (an escape error in the name of the timing file), so results/descriptive_timing.csv was not written; statuses (ok / error / timeout) are in descriptive.csv and the run log results/descriptive_run.log. The file name expression was fixed afterwards; the run was not repeated.
