# Compares a packed addon folder with the repository: every .lua, .xml, .toc and picture must have the same bytes
# (only the line ends may differ). The release packager once dropped every other byte 1 from the walking maps (3.3.8 to
# 3.3.12). Run by .github/workflows/release.yml on a trial pack, before anything is uploaded.
# Usage: python -I tests/check_packed.py <packed ForeverTrackerPlus folder> [repository folder]
import os, sys

packed = sys.argv[1]
repo = sys.argv[2] if len(sys.argv) > 2 else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KINDS = ('.lua', '.xml', '.toc', '.tga', '.blp', '.ttf', '.ogg')

def read(p):
    b = open(p, 'rb').read()
    return b.replace(b'\r\n', b'\n') if p.endswith(('.lua', '.xml', '.toc')) else b

def files(root):
    out = set()
    for d, dirs, names in os.walk(root):
        rel = os.path.relpath(d, root).replace('\\', '/')
        if rel == '.': dirs[:] = [x for x in dirs if x not in ('tests', '.git', '.github', '.release', '.claude')]
        out |= {(n if rel == '.' else rel + '/' + n) for n in names if n.endswith(KINDS)}
    return out

ours, theirs = files(repo), files(packed)
bad = ['missing: ' + f for f in sorted(ours - theirs)] + ['not ours: ' + f for f in sorted(theirs - ours)]
bad += ['changed: ' + f for f in sorted(ours & theirs) if read(os.path.join(repo, f)) != read(os.path.join(packed, f))]
for b in bad[:20]: print('::error::packed addon, ' + b if os.environ.get('GITHUB_ACTIONS') else 'packed addon, ' + b)
print('packed addon: %d files checked, %d wrong' % (len(ours), len(bad)))
sys.exit(1 if bad or len(ours) < 100 else 0)
