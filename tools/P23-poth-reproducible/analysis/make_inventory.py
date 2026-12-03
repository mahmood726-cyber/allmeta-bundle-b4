"""Write SOURCE_SHA256.json: SHA-256 of every archive file except .git/, .validate-work/ and the inventory itself.
python analysis/make_inventory.py   (from the archive root)"""
import hashlib, json, os, re
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
files = sorted(os.path.relpath(os.path.join(d, f), ".").replace(os.sep, "/") for d, ds, fs in os.walk(".") for f in fs)
files = [f for f in files if not re.match(r"^(\.git|\.validate-work)/", f) and f != "SOURCE_SHA256.json" and "__pycache__" not in f]
inv = {f: hashlib.sha256(open(f, "rb").read()).hexdigest() for f in files}
open("SOURCE_SHA256.json", "w", encoding="utf-8", newline="\n").write(json.dumps(inv, indent=1) + "\n")
print(len(inv), "files")
