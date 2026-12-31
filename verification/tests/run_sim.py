"""Build and run the testbenches of the AXI downsizer with Verilator (Windows and Linux).

  python run_sim.py regress [--seeds 1,2,3] [--only name,name] [--jobs 4]     all configurations, TEST-001 to TEST-019
  python run_sim.py one <config> [--seed N] [--test N] [--vcd file] [--vcdcyc N]
  python run_sim.py split [--seed N]                                                  TEST-020, splitter alone
  python run_sim.py waves [--vcddir DIR] [--vcdcyc N]                  one VCD for each testcase, first N cycles (300)
  python run_sim.py replay [--vcddir DIR]                                    RTL against the cycle model, 18 figures and random

Verilator comes from OSS_CAD_SUITE; on Windows VLSIT_MSYS holds g++ and make. VLSIT_SIM_WORK is the folder of the builds
and logs (default ../sim/work, not in Git). VLSIT_RTL_DIR replaces ../../rtl (used by run_mutants.py).
"""
import argparse, os, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
VERIF = os.path.dirname(HERE)
IP = os.path.dirname(VERIF)
ROOT = os.path.dirname(IP)
WORK = os.path.abspath(os.environ.get('VLSIT_SIM_WORK', os.path.join(VERIF, 'sim', 'work')))
RTL = os.path.abspath(os.environ.get('VLSIT_RTL_DIR', os.path.join(IP, 'rtl')))
SUITE = os.environ.get('OSS_CAD_SUITE', r'C:\Tools\oss-cad-suite')
MSYS_DIRS = [os.path.join(os.path.expanduser('~'), 'Tools', 'msys64'), r'C:\msys64']
MSYS = os.environ.get('VLSIT_MSYS') or next((d for d in MSYS_DIRS if os.path.isdir(d)), MSYS_DIRS[0])
LIB = [os.path.join(ROOT, '000_Common', *p) for p in (('rtl_cells', 'VLSIT_CELL_TIEH.sv'), ('rtl_cells', 'VLSIT_CELL_TIEL.sv'),
                                                    ('rtl_lib', 'm_vlsit_tie.sv'))]
OFF = {k: 0 for k in ('AW_EN', 'W_EN', 'B_EN', 'AR_EN', 'R_EN')}
A3 = {'PROFILE': 3}
CONFIGS = {                                   # section 4 of the specification
    'CFG-AXI4-DEF': {},
    'CFG-AXI4-BYP': OFF,
    'CFG-AXI3-DEF': A3,
    'CFG-AXI3-IL4': dict(OFF, AW_EN=1, WR_DEPTH=8, IL_DEPTH=4, **A3),
    'CFG-AXI3-BYP': dict(OFF, **A3),
    'CFG-MIN-RATIO': {'S_W': 1024, 'M_W': 512},
    'CFG-MAX-RATIO': {'S_W': 1024, 'M_W': 8, 'NTX': 30},
    'CFG-MAX-AXI3': dict(A3, S_W=1024, M_W=8, NTX=30),
    'CFG-DEPTH-2': {'WR_DEPTH': 2, 'RD_DEPTH': 2, 'BD': 2},
    # parameter extremes of TEST-016 and one slice off of TEST-017
    'EXT-A12-ID1': {'ADDR_W': 12, 'ID_W': 1, 'S_W': 64, 'M_W': 16},
    'EXT-A64-ID32': {'ADDR_W': 64, 'ID_W': 32, 'S_W': 256, 'M_W': 64},
    'EXT-S16-M8': {'S_W': 16, 'M_W': 8},
    'EXT-AXI3-IL1': dict(A3, IL_DEPTH=1, BD=2),
    'EXT-AW-OFF': {'AW_EN': 0}, 'EXT-W-OFF': {'W_EN': 0}, 'EXT-B-OFF': {'B_EN': 0},
    'EXT-AR-OFF': {'AR_EN': 0}, 'EXT-R-OFF': {'R_EN': 0},
}


def env():
    e = dict(os.environ)
    e['VERILATOR_ROOT'] = os.path.join(SUITE, 'share', 'verilator')
    if os.name == 'nt':
        e['PATH'] = os.pathsep.join([os.path.join(MSYS, 'ucrt64', 'bin'), os.path.join(MSYS, 'usr', 'bin'), e.get('PATH', '')])
    return e


def verilator():
    for c in (os.path.join(SUITE, 'bin', 'verilator_bin.exe'), os.path.join(SUITE, 'bin', 'verilator_bin'), 'verilator'):
        if os.path.exists(c) or shutil.which(c):
            return c
    sys.exit('verilator not found')


def rtl_files():
    with open(os.path.join(RTL, 'filelist.f'), encoding='utf-8') as f:
        names = [x.strip() for x in f if x.strip() and not x.startswith('#')]
    return LIB + [os.path.join(RTL, n) for n in names]


def compile_tb(name, top, tb, params, trace=False, extra=()):
    """Return (exe or None, log)."""
    mdir = os.path.join(WORK, 'build', name)
    os.makedirs(mdir, exist_ok=True)
    os.makedirs(os.path.join(WORK, 'logs'), exist_ok=True)
    exe = os.path.join(mdir, 'V' + top + ('.exe' if os.name == 'nt' else ''))
    if os.path.exists(exe):
        os.remove(exe)
    cmd = [verilator(), '--binary', '--timing', '--assert', '--top-module', top, '--Mdir', mdir.replace(os.sep, '/'),
           '-Wno-fatal', '-Wno-lint', '-Wno-style', '-Wno-MULTIDRIVEN', '-DVLSIT_SYNTHESIS', '--x-initial', 'unique',
           '--x-assign', 'unique', '-j', '3', '--output-split', '40000', '-MAKEFLAGS', 'OPT_FAST=-O1 OPT_SLOW=-O0 OPT_GLOBAL=-O1 PYTHON3=' + sys.executable.replace(os.sep, '/'), '-I' + HERE]
    if trace:
        cmd += ['--trace']
    cmd += list(extra)
    if os.name == 'nt':
        cmd += ['-CFLAGS', '-D_GLIBCXX_USE_CXX11_ABI=0']
    cmd += ['-G%s=%s' % kv for kv in params.items()] + [os.path.join(HERE, 'trace.vlt')] + rtl_files() + tb
    r = subprocess.run(cmd, capture_output=True, text=True, env=env(), cwd=mdir)
    log = r.stdout + r.stderr
    with open(os.path.join(WORK, 'logs', 'build_%s.log' % name), 'w') as f:
        f.write(log)
    return (exe if r.returncode == 0 and os.path.exists(exe) else None), log


TB = [os.path.join(VERIF, 'env', 'dns_ref_pkg.sv'), os.path.join(HERE, 'dns_axi_chk.sv'), os.path.join(HERE, 'dns_bind_chk.sv')]


def build(name, trace=False, extra=()):
    return compile_tb(name, 'tb_dns', TB + [os.path.join(VERIF, 'env', 'tb_dns.sv')], CONFIGS[name], trace, extra)


def run(exe, tag, seed=1, test=0, extra=(), timeout=600):
    args = [exe, '+SEED=%d' % seed, '+TEST=%d' % test, '+verilator+rand+reset+2', '+verilator+seed+%d' % seed] + list(extra)
    try:
        r = subprocess.run(args, capture_output=True, text=True, env=env(), cwd=WORK, timeout=timeout)
        out, rc = r.stdout + r.stderr, r.returncode
    except subprocess.TimeoutExpired as e:
        out, rc = str(e.stdout) + '\nTIMEOUT', 99
    with open(os.path.join(WORK, 'logs', tag + '.log'), 'w') as f:
        f.write(out)
    ok = rc == 0 and 'PASS tb_' in out and 'BIND FAIL' not in out and 'FAIL @' not in out
    return ok, out


def do_config(name, seeds):
    exe, log = build(name)
    if not exe:
        return [(name, 0, False, 'BUILD FAILED: ' + log[-1500:])]
    res = []
    for s in seeds:
        ok, out = run(exe, '%s_seed%d' % (name, s), s)
        n = sum(1 for x in out.splitlines() if x.startswith('TEST-') and ' PASS ' in x)
        cyc = [x for x in out.splitlines() if x.startswith('cycles')]
        first = [x for x in out.splitlines() if 'FAIL @' in x or 'TIMEOUT' in x or '%Error' in x][:4]
        res.append((name, s, ok, '%d tests passed, %s %s' % (n, cyc[0] if cyc else '', ' | '.join(first))))
    return res


REPLAY = {'def': {}, 'rd2': {'RD_DEPTH': 2}, 'axi3': A3, 'nosl': OFF, 'nosl3': dict(OFF, **A3)}


def replay(vcddir, jobs):
    """Cycle-exact comparison of the RTL with the model vectors of models/gen_replay.py."""
    vec = os.path.join(WORK, 'replay')
    subprocess.run([sys.executable, os.path.join(VERIF, 'models', 'gen_replay.py'), vec], check=True)
    files = sorted(x for x in os.listdir(vec) if x.endswith('.hex'))

    def group(g):
        exe, log = compile_tb('replay_' + g, 'tb_dns_replay', [os.path.join(HERE, 'tb_dns_replay.sv')], REPLAY[g], True)
        res = []
        for x in (x for x in files if x.split('_')[0] == g):
            nm = x[len(g) + 1:-4]
            extra = ['+VEC=' + os.path.join(vec, x).replace(os.sep, '/'), '+NAME=' + nm]
            if vcddir and nm.startswith('WF'):
                extra.append('+VCD=' + os.path.join(os.path.abspath(vcddir), nm.replace('WF-', 'dns_wf') + '.vcd').replace(os.sep, '/'))
            ok, out = run(exe, 'replay_' + x[:-4], extra=extra) if exe else (False, 'BUILD FAILED ' + log[-1500:])
            res.append((nm, g, ok, out))
        return res

    if vcddir:
        os.makedirs(vcddir, exist_ok=True)
    with ThreadPoolExecutor(jobs) as ex:
        rows = sorted(r for x in ex.map(group, REPLAY) for r in x)
    for nm, g, ok, out in rows:
        print('%-26s %-6s %s' % (nm, g, next((x for x in out.splitlines() if x.startswith('REPLAY')), out[-600:])))
        if not ok:
            print('\n'.join(x for x in out.splitlines() if 'FAIL @' in x)[:900])
    return all(r[2] for r in rows)


WAVES = [('CFG-AXI4-DEF', [t for t in range(1, 20) if t not in (13, 16, 17)]), ('CFG-AXI3-DEF', [13]), ('EXT-A64-ID32', [16]),
         ('CFG-AXI4-BYP', [17]), ('split', [20])]


def waves(vcddir, cycles, jobs):
    """One short VCD for each testcase, seed 1, from builds with trace."""
    os.makedirs(vcddir, exist_ok=True)

    def group(g):
        cfg, tests = g
        if cfg == 'split':
            exe, log = compile_tb('wave_split', 'tb_dns_split', TB + [os.path.join(HERE, 'tb_dns_split.sv')], {}, True)
        else:
            exe, log = compile_tb('wave_' + cfg, 'tb_dns', TB + [os.path.join(VERIF, 'env', 'tb_dns.sv')], CONFIGS[cfg], True)
        res = []
        for t in tests:
            f = os.path.join(os.path.abspath(vcddir), 'TEST-%03d.vcd' % t).replace(os.sep, '/')
            ok, out = run(exe, 'wave_test%d' % t, 1, 0 if cfg == 'split' else t, ['+VCD=' + f, '+VCDCYC=%d' % cycles]) if exe else (False, log)
            res.append((t, cfg, ok, os.path.getsize(f) // 1024 if os.path.exists(f) else -1))
        return res

    with ThreadPoolExecutor(jobs) as ex:
        rows = sorted(r for x in ex.map(group, WAVES) for r in x)
    for t, cfg, ok, kb in rows:
        print('TEST-%03d %-13s seed 1 %s  %d KB' % (t, cfg, 'PASS' if ok else 'FAIL', kb))
    return all(r[2] and r[3] > 0 for r in rows)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['regress', 'one', 'split', 'waves', 'replay'])
    ap.add_argument('config', nargs='?')
    ap.add_argument('--seeds', default='1,2,3')
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('--test', type=int, default=0)
    ap.add_argument('--only', default='')
    ap.add_argument('--jobs', type=int, default=3)
    ap.add_argument('--vcd')
    ap.add_argument('--vcdcyc', type=int, default=0)
    ap.add_argument('--vcddir', help='replay: write one VCD for each figure into this folder')
    ap.add_argument('--out', help='write the result table to this file')
    a = ap.parse_args()
    if a.cmd == 'waves':
        sys.exit(not waves(a.vcddir or os.path.join(VERIF, 'waveforms_tests'), a.vcdcyc or 300, a.jobs))
    if a.cmd == 'replay':
        sys.exit(not replay(a.vcddir, a.jobs))
    if a.cmd == 'split':
        good = True
        for n, p in (('split_axi4_def', {}), ('split_axi3_max', {'S_W': 1024, 'M_W': 8, 'LMAX': 16})):
            exe, log = compile_tb(n, 'tb_dns_split', TB + [os.path.join(HERE, 'tb_dns_split.sv')], p)
            ok, out = run(exe, n, a.seed) if exe else (False, log[-2000:])
            print(n, 'PASS' if ok else 'FAIL'); print('\n'.join(x for x in out.splitlines() if 'TEST-' in x or 'COV' in x or 'FAIL' in x)[:3000])
            good &= ok
        sys.exit(not good)
    if a.cmd == 'one':
        exe, log = build(a.config, bool(a.vcd))
        if not exe:
            sys.exit(log[-4000:])
        x = (['+VCD=' + os.path.abspath(a.vcd).replace(os.sep, '/')] if a.vcd else []) + (['+VCDCYC=%d' % a.vcdcyc] if a.vcdcyc else [])
        ok, out = run(exe, '%s_test%d_seed%d' % (a.config, a.test, a.seed), a.seed, a.test, x)
        print(out)
        sys.exit(not ok)
    names = a.only.split(',') if a.only else list(CONFIGS)
    seeds = [int(x) for x in a.seeds.split(',')]
    good, lines = True, []
    with ThreadPoolExecutor(a.jobs) as ex:
        for res in ex.map(lambda n: do_config(n, seeds), names):
            for n, s, ok, t in res:
                lines.append('%-14s seed %d %s  %s' % (n, s, 'PASS' if ok else 'FAIL', t))
                print(lines[-1], flush=True)
                good &= ok
    if a.out:
        with open(a.out, 'w', newline='\n') as f:
            f.write('\n'.join(lines) + '\n')
    sys.exit(not good)


if __name__ == '__main__':
    main()
