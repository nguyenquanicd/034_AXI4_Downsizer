"""Fault detection of the testcases: one design fault for each testcase, plus the faults that were found in this project.

  python run_mutants.py [--out FILE] [--jobs 3]

The RTL is copied to the work folder. Each fault sits behind a select value (+MUT=n), so all faults share one build for each
configuration. With +MUT=0 the copy is the original design and must pass. A fault is detected when its testcase fails.
"""
import argparse
import os
import shutil
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
IP = os.path.dirname(os.path.dirname(HERE))
WORK = os.path.abspath(os.environ.get('VLSIT_SIM_WORK', os.path.join(IP, 'verification', 'sim', 'work')))
COPY = os.path.join(WORK, 'mutant_rtl')
os.environ['VLSIT_RTL_DIR'] = COPY
import run_sim as rs  # noqa: E402

D4, D3 = 'CFG-AXI4-DEF', 'CFG-AXI3-DEF'
SP, BA, WP, WL, RP, SL = ('m_vlsit_dns_%s.sv' % x for x in ('burst_split', 'beat_addr', 'wr_path', 'wr_lane', 'rd_path', 'slice'))
# number, test, configuration, file, old text, new text (@ is 1 while the fault is on), fault
MUT = [
    (1, 1, D4, SP, "<< w_shift) | w_ones;", "<< w_shift) | (w_ones & {LPARA_REM_W{~@}});", 'length of a converted request too short'),
    (2, 2, D4, SP, "default: w_off = w_word & w_ones;", "default: w_off = w_word & w_ones & {LPARA_REM_W{~@}};", 'start slot ignored in the length'),
    (3, 3, D4, SP, "(!w_is_wrap || w_above_16)", "(@ || !w_is_wrap || w_above_16)", 'short WRAP leaves as INCR'),
    (4, 4, D4, SP, "(w_conv && w_is_fixed) ? i_req_len", "(w_conv && w_is_fixed) ? (i_req_len >> @)", 'FIXED repeated too few times'),
    (5, 5, D4, SP, "reg_dec_size      <= w_conv ?", "reg_dec_size      <= (w_conv || @) ?", 'size of a pass-through request changed'),
    (6, 6, D4, SP, "12'(LPARA_MAX_BEAT << LPARA_M_SIZE)", "12'((LPARA_MAX_BEAT - 32'(@)) << LPARA_M_SIZE)", 'address after a full burst one word low'),
    (7, 7, D4, SP, "(reg_dec_off - 1'b1)", "(reg_dec_off - !@)", 'second WRAP segment one beat too long'),
    (8, 8, D4, RP, "{PARA_AXI_M_DATA_W{reg_word_flag[gen_idx]}}", "{PARA_AXI_M_DATA_W{reg_word_flag[gen_idx] | @}}", 'old data in slots without a beat'),
    (9, 9, D4, WP, "assign w_aw_hidden    = ~w_up_awready;", "assign w_aw_hidden    = ~w_up_awready & ~@;", 'W beat before its AWVALID while AW is stalled (BUG-002)'),
    (10, 10, D4, SP, "if (w_above_16 || (w_is_fixed", "if ((w_above_16 && !@) || (w_is_fixed", 'lock kept on a split exclusive access'),
    (11, 11, D4, RP, "(reg_rd_id == reg_ar_id)", "((reg_rd_id == reg_ar_id) | @)", 'read with another ID overtakes'),
    (12, 12, D4, WL, "((reg_resp_merged == ENUM_AXI_RESP_DECERR) |", "(((reg_resp_merged == ENUM_AXI_RESP_DECERR) & ~@) |", 'DECERR lost in the write response merge'),
    (13, 13, D3, WP, "((reg_aw_hit != '0) ?", "((reg_aw_hit != '0 && !@) ?", 'second lane for the same write ID'),
    (14, 14, D4, SL, "reg_dn_valid   <= 1'b0;", "reg_dn_valid   <= reg_dn_valid & @;", 'VALID not cleared by the reset'),
    (15, 15, D4, WP, "assign w_ws_free   = ~reg_ws_valid | w_ws_done;", "assign w_ws_free   = ~reg_ws_valid | (w_ws_done & ~@);", 'bubble between two wide W beats'),
    (16, 16, 'EXT-A64-ID32', SP, "w_addr_nxt = reg_dec_addr;", "w_addr_nxt = reg_dec_addr & ~(PARA_AXI_ADDR_W'({64{@}} << 32));", 'address bits above 31 lost'),
    (17, 17, 'CFG-AXI4-BYP', SL, "assign o_up_ready = i_dn_ready & i_run;", "assign o_up_ready = (i_dn_ready | @) & i_run;", 'bypassed slice ignores the backpressure'),
    (18, 18, D4, RP, "(w_word_slot == w_slot_last);", "((w_word_slot == w_slot_last) | (@ & i_axi_rlast));", 'RLAST of the subordinate is used'),
    (19, 19, D4, SL, "assign o_up_ready = reg_up_ready;", "assign o_up_ready = reg_up_ready & (i_up_valid | ~@);", 'path from VALID to READY'),
    (20, 20, 'split', SP, "reg_dec_long_wrap & (reg_dec_off != '0);", "reg_dec_long_wrap & ((reg_dec_off != '0) | @);", 'second segment for a WRAP that starts at its container'),
    (21, 7, D4, SP, "w_reload && !w_rep_last)", "w_reload && (!w_rep_last || @))", 'repeat counter passes 0 (BUG-001)'),
    (22, 9, D3, WP, "(w_wa_move & w_wa_pend)", "(w_wa_move & (w_wa_pend | @))", 'W beat accepted without a pending write (BUG-003)'),
    (23, 13, D3, WP, "(w_buf_cnt_nxt > {1'b0, w_bst_len})", "((w_buf_cnt_nxt > {1'b0, w_bst_len}) | (@ & w_ws_nxt[gen_idx]))",
     'burst opened before all its beats are stored (BUG-004)'),
    (24, 13, D3, WL, "~w_len_full & ~w_resp_full;", "~w_len_full & (~w_resp_full | @);", 'burst opened while the response queue is full'),
    (25, 13, D3, SP, "w_addr_nxt[11:0] = reg_base_addr;", "w_addr_nxt[11:0] = @ ? reg_dec_addr[11:0] : reg_base_addr;",
     'second WRAP segment starts at the next request'),
]


def prepare():
    if os.path.isdir(COPY):
        shutil.rmtree(COPY)                   # only the copy of an earlier run
    shutil.copytree(os.path.join(IP, 'rtl'), COPY)
    text = {}
    for n, _, _, f, old, new, _ in MUT:
        path = os.path.join(COPY, 'common', f)
        s = text.get(path) or open(path, encoding='utf-8').read()
        if s.count(old) != 1:
            sys.exit('fault %d: %d places for %r in %s' % (n, s.count(old), old, f))
        text[path] = s.replace(old, new.replace('@', "(dns_mut_pkg::sel == %d)" % n))
    for p, s in text.items():
        with open(p, 'w', encoding='utf-8', newline='\n') as o:
            o.write(s)
    with open(os.path.join(COPY, 'dns_mut_pkg.sv'), 'w', newline='\n') as o:
        o.write("package dns_mut_pkg;\n  int sel;\nendpackage\nmodule dns_mut_set;\n"
                "  initial if (!$value$plusargs(\"MUT=%d\", dns_mut_pkg::sel)) dns_mut_pkg::sel = 0;\nendmodule\n"
                "bind m_vlsit_dns_burst_split dns_mut_set u_mut_set ();\n")
    fl = os.path.join(COPY, 'filelist.f')
    s = open(fl, encoding='utf-8').read()
    with open(fl, 'w', newline='\n') as o:
        o.write('dns_mut_pkg.sv\n' + s)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out')
    ap.add_argument('--jobs', type=int, default=3)
    a = ap.parse_args()
    prepare()

    def group(cfg):
        if cfg == 'split':
            exe, log = rs.compile_tb('mut_split', 'tb_dns_split', rs.TB + [os.path.join(HERE, 'tb_dns_split.sv')], {})
        else:
            exe, log = rs.compile_tb('mut_' + cfg, 'tb_dns', rs.TB + [os.path.join(rs.VERIF, 'env', 'tb_dns.sv')], rs.CONFIGS[cfg])
        if not exe:
            return [(0, 0, cfg, False, 'BUILD FAILED ' + log[-1200:])]
        res = []
        for n, t, _, _, _, _, what in (m for m in MUT if m[2] == cfg):
            tag = 'mut%02d' % n
            base = []
            for seed in (1, 2, 3):
                ok, _ = rs.run(exe, tag + '_base', seed, 0 if cfg == 'split' else t, ['+MUT=0'], 200)
                base.append(ok)
            hit, first = 0, ''
            for seed in (1, 2, 3):
                ok, out = rs.run(exe, '%s_seed%d' % (tag, seed), seed, 0 if cfg == 'split' else t, ['+MUT=%d' % n], 200)
                if not ok:
                    hit += 1
                    first = first or next((x[:110] for x in out.splitlines() if 'FAIL @' in x), 'no message')
            res.append((n, t, cfg, all(base) and hit > 0, '%-55s base %s, detected with %d of 3 seeds: %s' % (
                what, 'PASS' if all(base) else 'FAIL', hit, first)))
        return res

    cfgs = list(dict.fromkeys(m[2] for m in MUT))
    lines, good = [], True
    with ThreadPoolExecutor(a.jobs) as ex:
        rows = sorted(r for g in ex.map(group, cfgs) for r in g)
    for n, t, cfg, ok, s in rows:
        lines.append('fault %02d TEST-%03d %-13s %s  %s' % (n, t, cfg, 'DETECTED' if ok else 'MISSED  ', s))
        good &= ok
    lines.append('%d of %d faults detected' % (sum(r[3] for r in rows), len(MUT)))
    print('\n'.join(lines))
    if a.out:
        with open(a.out, 'w', newline='\n') as f:
            f.write('\n'.join(lines) + '\n')
    sys.exit(not good)


if __name__ == '__main__':
    main()
