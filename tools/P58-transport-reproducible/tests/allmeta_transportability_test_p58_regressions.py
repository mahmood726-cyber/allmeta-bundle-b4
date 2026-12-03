"""P58 validation regressions for shared/transportability-v1.js.

The slope p-value comes from the module's local Student-t CDF. Its continued fraction stopped at a relative change of
3e-7, so p-values were off by up to ~4e-9 against R pt() (29 of 1784 checks in the P58 validation archive). For df = 1
and df = 2 the t CDF has closed forms, which make an exact reference here.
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


def _tcdf(t, df):
    body = "const T=require('./shared/transportability-v1.js');console.log(JSON.stringify(T._tcdf(%r,%r)));" % (t, df)
    r = subprocess.run([NODE, "-e", body], capture_output=True, text=True, timeout=40, cwd=str(ROOT))
    assert r.returncode == 0, r.stderr
    return json.loads(r.stdout.strip())


@pytest.mark.parametrize("t", [0.3, 1.3, 2.7, 6.0])
def test_tcdf_df1_matches_closed_form(t):
    assert abs(_tcdf(t, 1) - (0.5 + math.atan(t) / math.pi)) < 1e-12


@pytest.mark.parametrize("t", [0.3, 1.3, 2.7, 6.0])
def test_tcdf_df2_matches_closed_form(t):
    assert abs(_tcdf(t, 2) - (0.5 + t / (2 * math.sqrt(2 + t * t)))) < 1e-12
