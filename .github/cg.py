import re, sys, subprocess, collections, functools
SD = '/home/eferzo/tg/toolchain/swift/usr/bin/swift-demangle'

def load(path):
    names, objs, files = {}, {}, {}
    self_cost, inc, edges = collections.Counter(), collections.Counter(), collections.defaultdict(collections.Counter)
    ncalls = collections.Counter()
    fn = cfn = None; ob = cob = None; pending = None
    def ref(table, text):
        m = re.match(r'\((\d+)\)(?: (.*))?$', text)
        if not m: return text
        if m.group(2) is not None: table[m.group(1)] = m.group(2)
        return table.get(m.group(1), '?' + m.group(1))
    def positions(line):
        return line
    fobj = {}
    for line in open(path, errors='replace'):
        line = line.rstrip('\n')
        if not line: continue
        c = line[0]
        if c in '+-*0123456789':
            parts = line.split()
            cost = int(parts[1]) if len(parts) > 1 else 0
            if pending:
                edges[fn][pending] += cost; pending = None
            else:
                self_cost[fn] += cost
            continue
        if line.startswith('fn='): fn = ref(names, line[3:]); fobj.setdefault(fn, ob); continue
        if line.startswith('cfn='): cfn = ref(names, line[4:]); continue
        if line.startswith('calls='): pending = cfn; ncalls[cfn] += int(line[6:].split()[0]); continue
        if line.startswith('ob='): ob = ref(objs, line[3:]); continue
        if line.startswith('cob='): ref(objs, line[4:]); continue
        for p in ('fl=', 'fi=', 'fe=', 'cfi=', 'cfl='):
            if line.startswith(p): ref(files, line[len(p):]); break
    return self_cost, edges, ncalls, fobj

def clean(name):
    return re.sub(r"'\d+$", '', name)

def demangle(names):
    names = list(names)
    a = subprocess.run([SD, '-simplified'], input='\n'.join(names), capture_output=True, text=True).stdout.split('\n')
    b = subprocess.run(['c++filt'], input='\n'.join(a), capture_output=True, text=True).stdout.split('\n')
    return {n: re.sub(r'::h[0-9a-f]{16}', '', d) for n, d in zip(names, b)}

if __name__ == '__main__':
    path, mode = sys.argv[1], sys.argv[2]
    count = int(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3].isdigit() else 50
    s, e, n, o = load(path)
    total = sum(s.values())
    print(f'total {total:,}')
    if mode == 'self':
        rows = s.most_common(count); d = demangle([r[0] for r in rows])
        for k, v in rows: print(f'{100*v/total:5.2f}% {v:>12,} {n[k]:>9} {d[k][:170]}')
    elif mode == 'lib':
        c = collections.Counter()
        for k, v in s.items(): c[(o[k] or '?').split('/')[-1]] += v
        for k, v in c.most_common(12): print(f'{100*v/total:5.2f}% {k}')
    elif mode == 'inc':
        inc = {k: s[k] + sum(v for c, v in e[k].items() if c != k) for k in set(s) | set(e)}
        rows = sorted(inc.items(), key=lambda r: -r[1])[:count]; d = demangle([r[0] for r in rows])
        for k, v in rows: print(f'{100*v/total:5.2f}% {v:>12,} {n[k]:>9} {d[k][:170]}')
    elif mode in ('callers', 'callees'):
        pat = re.compile(sys.argv[4]); alln = set(s) | set(e); d = demangle(sorted(alln)); 
        hits = [k for k in alln if pat.search(d[k])]
        for h in sorted(hits, key=lambda h: -(s[h] + sum(e[h].values())))[:6]:
            print('==', d[h][:150], f'self {s[h]:,} inc {s[h]+sum(e[h].values()):,} calls {n[h]}')
            if mode == 'callees': rows = e[h].most_common(count)
            else: rows = collections.Counter({k: e[k][h] for k in e if h in e[k]}).most_common(count)
            for k, v in rows: print(f'   {100*v/total:5.2f}% {v:>12,} {d[k][:150]}')
