"""Measure code coverage (line and branch) and functional coverage of the AXI downsizer with Verilator.

  python run_cov.py [--seeds 1,2,3] [--only name,name] [--jobs 3] [--out FILE] [--regress FILE] [--report]

It builds the configurations of run_sim.py and the two builds of TEST-020 with --coverage-line, runs them, and merges all
runs. --report skips the runs and reads the data of the last ones again.
Code coverage: one point is one line block or one branch (if, else, case item) of an RTL file. Continuous assignments
have no points, so the numbers do not cover their terms. Its count is the sum over all instances,
configurations and seeds, because one configuration never holds all generate branches.
Functional coverage: the counters COV-001 to COV-004 of the logs, for the configurations of FUNC, all seeds together. A
bin that the design cannot reach is in UNREACHABLE with its reason; it is listed in the report and not counted.
The exit code is 0 when every run passed and no reachable functional bin is empty. Code coverage has no target.
"""
import argparse, os, re, sys
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
import run_sim as rs

FUNC = ['CFG-AXI4-DEF', 'CFG-AXI3-DEF', 'CFG-AXI3-IL4']
SPLIT = {'split_axi4_def': {}, 'split_axi3_max': {'S_W': 1024, 'M_W': 8, 'LMAX': 16}}
# (configuration, pattern of the bin name, reason)
LEN = 'a burst opens only while no lane has an open burst, so this queue holds at most one entry (proved, run_formal.py)'
ATTR = ('a lane takes a request only when its splitter has room, and the splitter keeps a request until its data are stored. '
        'Not proved: checked to a bounded depth, and the highest occupancy is in the logs')
UNREACHABLE = [('CFG-AXI3-.*', r'COV-002 fifo .*u_len_fifo (both|full)', LEN),
               ('CFG-AXI3-.*', r'COV-002 fifo .*gen_lane.*u_attr_fifo full', ATTR)]


def data(*p):
    return os.path.join(rs.WORK, 'coverage', *p)


def run_one(name, seeds):
    """Build one configuration with coverage and run it. Return [(name, seed, ok)]."""
    flags = ['--coverage-line']
    if name in SPLIT:
        exe, log = rs.compile_tb('cov_' + name, 'tb_dns_split', rs.TB + [os.path.join(rs.HERE, 'tb_dns_split.sv')], SPLIT[name], False, flags)
        seeds = seeds[:1]
    else:
        exe, log = rs.compile_tb('cov_' + name, 'tb_dns', rs.TB + [os.path.join(rs.VERIF, 'env', 'tb_dns.sv')], rs.CONFIGS[name], False, flags)
    if not exe:
        print(log[-1500:])
        return [(name, 0, False, 'BUILD FAILED')]
    res = []
    for s in seeds:
        tag = '%s_seed%d' % (name, s)
        dat = data(tag + '.dat')
        if os.path.exists(dat):
            os.remove(dat)
        ok, out = rs.run(exe, 'cov_' + tag, s, extra=['+verilator+coverage+file+' + dat.replace(os.sep, '/')])
        with open(data(tag + '.txt'), 'w') as f:
            f.write(out)
        n = sum(1 for x in out.splitlines() if x.startswith('TEST-') and ' PASS ' in x)
        cyc = next((x for x in out.splitlines() if x.startswith('cycles')), '')
        res.append((name, s, ok and os.path.exists(dat), '%d tests passed, %s' % (n, cyc)))
    return res


def code_points():
    """{(file, line, column, kind, comment): count} of the RTL files, summed over all data files."""
    pts = defaultdict(int)
    for x in sorted(os.listdir(data())):
        if not x.endswith('.dat'):
            continue
        with open(data(x), encoding='utf-8', errors='replace') as f:
            for ln in f:
                m = re.match(r"C '(.*)' (\d+)$", ln.rstrip('\n'))
                if not m:
                    continue
                k = dict(p.split('\x02', 1) for p in m.group(1).split('\x01') if '\x02' in p)
                src = k.get('f', '').replace('\\', '/')
                if '/rtl/' not in src or '000_Common' in src:
                    continue
                kind = 'line' if k.get('o') == 'block' else 'branch'
                pts[(os.path.basename(src), int(k.get('l', 0)), int(k.get('n', 0)), kind, k.get('o', ''))] += int(m.group(2))
    return pts


def func_bins(name, seeds):
    """{bin name: count} of one configuration, all seeds together. Only bins that AXI allows are listed."""
    axi3 = rs.CONFIGS[name].get('PROFILE') == 3
    lanes = rs.CONFIGS[name].get('IL_DEPTH', 2) if axi3 else 1
    b = defaultdict(int)
    for s in seeds:
        with open(data('%s_seed%d.txt' % (name, s))) as f:
            for ln in f:
                m = re.match(r'COV-001 (\w+)\s+(\w+)\s+(\w+) slot0 (.*) \| other slot (.*)', ln)
                if m:
                    for slot, t in (('slot0', m.group(4)), ('other', m.group(5))):
                        for g, v in re.findall(r'(len[\d+-]+)=(\d+)', t):
                            legal = {'FIXED': g != 'len17+', 'WRAP': g == 'len2-16', 'INCR': g != 'len17+' or not axi3}[m.group(2)]
                            if legal:
                                b['COV-001 %s %s %s %s %s' % (*m.group(1, 2, 3), slot, g)] += int(v)
                            elif int(v):
                                raise SystemExit('illegal request in the stimulus: ' + ln)
                m = re.match(r'COV-002 (fifo|fsm) (\S+) (.*)', ln)
                if m:
                    path = re.sub(r'^.*u_dut\.|\.u_chk$|gen_axi3\.gen_store\.', '', m.group(2))
                    for g, v in re.findall(r'(\S+)=(\d+)', m.group(3)):
                        if g != 'max':
                            b['COV-002 %s %s %s' % (m.group(1), path, g)] += int(v)
                m = re.match(r'COV-003 first=(\d) R pairs (.*) \| B pairs (.*)', ln)
                if m:
                    for ch, t in (('R', m.group(2)), ('B', m.group(3))):
                        for j, v in enumerate(t.split()):
                            b['COV-003 %s %s then %d' % (ch, m.group(1), j)] += int(v)
                m = re.match(r'COV-004 write IDs in flight (.*), stream switches inside a burst (\d+)', ln)
                if m and axi3:
                    for g, v in re.findall(r'(\d):(\d+)', m.group(1)):
                        if int(g) <= lanes:
                            b['COV-004 %s write IDs' % g] += int(v)
                    if int(m.group(2)):
                        raise SystemExit('COV-004: stream switch inside a burst')
    return b


def line(r):
    return '%-14s seed %d %s  %s' % (r[0], r[1], 'PASS' if r[2] else 'FAIL', r[3])


def report(seeds, runs):
    out = ['Coverage of the AXI downsizer. Made by tests/run_cov.py, seeds %s.' % ','.join(map(str, seeds)), '']
    bad = [r for r in runs if not r[2]]
    out.append('Runs: %d, failed: %d %s' % (len(runs), len(bad), bad or ''))
    pts = code_points()
    out += ['', 'Code coverage (points hit / points, all configurations merged)', '%-34s %14s %14s' % ('File', 'line', 'branch')]
    tot = defaultdict(lambda: [0, 0])
    for f in sorted({k[0] for k in pts}):
        row = []
        for kind in ('line', 'branch'):
            v = [c for k, c in pts.items() if k[0] == f and k[3] == kind]
            row.append('%d/%d' % (sum(c > 0 for c in v), len(v)))
            tot[kind][0] += sum(c > 0 for c in v)
            tot[kind][1] += len(v)
        out.append('%-34s %14s %14s' % (f, *row))
    out.append('%-34s %14s %14s' % ('Total', *('%d/%d' % tuple(tot[k]) for k in ('line', 'branch'))))
    miss = sorted(k for k, c in pts.items() if c == 0)
    out += ['', 'Code points not hit: %d' % len(miss)] + ['  %s:%d column %d %s %s' % k for k in miss]
    empty = 0
    out += ['', 'Functional coverage (bins hit / reachable bins)']
    lines = []
    for n in FUNC:
        if not os.path.exists(data('%s_seed%d.txt' % (n, seeds[0]))):
            continue
        b = func_bins(n, seeds)
        why = {k: r for k in b for c, p, r in UNREACHABLE if re.fullmatch(c, n) and re.fullmatch(p, k)}
        for k in why:
            if b[k]:
                raise SystemExit('%s: the bin "%s" is listed as unreachable and was hit' % (n, k))
        for g in ('COV-001', 'COV-002 fsm', 'COV-002 fifo', 'COV-003', 'COV-004'):
            v = {k: c for k, c in b.items() if k.startswith(g) and k not in why}
            if v:
                x = sum(1 for k in why if k.startswith(g))
                out.append('%-14s %-13s %4d/%-4d%s' % (n, g, sum(c > 0 for c in v.values()), len(v), '  %d unreachable' % x if x else ''))
        for k, c in b.items():
            if c == 0 and k not in why:
                lines.append('  %s: %s' % (n, k)); empty += 1
        lines += ['  %s: %s is unreachable: %s' % (n, k, r) for k, r in why.items()]
    out += ['', 'Reachable functional bins not hit: %d' % empty] + [x for x in lines if 'unreachable' not in x]
    out += ['', 'Unreachable functional bins, not counted'] + [x for x in lines if 'unreachable' in x]
    return '\n'.join(out) + '\n', not bad and not empty


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--seeds', default='1')
    ap.add_argument('--only', default='')
    ap.add_argument('--jobs', type=int, default=3)
    ap.add_argument('--out')
    ap.add_argument('--regress', help='write the table of run_sim.py regress to this file; the tests are the same')
    ap.add_argument('--report', action='store_true')
    a = ap.parse_args()
    seeds = [int(x) for x in a.seeds.split(',')]
    names = a.only.split(',') if a.only else list(rs.CONFIGS) + list(SPLIT)
    os.makedirs(data(), exist_ok=True)
    runs = []
    if not a.report:
        with ThreadPoolExecutor(a.jobs) as ex:
            for res in ex.map(lambda n: run_one(n, seeds), names):
                for r in res:
                    print(line(r), flush=True)
                runs += res
    if a.regress:
        with open(a.regress, 'w', newline='\n') as f:
            f.write(''.join(line(r) + '\n' for r in runs if r[0] not in SPLIT))
    txt, ok = report(seeds, runs)
    print(txt)
    if a.out:
        with open(a.out, 'w', newline='\n') as f:
            f.write(txt)
    sys.exit(not ok)


if __name__ == '__main__':
    main()
