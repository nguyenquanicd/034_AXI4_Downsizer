"""Static checks of the AXI downsizer RTL: lint, logic depth and equivalence with an earlier revision.

  python run_checks.py lint  [--only name,name] [--jobs 4] [--out FILE]      Verilator -Wall and slang
  python run_checks.py depth [--only name,name] [--jobs 3] [--out FILE]      logic levels, limit 9 (specification 13.1)
  python run_checks.py equiv --base REV [--rename NEW=OLD] [--only name,name]  RTL against the RTL of a Git revision

lint fails on an error, on a warning type that is not in the table below, and on more warnings than the table allows.
depth maps to cells of at most four data inputs without a library. It gives a number of levels, not a frequency. d3max
needs about 9 minutes, the others 1 to 6 minutes each.
equiv matches registers by their hierarchical name and proves all outputs and next states equal. A register that moved
needs --rename, for example --rename u_run_flag.reg_run=reg_run. The reset is modelled as synchronous.

The tools come from OSS_CAD_SUITE (verilator, slang, yosys, yosys-abc). VLSIT_SIM_WORK and VLSIT_RTL_DIR work as in
run_sim.py.
"""
import argparse
import io
import os
import re
import shutil
import subprocess
import sys
import tarfile
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor

import run_sim as rs

WORK = os.path.join(rs.WORK, 'checks')
T4, T3 = 'm_vlsit_axi4_downsizer', 'm_vlsit_axi3_downsizer'
MAX_LEVELS = 9


def g(**kw):
    return ['-GPARA_AXI_%s=%d' % x for x in kw.items()]


OFF = g(**{c + '_SLICE_EN': 0 for c in ('AW', 'W', 'B', 'AR', 'R')})
BIG = g(S_DATA_W=1024, M_DATA_W=8)
# name: top, parameters, allowed warnings PINCONNECTEMPTY and UNUSEDSIGNAL. Reasons: sim/results/lint.txt
LINT = {
    'v4': (T4, [], 10, 4), 'v3': (T3, [], 10, 3), 'v4byp': (T4, OFF, 10, 5), 'v3byp': (T3, OFF, 10, 4),
    'v4min': (T4, g(S_DATA_W=1024, M_DATA_W=512), 10, 4), 'v4max': (T4, BIG, 10, 4), 'v3max': (T3, BIG, 10, 3),
    'v3il8': (T3, g(WR_INTERLEAVE_DEPTH=8), 10, 3), 'v3il1': (T3, g(WR_INTERLEAVE_DEPTH=1), 10, 3),
    'v4a12': (T4, g(ADDR_W=12, ID_W=1), 10, 4), 'v4s16': (T4, g(S_DATA_W=16, M_DATA_W=8), 10, 4),
}
SLANG = {'arith-op-mismatch': 2, 'empty-output-connection': 8, 'sign-compare': 5, 'sign-conversion': 2, 'useless-cast': 13}
# the slowest first
DEPTH = {
    'd3max': (T3, BIG + g(ADDR_W=64, ID_W=32, WR_INTERLEAVE_DEPTH=8)), 'd3il8': (T3, g(WR_INTERLEAVE_DEPTH=8)),
    'd3il4': (T3, g(WR_INTERLEAVE_DEPTH=4)), 'd3': (T3, []), 'd3byp': (T3, OFF), 'd4': (T4, []),
    'd3il1': (T3, g(WR_INTERLEAVE_DEPTH=1)),
}
EQUIV = {'e4': (T4, []), 'e3': (T3, []), 'e4byp': (T4, OFF), 'e3byp': (T3, OFF)}

DEPTH_YS = """read_slang -DVLSIT_SYNTHESIS -F {flist} --top {top} {par}
hierarchy -top {top}
proc
flatten
opt -full
wreduce
alumacc
opt
memory -nomap
opt
memory_map
opt -full
dffunmap
opt_expr
opt_merge
opt_clean
techmap
opt_expr
opt_merge
techmap -map depth_noreset.v
simplemap
opt_expr
opt_merge
opt_clean -purge
write_blif design.blif
"""
ABC = ('read_genlib depth_cells.genlib; read_blif design.blif; zero; strash; ifraig; scorr; balance; rewrite; '
       'refactor; balance; rewrite; rewrite -z; balance; refactor -z; rewrite -z; balance; dch -f; if -g -K 6; dch -f; '
       'map -D 1; topo; print_stats; write_blif mapped.blif')
EQUIV_SIDE = """read_slang -DVLSIT_SYNTHESIS -F {flist} --top {top} {par}
hierarchy -top {top}
proc
flatten
memory -nomap
memory_map
opt_clean
async2sync
opt_clean
rename {top} {side}
{moved}design -stash {side}
"""
EQUIV_YS = """design -copy-from gold -as gold gold
design -copy-from gate -as gate gate
equiv_make gold gate equiv
hierarchy -top equiv
equiv_struct
equiv_simple -undef
equiv_induct -undef
equiv_status -assert
"""


def posix(p):
    return p.replace(os.sep, '/')


def env():
    e = rs.env()
    e['PATH'] = os.pathsep.join([os.path.join(rs.SUITE, 'bin'), os.path.join(rs.SUITE, 'lib'), e.get('PATH', '')])
    return e


def tool(name):
    path = shutil.which(name, path=env()['PATH'])
    if not path:
        sys.exit(name + ' not found, set OSS_CAD_SUITE')
    return path


def call(cmd, cwd, log):
    """Return (exit code, output). The output is also written to the file log."""
    r = subprocess.run(cmd, cwd=cwd, env=env(), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
    with open(os.path.join(cwd, log), 'w', encoding='utf-8', newline='\n') as f:
        f.write(r.stdout)
    return r.returncode, r.stdout


def folder(*p):
    d = os.path.join(WORK, *p)
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    return d


def write(path, text):
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        f.write(text)


def lint(name):
    d = folder('lint', name)
    if name == 'slang':
        rc, out = call([tool('slang'), '--lint-only', '--top', T4, '--top', T3, '-Weverything'] + rs.rtl_files(), d, 'lint.log')
        n, allowed = Counter(re.findall(r'\[-W([a-z-]+)\]', out)), SLANG
    else:
        top, par, empty, unused = LINT[name]
        rc, out = call([rs.verilator(), '--lint-only', '-Wall', '--top-module', top] + par + rs.rtl_files(), d, 'lint.log')
        n = Counter(re.findall(r'^%Warning-([A-Z0-9]+)', out, re.M))
        allowed = {'PINCONNECTEMPTY': empty, 'UNUSEDSIGNAL': unused}
        rc = 0     # -Wall gives a non-zero exit code for warnings
    # no warning at all means that the tool did not run as expected
    ok = rc == 0 and bool(n) and not re.search(r'^%Error(-\w+)?: (?!Exiting due to)|: error:', out, re.M)
    ok &= all(v <= allowed.get(k, 0) for k, v in n.items())
    return ok, ', '.join('%d %s' % (v, k) for k, v in sorted(n.items())) or 'no output, see lint.log'


def levels(path):
    """Longest paths of a mapped BLIF in cells: (flops, cells, register to register, all)."""
    drv, lat, outs = {}, {}, []
    with open(path, encoding='utf-8') as f:
        text = f.read().replace('\\\n', ' ')
    for t in (x.split() for x in text.splitlines()):
        if not t:
            continue
        if t[0] == '.outputs':
            outs += t[1:]
        elif t[0] == '.latch':
            lat[t[2]] = t[1]
        elif t[0] == '.gate':
            pins = dict(x.split('=') for x in t[2:])
            drv[pins.pop('Y')] = list(pins.values())
    lev = {}                                   # net: (levels, levels from a register or None)
    for end in list(lat.values()) + outs:
        stack = [end]
        while stack:
            n = stack[-1]
            if n in lev:
                stack.pop()
            elif n not in drv:
                lev[n] = (0, 0 if n in lat else None)
                stack.pop()
            else:
                todo = [i for i in drv[n] if i not in lev]
                if todo:
                    stack += todo
                    continue
                src = [lev[i] for i in drv[n]]
                reg = [r for _, r in src if r is not None]
                lev[n] = (1 + max(a for a, _ in src) if src else 0, 1 + max(reg) if reg else None)
                stack.pop()
    return (len(lat), len(drv), max(lev[n][1] or 0 for n in lat.values()), max(lev[n][0] for n in list(lat.values()) + outs))


def depth(name):
    top, par = DEPTH[name]
    d = folder('depth', name)
    for f in ('depth_cells.genlib', 'depth_noreset.v'):
        shutil.copy(os.path.join(rs.HERE, f), d)
    write(os.path.join(d, 'files.f'), '\n'.join(posix(x) for x in rs.rtl_files()) + '\n')
    write(os.path.join(d, 'run.ys'), DEPTH_YS.format(flist='files.f', top=top, par=' '.join(par)))
    rc, out = call([tool('yosys'), '-q', 'run.ys'], d, 'yosys.log')
    if rc:
        return False, 'yosys failed: ' + out[-600:]
    rc, out = call([tool('yosys-abc'), '-c', ABC], d, 'abc.log')
    if rc or not os.path.exists(os.path.join(d, 'mapped.blif')):
        return False, 'abc failed: ' + out[-600:]
    flops, cells, reg, every = levels(os.path.join(d, 'mapped.blif'))
    return 0 < every <= MAX_LEVELS, 'flops %d cells %d | reg-to-reg max %d | all %d' % (flops, cells, reg, every)


def base_rtl(rev):
    """Extract rtl/ of a Git revision and return its file list."""
    d = folder('base')
    r = subprocess.run(['git', '-C', rs.IP, 'archive', '--format=tar', rev, 'rtl'], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if r.returncode:
        sys.exit(r.stderr.decode(errors='replace'))
    with tarfile.open(fileobj=io.BytesIO(r.stdout)) as t:
        for m in t.getmembers():
            if m.isfile():
                p = os.path.join(d, *m.name.split('/'))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, 'wb') as f:
                    f.write(t.extractfile(m).read())
    with open(os.path.join(d, 'rtl', 'filelist.f'), encoding='utf-8') as f:
        return rs.LIB + [os.path.join(d, 'rtl', x.strip()) for x in f if x.strip() and not x.startswith('#')]


def equiv(name, old, moved):
    top, par = EQUIV[name]
    d = folder('equiv', name)
    ys = ''
    for side, files in (('gold', old), ('gate', rs.rtl_files())):
        write(os.path.join(d, side + '.f'), '\n'.join(posix(x) for x in files) + '\n')
        mv = ''.join('rename %s %s\n' % tuple(m.split('=')) for m in moved) if side == 'gate' else ''
        ys += EQUIV_SIDE.format(flist=side + '.f', top=top, par=' '.join(par), side=side, moved='cd gate\n%scd ..\n' % mv if mv else '')
    write(os.path.join(d, 'run.ys'), ys + EQUIV_YS)
    rc, _ = call([tool('yosys'), '-q', '-l', 'yosys_full.log', 'run.ys'], d, 'yosys.log')
    with open(os.path.join(d, 'yosys_full.log'), encoding='utf-8', errors='replace') as f:
        out = f.read()
    m = re.findall(r'Of those cells (\d+) are proven and (\d+) are unproven', out)
    if not m:
        return False, 'yosys failed: ' + (re.findall(r'^ERROR.*', out, re.M) or [out[-600:]])[-1]
    return rc == 0 and int(m[-1][0]) > 0 and m[-1][1] == '0', '%s points proven, %s not proven' % m[-1]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('cmd', choices=['lint', 'depth', 'equiv'])
    ap.add_argument('--only', default='')
    ap.add_argument('--jobs', type=int, default=3)
    ap.add_argument('--base', help='equiv: Git revision to compare with')
    ap.add_argument('--rename', action='append', default=[], metavar='NEW=OLD', help='equiv: a register that moved')
    ap.add_argument('--out', help='write the result table to this file')
    a = ap.parse_args()
    if a.cmd == 'equiv' and not a.base:
        ap.error('equiv needs --base')
    table = {'lint': list(LINT) + ['slang'], 'depth': list(DEPTH), 'equiv': list(EQUIV)}[a.cmd]
    names = a.only.split(',') if a.only else table
    if set(names) - set(table):
        ap.error('unknown configuration, use ' + ','.join(table))
    if a.cmd == 'equiv':
        old = base_rtl(a.base)
        check = lambda n: equiv(n, old, a.rename)  # noqa: E731
    else:
        check = {'lint': lint, 'depth': depth}[a.cmd]

    def timed(n):
        t = time.time()
        ok, text = check(n)
        print('%-6s %s  %s  (%d s)' % (n, 'PASS' if ok else 'FAIL', text, time.time() - t), flush=True)
        return ok, '%-6s %s  %s' % (n, 'PASS' if ok else 'FAIL', text)

    with ThreadPoolExecutor(a.jobs) as ex:
        res = list(ex.map(timed, names))
    good = all(ok for ok, _ in res)
    lines = [t for _, t in res] + ['%s: %d of %d passed' % (a.cmd, sum(ok for ok, _ in res), len(res))]
    print(lines[-1])
    if a.out:
        with open(a.out, 'w', newline='\n') as f:
            f.write('\n'.join(lines) + '\n')
    sys.exit(not good)


if __name__ == '__main__':
    main()
