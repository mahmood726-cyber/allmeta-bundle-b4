"""Sensitivity S1 generator (PREREG): copy of sheafnma.simulate.generate_planted_network with noise SD = study SE.
Imported by trace_power.py and loc_networks.py; requires the snapshot on sys.path."""
import string
from sheafnma import simulate


def calibrated_generator(n_treatments, n_studies_per_edge, tau_inc, seed):
    """Copy of sheafnma.simulate.generate_planted_network; ONLY change: noise = N(0,1) * se (was N(0,1) * 0.05).
    RNG draw order is unchanged (noise draw, then se draw)."""
    rng = simulate.xoshiro128ss(seed)
    nodes = [string.ascii_uppercase[i] for i in range(n_treatments)]
    truth = {nd: -0.2 * i for i, nd in enumerate(nodes)}
    pairs = [(nodes[i], nodes[j]) for i in range(n_treatments) for j in range(i + 1, n_treatments)]
    planted_idx = int(rng() * len(pairs))
    edges = []
    for e_idx, (a, b) in enumerate(pairs):
        effects, ses = [], []
        for _ in range(n_studies_per_edge):
            z = simulate.normal_random(rng)
            se = 0.10 + rng() * 0.10
            effects.append(truth[a] - truth[b] + z * se)          # CHANGED: z * se instead of z * 0.05
            ses.append(se)
        w = [1.0 / s ** 2 for s in ses]; ws = sum(w)
        pe = sum(e * wi for e, wi in zip(effects, w)) / ws
        if e_idx == planted_idx:
            pe += tau_inc
        edges.append({"study": f"E{e_idx:02d}", "treat1": a, "treat2": b, "effect": pe, "se": (1.0 / ws) ** 0.5})
    return {"nodes": nodes, "edges": edges, "planted_edge_idx": planted_idx}
