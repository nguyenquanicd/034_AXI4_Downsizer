"""Prove the limits of the AXI3 write queues (dns_queue_chk.sv) with SymbiYosys. They justify the unreachable bins of run_cov.py.

  python run_formal.py [--only name,name] [--out FILE]

The design is m_vlsit_dns_wr_path with 16-bit and 8-bit data, 12-bit addresses and 2-bit IDs. The queues and their control
do not depend on the data width. "prove" is a complete proof (abc pdr). "bounded" covers only the given number of cycles
after the reset. A "control" run has a limit that is too low and must fail: it shows that the queue really fills to the
limit and that the check is active.
The tools come from OSS_CAD_SUITE. VLSIT_SIM_WORK is the work folder, as in run_sim.py.
"""
import argparse, os, re, shutil, sys
import run_sim as rs
import run_checks as rc

# name: (mode, engine, cycles, lanes, write depth, AW slice, macro, expected status)
RUNS = {
    'len_1lane': ('prove', 'abc pdr', 20, 1, 4, 1, 'LEN_MAX=1', 'PASS'),
    'len_2lane': ('prove', 'abc pdr', 20, 2, 4, 1, 'LEN_MAX=1', 'PASS'),
    'len_2lane_noslice': ('prove', 'abc pdr', 20, 2, 4, 0, 'LEN_MAX=1', 'PASS'),
    'len_4lane': ('prove', 'abc pdr', 20, 4, 8, 1, 'LEN_MAX=1', 'PASS'),
    'len_control': ('bmc', 'abc bmc3', 14, 2, 4, 1, 'LEN_MAX=0', 'FAIL'),
    'attr_2lane': ('bmc', 'abc bmc3', 14, 2, 4, 1, 'ATTR_MAX=2', 'PASS'),
    'attr_control': ('bmc', 'abc bmc3', 14, 2, 4, 1, 'ATTR_MAX=1', 'FAIL'),
}
SBY = """[options]
mode {mode}
depth {depth}
timeout 600
expect {expect}
[engines]
{engine}
[script]
read_slang -D{macro} --top m_vlsit_dns_wr_path {par} {files}
prep -flatten -top m_vlsit_dns_wr_path
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--only', default='')
    ap.add_argument('--out')
    a = ap.parse_args()
    files = [rc.posix(f) for f in rs.rtl_files() if '/common/' in rc.posix(f)] + [rc.posix(os.path.join(rs.HERE, 'dns_queue_chk.sv'))]
    good, lines = True, []
    for n in (a.only.split(',') if a.only else RUNS):
        mode, engine, depth, lanes, wd, sl, macro, want = RUNS[n]
        par = dict(S_DATA_W=16, M_DATA_W=8, ADDR_W=12, ID_W=2, LEN_W=4, LOCK_W=2)
        par = {'PARA_AXI_' + k: v for k, v in par.items()}
        par.update(PARA_AXI3_EN=1, PARA_LANE_NUM=lanes, PARA_AXI_WR_OUTSTANDING_DEPTH=wd, PARA_AXI_AW_SLICE_EN=sl)
        d = os.path.join(rs.WORK, 'formal')
        os.makedirs(d, exist_ok=True)
        shutil.rmtree(os.path.join(d, n), ignore_errors=True)
        with open(os.path.join(d, n + '.sby'), 'w', newline='\n') as f:
            f.write(SBY.format(mode=mode, depth=depth, engine=engine, macro=macro, expect=want.lower(), files=' '.join(files),
                               par=' '.join('-G%s=%s' % kv for kv in par.items())))
        _, out = rc.call([rc.tool('sby'), '-f', n + '.sby'], d, n + '.log')
        got = (re.findall(r'DONE \((\w+)', out) or ['ERROR'])[-1]
        kind = 'control' if want == 'FAIL' else 'complete proof' if mode == 'prove' else 'bounded, %d cycles' % depth
        lines.append('%-18s %d lanes, depth %d, %-10s %-18s %s, expected %s: %s' % (n, lanes, wd, macro, kind, got, want, 'OK' if got == want else 'NOT OK'))
        print(lines[-1], flush=True)
        good &= got == want
    if a.out:
        with open(a.out, 'w', newline='\n') as f:
            f.write('\n'.join(lines) + '\n')
    sys.exit(not good)


if __name__ == '__main__':
    main()
