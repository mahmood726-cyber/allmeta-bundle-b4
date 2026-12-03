"""P58 validation regressions for shared/transported-nma-v1.js.

1. P-scores used the Abramowitz-Stegun 7.1.26 normal CDF (error up to ~1.5e-7), so they differed from netmeta::netrank.
2. A study with more than one contrast (a multi-arm trial) was fitted as independent contrasts; the shared-arm
   correlation is not modelled by the solver, so such input must be refused.
3. The variance inflation used sei / sqrt(w + 1e-12); the documented inflation is sei / sqrt(w), and the guard changes the
   SE of a treatment that is connected only through a down-weighted study.
"""
import json
import math
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent.parent
NODE = shutil.which("node")
pytestmark = pytest.mark.skipif(NODE is None, reason="node not installed")

PRELUDE = (
    "const NMA=require('./shared/multiplicative-nma.js');"
    "const MC=require('./shared/ma-core.js');"
    "globalThis.AlmMultiplicativeNMA=NMA;globalThis.AlmMaCore=MC;"
    "const T=require('./shared/transported-nma-v1.js');"
)


def _run(body):
    r = subprocess.run([NODE, "-e", PRELUDE + body], capture_output=True, text=True, timeout=40, cwd=str(ROOT))
    assert r.returncode == 0, r.stdout + r.stderr
    return json.loads(r.stdout.strip().splitlines()[-1])


# Phi(x) to 16 digits (R: pnorm(c(-2, -0.5, 0.5, 1, 3)))
PHI = {-2.0: 0.022750131948179195, -0.5: 0.30853753872598688, 0.5: 0.69146246127401312,
       1.0: 0.84134474606854293, 3.0: 0.99865010196836990}


@pytest.mark.parametrize("x", sorted(PHI))
def test_normal_cdf_is_accurate(x):
    v = _run("console.log(JSON.stringify(T._phi(%r)));" % x)
    assert abs(v - PHI[x]) < 1e-14


def test_multi_arm_study_is_refused():
    o = _run(
        "const r=T.run({studies:[{cov:{age:50}},{cov:{age:60}},{cov:{age:70}}],"
        "rows:[{trtA:'A',trtB:'B',yi:0.2,sei:0.1,study:0},{trtA:'A',trtB:'C',yi:0.4,sei:0.1,study:0},"
        "{trtA:'A',trtB:'B',yi:0.25,sei:0.12,study:1},{trtA:'B',trtB:'C',yi:0.1,sei:0.11,study:2}],"
        "treatments:['A','B','C'],target:{age:60}});console.log(JSON.stringify({ok:r.ok,error:r.error||''}));"
    )
    assert o["ok"] is False and "multi-arm" in o["error"]


def test_variance_inflation_is_exact_for_small_weights():
    # S1, S2 identical A-B contrasts (Q = 0 -> tau2 = 0); C reached only through S3.
    o = _run(
        "const w=[0.4999985,0.4999985,3e-6];"
        "const rows=[{trtA:'A',trtB:'B',yi:0.2,sei:0.1,study:0},{trtA:'A',trtB:'B',yi:0.2,sei:0.1,study:1},"
        "{trtA:'A',trtB:'C',yi:0.5,sei:0.2,study:2}];"
        "const f=T.fit(rows,['A','B','C'],w);console.log(JSON.stringify({ok:f.ok,tau2:f.tau2,se:f.effects.C.se}));"
    )
    mean = (0.4999985 * 2 + 3e-6) / 3
    exact = 0.2 / math.sqrt(3e-6 / mean)
    assert o["ok"] and o["tau2"] == 0
    assert abs(o["se"] - exact) <= 1e-12 * exact


def test_target_outside_hull_is_refused_with_reason():
    # Target age 90 lies outside the studies' range (50-70): no entropy-balancing solution exists. With the exact variance
    # inflation the transported network is then not estimable, and the message must say why.
    o = _run(
        "const r=T.run({studies:[{cov:{age:50}},{cov:{age:60}},{cov:{age:70}}],"
        "rows:[{trtA:'A',trtB:'B',yi:0.2,sei:0.1,study:0},{trtA:'A',trtB:'C',yi:0.4,sei:0.1,study:1},"
        "{trtA:'B',trtB:'C',yi:0.1,sei:0.11,study:2}],"
        "treatments:['A','B','C'],target:{age:90}});console.log(JSON.stringify({ok:r.ok,error:r.error||''}));"
    )
    assert o["ok"] is False and "did not converge" in o["error"]
