"""Localisation study networks (PREREG L1, L2) with the snapshot's own generator and the snapshot's own edge residuals.
python -E -B harness/loc_networks.py <snapshot_dir> <out.json>
L1 = sheafnma.simulate.generate_planted_network; L2 = the calibrated copy in trace_power.py (noise SD = SE).
Cells: n_treatments in {4,6,8} x tau_inc in {0.5,1.0}, n_studies_per_edge = 5, seeds 1-200 pre-registered, 1-50 run (PREREG A6)."""
import json, os, sys
snap, out = sys.argv[1], sys.argv[2]
N_SEEDS = int(sys.argv[3]) if len(sys.argv) > 3 else 200   # PREREG A6: 50 used (runtime)
sys.path.insert(0, os.path.abspath(snap))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sheafnma import simulate, core
from calibrated_gen import calibrated_generator
nets = []
for design, gen in (("L1", simulate.generate_planted_network), ("L2", calibrated_generator)):
    for nt in (4, 6, 8):
        for tau in (0.5, 1.0):
            for seed in range(1, N_SEEDS + 1):
                net = gen(n_treatments=nt, n_studies_per_edge=5, tau_inc=tau, seed=seed)
                r = core.edge_residuals(net).tolist()
                nets.append({"design": design, "n_treat": nt, "tau": tau, "seed": seed, "planted": net["planted_edge_idx"],
                             "edges": [{"treat1": e["treat1"], "treat2": e["treat2"], "effect": e["effect"], "se": e["se"]}
                                       for e in net["edges"]], "app_resid": r})
with open(out, "w", encoding="utf-8", newline="\n") as fh:
    json.dump(nets, fh)
print("wrote", len(nets), "networks")
