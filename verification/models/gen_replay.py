"""Vector files for tests/tb_dns_replay.sv from the cycle model.

  python gen_replay.py OUT_DIR     write <group>_<name>.hex and index.json

Groups are builds: def (default), rd2 (read depth 2), axi3 (interleave depth 2), nosl (all slices off). Every figure of
gen_waveforms.py gives one file. For def, axi3, nosl and nosl3 six files of random traffic with random stalls are added.
"""
import json
import os
import random
import sys
import gen_waveforms as gw
from dns_cycle_model import Req, INCR, WRAP, FIXED

def req(q):
    return [(1, int(q is not None))] + ([(4, q.id), (32, q.addr), (8, q.len), (3, q.size), (2, q.burst), (2, q.lock)] if q else [(51, 0)])


class Enc:
    """Labels of the model become 32-bit words."""

    def __init__(self):
        self.t = {}

    def word(self, x):
        if x is None or x == 0:
            return 0
        if x not in self.t:
            self.t[x] = (0x9E3779B1 * (len(self.t) + 1)) & 0xFFFFFFFF
        return self.t[x]

    def words(self, xs):
        return sum(self.word(x) << (32 * k) for k, x in enumerate(xs))


def line(e, t, rst):
    if t is None or rst:
        return [(1, 1)] + [(1, 0)] * 600
    i, o = t
    f = [(1, 0)] + req(i["aw"]) + req(i["ar"])
    w = i["w"]
    f += [(1, 1), (4, w[0]), (128, e.words(w[1])), (16, sum(s << (4 * k) for k, s in enumerate(w[2]))), (1, int(w[4]))] if w else [(150, 0)]
    b = i["b"]
    f += [(1, 1), (4, b[0]), (2, b[1])] if b else [(7, 0)]
    r = i["r"]
    f += [(1, 1), (4, r[0]), (32, e.word(r[1])), (2, r[2])] if r else [(39, 0)]
    f += [(1, int(bool(i[k + "_rdy"]))) for k in ("ma", "mw", "sb", "mr", "sr")]
    f += [(1, int(bool(o[k]))) for k in ("aw_rdy", "ar_rdy", "w_rdy", "b_rdy", "mr_rdy")]
    f += req(o["ma"]) + req(o["mar"])
    w = o["mw"]
    f += [(1, 1), (4, w[0]), (32, e.word(w[1])), (4, w[2]), (1, int(w[3]))] if w else [(42, 0)]
    b = o["sb"]
    f += [(1, 1), (4, b[0]), (2, b[1])] if b else [(7, 0)]
    r = o["sr"]
    f += [(1, 1), (4, r[0]), (128, e.words(r[1])), (2, r[2]), (1, int(r[3]))] if r else [(136, 0)]
    return f


NBITS = 1 + 2 * 52 + 150 + 7 + 39 + 10 + 2 * 52 + 42 + 7 + 136


def dump(path, bench):
    e, out = Enc(), []
    rows = [None, None] + bench.tr           # two reset cycles, then cycle 0 of the figure
    for t in rows:
        f = line(e, t, t is None)
        v = n = 0
        for wd, x in f:
            if n == NBITS:
                break
            assert 0 <= x < (1 << wd)
            v, n = (v << wd) | x, n + wd
        assert n == NBITS, n
        out.append("%0*x" % ((NBITS + 3) // 4, v))
    with open(path, "w", newline="\n") as fo:
        fo.write("%x\n" % len(rows) + "\n".join(out) + "\n")


def rnd_req(rg, axi3, idv):
    size = rg.randint(0, 4)
    b = rg.choice((INCR, INCR, WRAP, FIXED))
    if b == WRAP:
        n = rg.choice((2, 4, 8, 16)); a = rg.randrange(0, 4096 >> size) << size
    elif b == FIXED:
        n = rg.randint(1, 16 if not axi3 else 6); a = rg.randrange(4096)
    else:
        n = rg.randint(1, 16 if axi3 else rg.choice((4, 40))); a = rg.randrange(0, 4096 - (n << size) + 1)
    lock = int(rg.random() < 0.2 and n <= 16)
    if lock and (b == FIXED or n & (n - 1)):
        lock = 0
    if lock:
        a &= ~((n << size) - 1)
    return Req(idv, 0x10000 * rg.randrange(1, 99) + a, n - 1, size, b, lock)


def random_bench(seed, cfg):
    rg = random.Random(seed)
    axi3 = cfg.get("axi3", False)
    ids = lambda: rg.choice((1, 1, 1, 2, 3))
    aw, ar, ca, cr = [], [], 1, 1
    for _ in range(7):
        aw.append((ca, rnd_req(rg, axi3, ids()))); ca += rg.randint(0, 6)
        ar.append((cr, rnd_req(rg, axi3, ids()))); cr += rg.randint(0, 6)
    p = {k: rg.choice((0, 0.15, 0.5)) for k in ("ma", "mw", "sb", "mr", "sr", "sw")}
    memo = {}
    stall = lambda c, k: memo.setdefault((c, k), rg.random() < p[k])
    resp = [rg.choice((0, 0, 0, 1, 2, 3)) for _ in range(6000)]
    return gw.Bench(cfg=cfg, aw=aw, ar=ar, stall=stall, bresp=resp, rresp=resp[::-1], n=3500, bd=rg.randint(1, 4), rdly=rg.randint(1, 6),
                    strb=lambda t, b: [rg.randint(0, 15) for _ in range(4)])


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    benches, orig = [], gw.Bench.__init__

    def rec(self, cfg=None, **k):
        orig(self, cfg, **k)
        self.cfg = cfg or {}
        benches.append(self)

    gw.Bench.__init__ = rec
    names = list(gw.figures())
    assert len(benches) == len(names) == 18
    group = lambda c: "nosl" if c.get("slices") == "" else "axi3" if c.get("axi3") else "rd2" if c else "def"
    idx = []
    for n, b in zip(names, benches):
        idx.append((group(b.cfg), "WF-" + n))
        dump(os.path.join(out, "%s_WF-%s.hex" % (group(b.cfg), n)), b)
    for g, cfg in (("def", {}), ("axi3", dict(axi3=True, lanes=2)), ("nosl", dict(slices="")),
                   ("nosl3", dict(axi3=True, lanes=2, slices=""))):
        for s in range(6):
            b = random_bench(100 + s, cfg)
            idx.append((g, "RND-%d" % s))
            dump(os.path.join(out, "%s_RND-%d.hex" % (g, s)), b)
    with open(os.path.join(out, "index.json"), "w") as f:
        json.dump(idx, f)
    print(len(idx), "vector files")


if __name__ == "__main__":
    main()
