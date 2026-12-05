# Finds Lua 5.2+ syntax that the game's Lua 5.1 cannot load (our tests run Lua 5.4, which accepts it).
# Checks: // (floor division), & | ~ << >> (bit operators), goto and ::labels::. Strings and comments are skipped.
# Usage (from tests/): python -I lua51_check.py ..
import os, re, sys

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

bad = 0
for dirpath, dirs, files in os.walk(root):
    dirs[:] = [d for d in dirs if d not in ('tests', '.git', '.github', 'Libs', 'libs')]
    for f in files:
        if not f.endswith('.lua'): continue
        p = os.path.join(dirpath, f)
        src = open(p, 'rb').read().decode('utf-8', 'replace').replace('\r\n', '\n')
        for ln, line in enumerate(code_only(src).split('\n'), 1):
            for rx, what in BAD:
                if rx.search(line):
                    print('%s:%d: %s' % (os.path.relpath(p, root), ln, what)); bad += 1
print('lua 5.1 check: clean' if bad == 0 else 'lua 5.1 check: %d problem(s)' % bad)
sys.exit(1 if bad else 0)
