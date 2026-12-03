"""Descriptive capability checks for the nma_pool ML-NMR engine. Not part of the N/N gate.
usage: python harness/capability.py <app-dir> <out.csv>"""
import csv, json, os, sys
app, out = sys.argv[1], sys.argv[2]
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(app, 'advanced-nma-pooling', 'src'))
import numpy as np
from nma_pool.data.builder import DatasetBuilder
from nma_pool.models.ml_nmr import MLNMRPooler
from nma_pool.models.spec import MLNMRSpec

nets = json.load(open('corpus/networks.json', encoding='utf-8'))
def pl(net, collapse=False, binary=False):
    st, ar, ou, ip, co = [], [], [], [], []
    for s in net['studies']:
        st.append(dict(study_id=s['study_id'], design='rct', year=2020, source_id=s['study_id'], rob_domain_summary='low'))
        for a in s['arms']:
            ar.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], treatment_id=a['trt'], n=a['n']))
            if s['ipd'] and not collapse:
                for i, (x, y) in enumerate(zip(a['x'], a['y'])):
                    ip.append(dict(study_id=s['study_id'], patient_id='%s%s%d' % (s['study_id'], a['arm_id'], i), arm_id=a['arm_id'], treatment_id=a['trt'],
                                   outcome_id='o', measure_type='continuous', outcome_value=y, covariates=dict(x=x)))
            elif s['ipd']:
                y = np.array(a['y']); x = np.array(a['x'])
                ou.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], outcome_id='o', measure_type='continuous', value=float(y.mean()), se=float(y.std(ddof=1) / np.sqrt(len(y)))))
                co.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], covariate_name='x', mean=float(x.mean()), sd=float(x.std(ddof=1)), n=a['n']))
            else:
                if binary:
                    ou.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], outcome_id='o', measure_type='binary', value=int(a['n'] / 3)))
                else:
                    ou.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], outcome_id='o', measure_type='continuous', value=a['value'], se=a['se']))
                co.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], covariate_name='x', mean=a['xmean'], sd=a['xsd'], n=a['n']))
    return dict(studies=st, arms=ar, outcomes_ad=ou, ipd=ip, ad_covariates=co)
def fit(p, **kw): return MLNMRPooler().fit(DatasetBuilder().from_payload(p), MLNMRSpec('o', 'T01', 'x', **kw))
rows = []
for nid in ('ml1', 'ml2', 'ml3'):
    a = fit(pl(nets[nid])); b = fit(pl(nets[nid], collapse=True))
    dev = max(abs(a.treatment_effects[t] - b.treatment_effects[t]) for t in a.treatment_effects)
    dev = max(dev, max(abs(a.interaction_effects[t] - b.interaction_effects[t]) for t in a.interaction_effects), abs(a.beta_main - b.beta_main))
    rows.append(dict(check='ipd_equals_arm_summaries', net=nid, result='max_abs_diff=%.3e' % dev))
try:
    fit(pl(nets['ag1'], binary=True)); r = 'fitted'
except Exception as e:
    r = 'refused: ' + type(e).__name__
rows.append(dict(check='binary_outcome', net='ag1', result=r))
a = fit(pl(nets['ml1'])); b = fit(pl(nets['ml1']), random_effects=True)
rows.append(dict(check='random_effects_true_changes_estimate', net='ml1', result='%s; warning=%s' % (a.treatment_effects == b.treatment_effects and 'no' or 'yes', any('fixed-effects' in w for w in b.warnings))))
with open(out, 'w', newline='', encoding='utf-8') as fh:
    w = csv.DictWriter(fh, fieldnames=['check', 'net', 'result'], lineterminator='\n'); w.writeheader(); w.writerows(rows)
for r in rows: print(r)
