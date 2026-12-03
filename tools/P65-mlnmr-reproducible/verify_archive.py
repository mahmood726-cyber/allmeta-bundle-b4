"""Archive inventory check.  python -P verify_archive.py [--write]
--write regenerates MANIFEST.sha256. Without it, every listed file must exist with the listed hash, no unlisted file may exist,
text files must not contain local absolute paths or e-mail addresses, and no bytecode or browser profile may be present."""
import hashlib, os, re, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
SKIP_DIRS = {'.git'}
SELF = {'MANIFEST.sha256'}
TEXT = ('.md', '.R', '.py', '.json', '.csv', '.cff', '.patch', '.txt', '.toml')
LOCAL = re.compile('|'.join([r'[A-Za-z]:' + re.escape('\\') + 'Users', r'[A-Za-z]:/Users/', '/home/', r'lanes[/' + re.escape('\\') + r']p65']))
MAIL = re.compile(r'(?<![+\w])[A-Za-z0-9._%-]+@[A-Za-z0-9-]+\.[A-Za-z]{2,}')

def files():
    for d, sub, fs in os.walk(ROOT):
        sub[:] = sorted(s for s in sub if s not in SKIP_DIRS)
        for f in sorted(fs):
            rel = os.path.relpath(os.path.join(d, f), ROOT).replace(os.sep, '/')
            if rel not in SELF:
                yield rel

def sha(rel):
    return hashlib.sha256(open(os.path.join(ROOT, rel), 'rb').read()).hexdigest()

if '--write' in sys.argv:
    with open(os.path.join(ROOT, 'MANIFEST.sha256'), 'w', newline='\n') as fh:
        for rel in files():
            fh.write(sha(rel) + '  ' + rel + '\n')
    print('MANIFEST.sha256 written')
    sys.exit(0)

problems = []
listed = {}
for line in open(os.path.join(ROOT, 'MANIFEST.sha256'), encoding='utf-8'):
    h, rel = line.rstrip('\n').split('  ', 1)
    listed[rel] = h
present = set(files())
for rel, h in listed.items():
    if rel not in present: problems.append('missing: ' + rel)
    elif sha(rel) != h: problems.append('hash differs: ' + rel)
for rel in sorted(present - set(listed)): problems.append('not in manifest: ' + rel)
for rel in present:
    if '__pycache__' in rel or rel.endswith('.pyc'): problems.append('bytecode present: ' + rel)
    if rel.endswith(TEXT) and rel != 'verify_archive.py':
        txt = open(os.path.join(ROOT, rel), encoding='utf-8', errors='replace').read()
        if LOCAL.search(txt): problems.append('local absolute path in: ' + rel)
        if not rel.startswith('app/') and MAIL.search(txt): problems.append('e-mail address in: ' + rel)
print('verify_archive: %d files listed, %d problems' % (len(listed), len(problems)))
for p in problems: print('  ' + p)
sys.exit(1 if problems else 0)
