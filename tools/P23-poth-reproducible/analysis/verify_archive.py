"""Static archive verifier (Python 3 standard library only). Run from the archive root:  python analysis/verify_archive.py
Checks: (1) SHA-256 inventory equals SOURCE_SHA256.json; (2) every app snapshot file equals the git blob recorded in
app/source-manifest.json for its allmeta commit (git blob SHA-1 recomputed, no git needed); (3) the snapshots differ only in the
files the manifest lists as changed; (4) expected/paper_values.json equals the archived results summaries; (5) metadata files carry
the allmeta release and DOI; (6) text hygiene (no CR line endings in text files, no absolute user paths). Prints ARCHIVE PASS or fails."""
import hashlib, json, os, re, sys
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
fails = []
def check(ok, msg):
    if not ok: fails.append(msg)
J = lambda p: json.load(open(p, encoding="utf-8"))

pins = J("SOURCE_SHA256.json")
files = sorted(os.path.relpath(os.path.join(d, f), ".").replace(os.sep, "/") for d, ds, fs in os.walk(".") for f in fs)
files = [f for f in files if not re.match(r"^(\.git|\.validate-work)/", f) and f != "SOURCE_SHA256.json" and "__pycache__" not in f]
check(set(files) == set(pins), "inventory differs: extra %s missing %s" % (sorted(set(files) - set(pins))[:5], sorted(set(pins) - set(files))[:5]))
for f in pins:
    if os.path.exists(f):
        check(hashlib.sha256(open(f, "rb").read()).hexdigest() == pins[f], "sha256 mismatch " + f)

man = J("app/source-manifest.json")
blob = lambda b: hashlib.sha1(b"blob %d\0" % len(b) + b).hexdigest()
for snap, info in man["snapshots"].items():
    for rel, sha in info["files"].items():
        p = os.path.join("app", snap, rel)
        check(os.path.exists(p) and blob(open(p, "rb").read()) == sha, "%s/%s is not git blob %s of %s" % (snap, rel, sha, info["commit"]))
o, f_ = man["snapshots"]["original"]["files"], man["snapshots"]["fixed"]["files"]
changed = sorted(k for k in o if o[k] != f_.get(k))
check(changed == sorted(man["changed_files"]), "changed files %s != manifest %s" % (changed, man["changed_files"]))

exp = J("expected/paper_values.json")
for k in ("original", "fixed"):
    s = J("results/results-%s.json" % k)["summary"]
    check(s["passed"] == exp[k]["passed"] and s["checks"] == exp[k]["checks"], "results-%s.json counts differ from expected" % k)
for p in ("P1", "P2", "P3"):
    check(J("results/results-plant-%s.json" % p)["summary"]["gate"] == "FAIL", "planted %s did not fail in archived run" % p)

for m in ("CITATION.cff", ".zenodo.json", "README.md"):
    t = open(m, encoding="utf-8").read()
    check("v1.10.0" in t and "10.5281/zenodo.24515927" in t and "<ALLMETA" not in t, m + " lacks the allmeta release and DOI")
for f in files:
    if f.endswith((".md", ".R", ".js", ".py", ".json", ".cff", ".txt", ".log")):
        b = open(f, "rb").read()
        check(b"\r\n" not in b or f.startswith("app/"), "CRLF line endings in " + f)
        check(not re.search(rb"C:[\\/]+Users[\\/]+", b, re.I), "absolute user path in " + f)
if fails:
    print("ARCHIVE FAIL"); [print(" -", x) for x in fails[:30]]; sys.exit(1)
print("ARCHIVE PASS: %d files; %d snapshot files match their git blobs; expected counts and planted-defect failures confirmed" % (len(pins), sum(len(i["files"]) for i in man["snapshots"].values())))
