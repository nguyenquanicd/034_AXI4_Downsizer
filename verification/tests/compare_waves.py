"""Compare the VCD files of the replay with the figures of section 10.3 and write waveforms_sim/waveform_compare.md.

  python compare_waves.py DUMP_DIR FIGURE_DIR

The dump starts with reset cycles that the figure does not show, so the first cycle of the figure is searched in the first
eight cycles of the dump. For each figure the pins of u_dut are sampled in the middle of every cycle. One-bit signals must be equal in every cycle. A
payload is compared while its valid is 1: each label of the figure must stand for one value of the signal, and a label
that is a hexadecimal address or a decimal number must be that value. The result is stored as WaveJSON next to the dump.
"""
import glob
import json
import os
import re
import sys


def read_vcd(path):
    """Values of the pins of u_dut at every falling edge of the testbench clock."""
    scope, ids, cur, clk, rows = [], {}, {}, None, []
    for line in open(path, encoding='ascii', errors='replace'):
        t = line.split()
        if not t:
            continue
        if t[0] == '$scope':
            scope.append(t[2])
        elif t[0] == '$upscope':
            scope.pop()
        elif t[0] == '$var':
            if scope[-1] == 'u_dut' and re.match(r'[io]_', t[4]):
                ids.setdefault(t[3], []).append(t[4])
            if len(scope) == 1 and t[4] == 'clk':
                clk = t[3]
        elif t[0][0] in '01xz' and len(t) == 1:
            k, val = t[0][1:], t[0][0]
            if k == clk and val == '0' and cur.get(clk) == '1':
                rows.append({n: v for i, names in ids.items() for n in names for v in [cur.get(i, '0')]})
            cur[k] = val
        elif t[0][0] == 'b':
            cur[t[1]] = t[0][1:]
    return rows


def expand(sig):
    """Label (or 0, 1, None) of a WaveJSON signal in every cycle."""
    out, d, k = [], sig.get('data', []), 0
    for c in sig['wave']:
        if c == '=':
            out.append(d[k]); k += 1
        elif c == '.':
            out.append(next((x for x in reversed(out) if x != '|'), None))
        else:
            out.append(None if c == 'x' else c)
    return out


def valid_of(name):
    m = re.match(r'([io])_axi_(aw|ar|w|b|r)(\w+)$', name)
    return None if not m or m[3] in ('valid', 'ready') else '%s_axi_%svalid' % (m[1], m[2])


def number(name, label):
    """Value of a label that is a number, else None."""
    try:
        return int(label, 16 if name.endswith('addr') else 10) if not name.endswith(('data', 'resp', 'burst', 'strb')) else None
    except ValueError:
        return None


def compare(fig, rows):
    sigs = [s for g in fig['signal'] for s in (g[1:] if isinstance(g, list) else [g]) if s['name'] not in ('i_clk_axi', 'cycle')]
    bad = []
    # Column of the figure -> cycle, from the row "cycle". A gap column has no cycle and is not compared.
    cyc = [int(x) if x and x.isdigit() else None for x in expand(next(s for s in fig['signal'] if isinstance(s, dict) and s['name'] == 'cycle'))]
    if len(rows) <= max(x for x in cyc if x is not None):
        return ['the dump is shorter than the figure']
    for s in sigs:
        name, val = s['name'], valid_of(s['name'])
        if name not in rows[0]:
            bad.append('%s is not in the dump' % name)
            continue
        want, seen = expand(s), {}
        for c, k in enumerate(cyc):
            if k is None:
                continue
            v, on = rows[k][name], val is None or rows[k][val] == '1'
            if want[c] in ('0', '1') and '=' not in s['wave']:
                ok = (v if on else '0') == want[c]
            elif want[c] is None:
                ok = not on
            else:
                x = int(v, 2)
                num = number(name, want[c])
                ok = on and seen.setdefault(want[c], x) == x and (num is None or num == x)
            if not ok:
                bad.append('%s cycle %d: figure %s, simulation %s' % (name, k, want[c], v if on else 'not valid'))
                break
        if len(set(seen.values())) != len(seen):
            bad.append('%s: two labels stand for one value' % name)
    return bad


def main():
    dumps, figs = sys.argv[1:3]
    lines, good = [], True
    for f in sorted(glob.glob(os.path.join(figs, 'dns_wf*.json'))):
        stem = os.path.basename(f)[:-5]
        fig = json.load(open(f, encoding='utf-8'))
        rows = read_vcd(os.path.join(dumps, stem + '.vcd'))
        lead, bad = min(((k, compare(fig, rows[k:])) for k in range(8)), key=lambda x: len(x[1]))
        good &= not bad
        print(stem, 'first cycle', lead, 'MATCH' if not bad else 'DIFFERENT ' + '; '.join(bad[:4]))
        if not bad:                                    # the window of the simulation is equal to the figure
            fig['head'] = {'text': fig.get('head', {}).get('text', '') + ' (simulation)'}
            with open(os.path.join(dumps, stem + '.json'), 'w', encoding='utf-8', newline='\n') as o:
                json.dump(fig, o, indent=1)
        rel = os.path.relpath(f[:-5] + '.svg', dumps).replace(os.sep, '/')
        lines.append('| WF-%s | %s | waveforms_sim/%s.svg | %s | %s |' % (
            stem[6:9], rel, stem, 'MATCH' if not bad else 'DIFFERENT', 'Every signal of the figure is equal in every cycle' if not bad else bad[0]))
    with open(os.path.join(dumps, 'waveform_compare.md'), 'w', encoding='utf-8', newline='\n') as o:
        o.write('# Waveform comparison\n\nWritten by `tests/compare_waves.py` from the dumps of `run_sim.py replay`. The replay '
                'also compares all outputs of the RTL with the cycle model in every cycle (`sim/results/replay.txt`).\n\n'
                '| Waveform ID | Specification figure | Simulated waveform | Result | Note |\n|---|---|---|---|---|\n' + '\n'.join(lines) + '\n')
    sys.exit(not good)


if __name__ == '__main__':
    main()
