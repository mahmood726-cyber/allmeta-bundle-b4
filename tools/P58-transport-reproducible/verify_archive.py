"""Archive inventory check.  python -I verify_archive.py [--write]
--write regenerates MANIFEST.sha256 and SOURCE_SHA256; without it, every listed file must exist with the listed hash, no
unlisted file may exist, text files must not contain local absolute paths or e-mail addresses, and no browser profile or
PDF may be present."""
import hashlib, os, re, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
SKIP_DIRS = {'.git'}
SELF = {'MANIFEST.sha256'}
TEXT = ('.md', '.R', '.cjs', '.js', '.html', '.json', '.csv', '.py', '.cff', '.patch', '.txt', '.stan')
LOCAL = re.compile(r'([A-Za-z]:\\\\?Users\\\\?|/home/|[CF]:/Users/|lanes[\\/]p58)')
EMAIL = re.compile(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}')
EMAIL_OK = {'noreply@anthropic.com'}   # commit trailer convention, not personal data
SOURCES = {'app/original/allmeta/': 'allmeta 080d997494be06627abbb9a34b787bde2e2f08bc',
           'app/fixed/allmeta/': 'allmeta branch f1000/p58-transport 4cc2dcf (local, not pushed)',
           'app/original/metaTransportEngine/': 'metaTransportEngine 07dce3aa0fe2cbfa7c46a4679958a4ca8f183101',
           'app/fixed/metaTransportEngine/': 'metaTransportEngine branch f1000/p58-transport ffff02a (local, not pushed)'}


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
    with open(os.path.join(ROOT, 'SOURCE_SHA256'), 'w', newline='\n') as fh:
        for rel in files():
            for pre, src in SOURCES.items():
                if rel.startswith(pre):
                    fh.write('%s  %s  (%s)\n' % (sha(rel), rel, src))
    with open(os.path.join(ROOT, 'MANIFEST.sha256'), 'w', newline='\n') as fh:
        for rel in files():
            fh.write(sha(rel) + '  ' + rel + '\n')
    print('SOURCE_SHA256 and MANIFEST.sha256 written')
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
for rel in sorted(present - set(listed)):
    if rel != 'COMMIT': problems.append('not in manifest: ' + rel)
for rel in present:
    low = rel.lower()
    if low.endswith('.pdf'): problems.append('PDF present: ' + rel)
    if 'edge' in low and 'profile' in low or '/default/preferences' in low: problems.append('browser profile file: ' + rel)
    if rel.endswith(TEXT) and rel != 'verify_archive.py':
        txt = open(os.path.join(ROOT, rel), encoding='utf-8', errors='replace').read()
        if LOCAL.search(txt): problems.append('local absolute path in: ' + rel)
        mails = set(EMAIL.findall(txt)) - EMAIL_OK
        if mails: problems.append('e-mail address in %s: %s' % (rel, ', '.join(sorted(mails))))
print('verify_archive: %d files listed, %d problems' % (len(listed), len(problems)))
for p in problems: print('  ' + p)
sys.exit(1 if problems else 0)
