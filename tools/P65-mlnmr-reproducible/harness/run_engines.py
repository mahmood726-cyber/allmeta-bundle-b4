"""Runs both packages' own engines over corpus/networks.json and writes one long CSV.
usage: python harness/run_engines.py <app-dir> <out.csv> [plant]
plant: re_diag (engine-level defect in E4), bias_sign (engine-level defect in E2)."""
import csv, json, math, os, random, sys, warnings
app, out = sys.argv[1], sys.argv[2]
plant = sys.argv[3] if len(sys.argv) > 3 else ''
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(app, 'advanced-nma-pooling', 'src'))
sys.path.insert(0, os.path.join(app, 'bias-adjusted-nma-adv', 'src'))
import numpy as np
import scipy
assert sys.version_info[:2] == (3, 13) and np.__version__ == '2.4.4' and scipy.__version__ == '1.17.1', 'version mismatch'
from nma_pool.data.builder import DatasetBuilder
from nma_pool.models.core_ad import ADNMAPooler
from nma_pool.models.bias_adjusted import BiasAdjustedNMAPooler
from nma_pool.models.ml_nmr import MLNMRPooler
from nma_pool.models.spec import ModelSpec, BiasAdjustedSpec, MLNMRSpec
import bias_nma_adv.model as bm
from bias_nma_adv.model import AdvancedBiasAdjustedNMAPooler
from bias_nma_adv.data import EvidenceDataset
from bias_nma_adv.multiarm import fit_multiarm_gls, ContrastRow

if plant == 're_diag':
    bm._random_effects_block = lambda size, tau2: np.eye(int(size)) * float(tau2)
elif plant == 'bias_sign':
    _orig = BiasAdjustedNMAPooler._build_design_matrix
    BiasAdjustedNMAPooler._build_design_matrix = staticmethod(lambda **kw: -_orig(**kw))

nets = json.load(open('corpus/networks.json', encoding='utf-8'))
rows = []
def put(tier, engine, net, case, q, label, v, status='ok'):
    rows.append(dict(tier=tier, engine=engine, net=net, case=case, quantity=q, label=label,
                     value='' if v is None else repr(float(v)), status=status))
def refused(tier, engine, net, case, e):
    put(tier, engine, net, case, 'REFUSED', type(e).__name__, None, str(e).replace('\n', ' ').replace(',', ';')[:160])

def payload(net, force_rct=False):
    st, ar, ou = [], [], []
    for s in net['studies']:
        st.append(dict(study_id=s['study_id'], design='rct' if force_rct else s['design'], year=2020, source_id=s['study_id'], rob_domain_summary='low'))
        for a in s['arms']:
            ar.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], treatment_id=a['trt'], n=a['n']))
            r = dict(study_id=s['study_id'], arm_id=a['arm_id'], outcome_id='o', measure_type=net['measure'], value=a['value'])
            if net['measure'] == 'continuous': r['se'] = a['se']
            ou.append(r)
    return dict(studies=st, arms=ar, outcomes_ad=ou)
def ds1(net, force_rct=False): return DatasetBuilder().from_payload(payload(net, force_rct))
def ds2(net, force_rct=False):
    d = EvidenceDataset()
    for s in net['studies']:
        d.add_study(s['study_id'], 'rct' if force_rct else s['design'])
        for a in s['arms']:
            d.add_arm(s['study_id'], a['arm_id'], a['trt'], a['n'])
            d.add_outcome_ad(s['study_id'], a['arm_id'], 'o', net['measure'], a['value'], a.get('se'))
    return d
def plain(re): return AdvancedBiasAdjustedNMAPooler(hksj=False, down_weight=False, random_effects=re, exact_binomial=False)

def e1(net, ref, re):
    f = ADNMAPooler().fit(ds1(net, True), ModelSpec('o', net['measure'], ref, random_effects=re))
    return dict(eff=f.treatment_effects, se=f.treatment_ses, tau=f.tau)
def e2(net, ref, re, sd):
    f = BiasAdjustedNMAPooler().fit(ds1(net), BiasAdjustedSpec('o', net['measure'], ref, random_effects=re, reference_design='rct', bias_prior_sd=sd))
    e = dict(f.treatment_effects); s = dict(f.treatment_ses)
    e['nrs'] = f.design_bias_effects.get('nrs'); s['nrs'] = f.design_bias_ses.get('nrs')
    return dict(eff=e, se=s, tau=f.tau)
def e4(net, ref, re, sd=1.0, force=False):
    f = plain(re).fit(ds2(net, force), 'o', ref, reference_design='rct', bias_prior_sd=sd)
    e = dict(f.treatment_effects); s = dict(f.treatment_ses)
    if 'nrs' in f.design_biases: e['nrs'] = f.design_biases['nrs']; s['nrs'] = f.design_biases_ses['nrs']
    tv = list(f.taus.values())
    return dict(eff=e, se=s, tau=tv[0] if tv else 0.0)
def e5(netid, ref, model):
    rs = [ContrastRow(r['study'], r['t1'], r['t2'], float(r['est']), float(r['se']))
          for r in csv.DictReader(open(os.path.join('results', 'pairwise', netid + '.csv'), encoding='utf-8'))]
    f = fit_multiarm_gls(rs, reference_treatment=ref, model=model)
    eff, se = {}, {}
    for t in f.treatments:
        if t != ref: eff[t], se[t] = f.effect_vs_reference(t)
    return dict(eff=eff, se=se, tau=math.sqrt(f.tau2))
def emit(tier, engine, net, case, fit, ref, want_se=True, want_tau=False):
    for t, v in fit['eff'].items():
        if t == ref: continue
        put(tier, engine, net, case, 'effect', t, v)
        if want_se: put(tier, engine, net, case, 'se', t, fit['se'][t])
    if want_tau: put(tier, engine, net, case, 'tau', '-', fit['tau'])
def guarded(tier, engine, net, case, fn, *a, **k):
    try:
        emit(tier, engine, net, case, fn(), *a, **k)
    except Exception as e:
        refused(tier, engine, net, case, e)

def armrev(net):
    n = json.loads(json.dumps(net))
    for s in n['studies']:
        k = len(s['arms'])
        for i, a in enumerate(s['arms']): a['arm_id'] = 'a%02d' % (k - i)
    return n
def studyperm(net):
    n = json.loads(json.dumps(net))
    rng = random.Random(6500); ids = [s['study_id'] for s in n['studies']]; p = ids[:]; rng.shuffle(p)
    for s, new in zip(n['studies'], p): s['study_id'] = new
    n['studies'] = n['studies'][::-1]
    return n
def t4(engine, net, model, fn):
    ref = net['reference']; nid = net['id']
    try:
        base = fn(net, ref)
    except Exception as e:
        refused('T4', engine, nid, model + '_base', e); return
    for tr, g in (('armrev', armrev), ('studyperm', studyperm)):
        try: f = fn(g(net), ref)
        except Exception as e: refused('T4', engine, nid, model + '_' + tr, e); continue
        for t in base['eff']:
            if t == ref: continue
            put('T4', engine, nid, model + '_' + tr, 'effect', t, f['eff'][t] - base['eff'][t])
            put('T4', engine, nid, model + '_' + tr, 'se', t, f['se'][t] - base['se'][t])
    trts = sorted({a['trt'] for s in net['studies'] for a in s['arms']})
    nr = [t for t in trts if t != ref]; ref2 = nr[0]
    try: f = fn(net, ref2)
    except Exception as e: refused('T4', engine, nid, model + '_refchange', e); return
    for t in nr:
        d = f['eff'][ref] + base['eff'][ref2] if t == ref2 else f['eff'][t] - (base['eff'][t] - base['eff'][ref2])
        put('T4', engine, nid, model + '_refchange', 'effect', t, d)
    put('T4', engine, nid, model + '_refchange', 'se', ref2, f['se'][ref] - base['se'][ref2])

def ml_payload(net):
    st, ar, ou, ip, co = [], [], [], [], []
    for s in net['studies']:
        st.append(dict(study_id=s['study_id'], design='rct', year=2020, source_id=s['study_id'], rob_domain_summary='low'))
        for a in s['arms']:
            ar.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], treatment_id=a['trt'], n=a['n']))
            if s['ipd']:
                for i, (x, y) in enumerate(zip(a['x'], a['y'])):
                    ip.append(dict(study_id=s['study_id'], patient_id='%s%s%d' % (s['study_id'], a['arm_id'], i), arm_id=a['arm_id'], treatment_id=a['trt'],
                                   outcome_id='o', measure_type='continuous', outcome_value=y, covariates=dict(x=x)))
            else:
                ou.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], outcome_id='o', measure_type='continuous', value=a['value'], se=a['se']))
                co.append(dict(study_id=s['study_id'], arm_id=a['arm_id'], covariate_name='x', mean=a['xmean'], sd=a['xsd'], n=a['n']))
    return dict(studies=st, arms=ar, outcomes_ad=ou, ipd=ip, ad_covariates=co)

for nid, net in nets.items():
    tags, ref = net['tags'], net['reference']
    if 'T1' in tags:
        guarded('T1', 'E1', nid, 'common', lambda: e1(net, ref, False), ref)
        guarded('T1', 'E4', nid, 'common', lambda: e4(net, ref, False, force=True), ref)
        guarded('T1', 'E5', nid, 'common', lambda: e5(nid, ref, 'fixed'), ref)
        guarded('T2', 'E5', nid, 'gdl', lambda: e5(nid, ref, 'random'), ref, want_tau=True)
        guarded('T2', 'E1', nid, 'reml', lambda: e1(net, ref, True), ref, want_tau=True)
        guarded('T2', 'E4', nid, 'reml', lambda: e4(net, ref, True, force=True), ref, want_se=False, want_tau=True)
        try:  # descriptive only: E4 random-effects SE carries a Kenward-Roger style term, outside the gate
            f = e4(net, ref, True, force=True)
            for t, v in f['se'].items():
                if t != ref: put('D2', 'E4', nid, 'reml', 'se', t, v)
        except Exception as e:
            refused('D2', 'E4', nid, 'reml', e)
    if 'T3' in tags:
        for sd in (0.25, 1):
            for re in (False, True):
                case = '%s_sd%s' % ('reml' if re else 'fixed', sd)
                guarded('T3', 'E2', nid, case, lambda: e2(net, ref, re, sd), ref, want_tau=re)
                guarded('T3', 'E4', nid, case, lambda: e4(net, ref, re, sd), ref, want_se=not re, want_tau=re)
        guarded('T3x', 'E2', nid, 'fixed_sd10000', lambda: e2(net, ref, False, 1e4), ref)
        guarded('T3x', 'E4', nid, 'fixed_sd10000', lambda: e4(net, ref, False, 1e4), ref)
        guarded('T3x', 'E2', nid, 'reml_sd10000', lambda: e2(net, ref, True, 1e4), ref, want_se=False, want_tau=True)
        guarded('T3x', 'E4', nid, 'reml_sd10000', lambda: e4(net, ref, True, 1e4), ref, want_se=False, want_tau=True)
    if 'T4' in tags:
        t4('E1', net, 'fixed', lambda n, r: e1(n, r, False))
        t4('E4', net, 'fixed', lambda n, r: e4(n, r, False, force=True))
        t4('E1', net, 'reml', lambda n, r: e1(n, r, True))
        t4('E2', net, 'fixed', lambda n, r: e2(n, r, False, 1.0))
        t4('E2', net, 'reml', lambda n, r: e2(n, r, True, 1.0))
        t4('E4', net, 'biasfixed', lambda n, r: e4(n, r, False, 1.0))
    if 'T5' in tags:
        try:
            f = MLNMRPooler().fit(DatasetBuilder().from_payload(ml_payload(net)), MLNMRSpec('o', ref, 'x'))
            for t, v in f.treatment_effects.items():
                if t == ref: continue
                put('T5', 'E3', nid, 'ml', 'd', t, v); put('T5', 'E3', nid, 'ml', 'd_se', t, f.treatment_ses[t])
                put('T5', 'E3', nid, 'ml', 'beta', t, f.interaction_effects[t]); put('T5', 'E3', nid, 'ml', 'beta_se', t, f.interaction_ses[t])
            put('T5', 'E3', nid, 'ml', 'gamma', '-', f.beta_main); put('T5', 'E3', nid, 'ml', 'gamma_se', '-', f.beta_main_se)
        except Exception as e:
            refused('T5', 'E3', nid, 'ml', e)
with open(out, 'w', newline='', encoding='utf-8') as fh:
    w = csv.DictWriter(fh, fieldnames=['tier', 'engine', 'net', 'case', 'quantity', 'label', 'value', 'status'], lineterminator='\n')
    w.writeheader(); w.writerows(rows)
print('engine rows', len(rows), 'refused', sum(r['quantity'] == 'REFUSED' for r in rows))
