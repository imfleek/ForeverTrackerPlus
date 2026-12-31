# Finds Lua 5.2+ syntax that the game's Lua 5.1 cannot load (our tests run Lua 5.4, which accepts it).
# Checks: // (floor division), & | ~ << >> (bit operators), goto and ::labels::. Strings and comments are skipped.
# Also: a function may use at most 60 upvalues (local names of an outer function) in Lua 5.1, 255 in ours. Counted by luac.
# Also: no raw control bytes in a Lua file (the release packager loses some).
# Usage (from tests/): python -I lua51_check.py ..
import os, re, shutil, subprocess, sys

root = sys.argv[1] if len(sys.argv) > 1 else '..'
BAD = [(re.compile(r'//'), '// (use math.floor(a / b))'),
       (re.compile(r'<<|>>'), 'bit shift (use bit.lshift / bit.rshift)'),
       (re.compile(r'&'), '& (use bit.band)'),
       (re.compile(r'\|'), '| (use bit.bor)'),
       (re.compile(r'~(?!=)'), '~ (use bit.bxor / bit.bnot)'),
       (re.compile(r'\bgoto\b'), 'goto'),
       (re.compile(r'::[A-Za-z_]\w*::'), '::label::')]

def code_only(src):
    # blank out strings and comments, keep line breaks so line numbers stay right
    out, i, n = [], 0, len(src)
    def blank(s): return re.sub(r'[^\n]', ' ', s)
    while i < n:
        c = src[i]
        if src.startswith('--', i):
            m = re.match(r'--\[(=*)\[', src[i:])
            if m:
                end = src.find(']' + m.group(1) + ']', i)
                end = n if end < 0 else end + len(m.group(1)) + 2
            else:
                end = src.find('\n', i); end = n if end < 0 else end
            out.append(blank(src[i:end])); i = end
        elif c == '[' and re.match(r'\[(=*)\[', src[i:]):
            m = re.match(r'\[(=*)\[', src[i:])
            end = src.find(']' + m.group(1) + ']', i)
            end = n if end < 0 else end + len(m.group(1)) + 2
            out.append(blank(src[i:end])); i = end
        elif c in '"\'':
            j = i + 1
            while j < n and src[j] != c and src[j] != '\n':
                j += 2 if src[j] == '\\' else 1
            out.append(blank(src[i:j + 1])); i = j + 1
        else:
            out.append(c); i += 1
    return ''.join(out)

LUAC = next((p for p in map(shutil.which, ('texluac', 'luac5.4', 'luac')) if p), None)
MAX_UPVALUES = 60
def many_upvalues(path):
    """[(line, count)] of the functions over the limit (_ENV, which 5.1 does not have, is not counted)"""
    r = subprocess.run([LUAC, '-l', '-l', '-p', path], capture_output=True, text=True, encoding='utf-8', errors='replace')
    if r.returncode: return [(0, r.stderr.strip())]
    out, line = [], 0
    for block in re.split(r'^(?=(?:main|function) <)', r.stdout, flags=re.M):
        head = re.match(r'(?:main|function) <.*:(\d+),\d+>', block)
        count = re.search(r'(\d+) upvalues?\b', block)
        if head and count:
            n = int(count.group(1)) - (1 if re.search(r'^\t\d+\t_ENV\t', block, re.M) else 0)
            if n > MAX_UPVALUES: out.append((int(head.group(1)), '%d upvalues (the game allows %d)' % (n, MAX_UPVALUES)))
    return out

bad = 0
if not LUAC: print('note: no luac found, the upvalue limit is not checked')
for dirpath, dirs, files in os.walk(root):
    dirs[:] = [d for d in dirs if d not in ('tests', '.git', '.github', 'Libs', 'libs')]
    for f in files:
        if not f.endswith('.lua'): continue
        p = os.path.join(dirpath, f)
        src = open(p, 'rb').read().decode('utf-8', 'replace').replace('\r\n', '\n')
        # raw control bytes: the release packager drops some of them (the walking maps, 3.3.8 to 3.3.12). Write \001 instead
        raw = len(re.findall(r'[\x00-\x08\x0b-\x1f\x7f]', src))
        if raw: print('%s: %d raw control bytes (write them as \\ddd)' % (os.path.relpath(p, root), raw)); bad += 1
        for ln, line in enumerate(code_only(src).split('\n'), 1):
            for rx, what in BAD:
                if rx.search(line):
                    print('%s:%d: %s' % (os.path.relpath(p, root), ln, what)); bad += 1
        for ln, what in many_upvalues(p) if LUAC else []:
            print('%s:%d: %s' % (os.path.relpath(p, root), ln, what)); bad += 1
print('lua 5.1 check: clean' if bad == 0 else 'lua 5.1 check: %d problem(s)' % bad)
sys.exit(1 if bad else 0)
