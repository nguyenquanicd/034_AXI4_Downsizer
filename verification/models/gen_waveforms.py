"""WaveJSON sources of the figures of section 10.3, and latency measurement, from the cycle model.

  python gen_waveforms.py OUT_DIR     write dns_wfNNN_*.json
  python gen_waveforms.py measure     print latency and throughput
"""
import json
import sys
from collections import deque
from dns_cycle_model import Downsizer, Req, bursts, FIXED, INCR, WRAP

BT = ["FIXED", "INCR", "WRAP"]
RT = ["OKAY", "EXOKAY", "SLVERR", "DECERR"]


class Bench:
    """Directed run: always-valid manager, in-order subordinate with fixed delays."""

    def __init__(self, cfg=None, aw=(), ar=(), w_at=None, order=None, stall=None, bresp=(),
                 rresp=(), n=60, rst=(), strb=None, bd=2, rdly=3):
        self.d = Downsizer(**(cfg or {}))
        self.aw, self.ar = deque(aw), deque(ar)
        self.stall = stall or (lambda c, k: False)
        self.bresp, self.rresp = deque(bresp), deque(rresp)
        self.tr, self.rst = [], rst
        beats = {}
        names = "ABCDEFG"
        for t, (_, q) in enumerate(aw):
            beats[t] = deque()
            for b in range(q.len + 1):
                lab = f"{names[t]}{b}"
                st = strb(t, b) if strb else [(1 << self.d.mb) - 1] * self.d.ratio
                beats[t].append((q.id, [f"{lab}.{k}" for k in range(self.d.ratio)], st, lab,
                                 b == q.len))
        seq = order or [t for t in beats for _ in beats[t]]
        w = deque(beats[t].popleft() for t in seq)
        mb, rb, wcnt = deque(), deque(), {}
        ropen = deque()
        rlab = deque(f"{names[t]}{b}.{k}" for t, (_, q) in enumerate(ar)
                     for b in range(q.len + 1) for k in self._slots(q, b))
        pend = dict(aw=None, ar=None, w=None, b=None, r=None)
        maw = deque()
        for c in range(n):
            if c in rst:
                self.d.reset()
                self.tr.append(None)
                self.aw.clear(); self.ar.clear(); w.clear(); mb.clear(); rb.clear()
                maw.clear(); wcnt.clear(); ropen.clear()
                pend = dict.fromkeys(pend)
                if c + 1 not in rst and aw:         # the burst is offered again after the release
                    t, q = aw[0]
                    self.aw.append((c + 2, q))
                    w.extend((q.id, [f"B{b}.{k}" for k in range(self.d.ratio)],
                              [15] * self.d.ratio, f"B{b}", b == q.len) for b in range(q.len + 1))
                    w_at = c + 2
                continue
            for k, src in (("aw", self.aw), ("ar", self.ar)):
                if pend[k] is None and src and src[0][0] <= c:
                    pend[k] = src.popleft()[1]
            if pend["w"] is None and w and c >= (w_at if w_at is not None else 2) \
                    and not self.stall(c, "sw"):
                pend["w"] = w.popleft()
            if pend["b"] is None and mb and mb[0][0] <= c:
                pend["b"] = mb.popleft()[1]
            if pend["r"] is None and rb and rb[0][0] <= c:
                pend["r"] = rb.popleft()[1]
            i = dict(pend)
            for k in ("ma", "mw", "sb", "mr", "sr"):
                i[k + "_rdy"] = not self.stall(c, k)
            o = self.d.eval(i)
            self.tr.append((i, o))
            self.d.step(i, o)
            for k, r in (("aw", "aw_rdy"), ("ar", "ar_rdy"), ("w", "w_rdy"), ("b", "b_rdy"),
                         ("r", "mr_rdy")):
                if i[k] is not None and o[r]:
                    pend[k] = None
            if o["ma"] and i["ma_rdy"]:
                maw.append(o["ma"])
            if o["mw"] and i["mw_rdy"] and o["mw"][3]:
                key = o["mw"][0]
                q = next((x for x in maw if x.id == key), None)
                if q:
                    maw.remove(q)
                mb.append((c + bd, (key, self.bresp.popleft() if self.bresp else 0)))
            if o["mar"] and i["mr_rdy"]:
                q = o["mar"]
                t0 = max(c + rdly, rb[-1][0] + 1 if rb else 0)
                for b in range(q.len + 1):
                    rb.append((t0 + b, (q.id, rlab.popleft(),
                                        self.rresp.popleft() if self.rresp else 0)))

    def _slots(self, q, b):
        from dns_cycle_model import BeatAddr
        a = BeatAddr(q, self.d)
        for _ in range(b):
            a.advance()
        lo, hi = a.slots()
        return range(lo, hi + 1)

    # -- wave strings --------------------------------------------------------
    def col(self, f):
        return [None if t is None else f(*t) for t in self.tr]

    def level(self, name, f, idle="0"):
        return name, [idle if t is None else ("1" if f(*t) else "0") for t in self.tr], None

    def bus(self, name, get, rdy, f):
        """A new cell starts at every new beat (after a handshake)."""
        out, lab, prev, hs = [], [], None, True
        for t in self.tr:
            v = None if t is None else get(*t)
            if v is None:
                out.append("x"); lab.append(None); prev, hs = None, True
                continue
            s = str(f(v))
            out.append("=" if hs or prev != s else "."); lab.append(s)
            prev, hs = s, rdy(*t)
        return name, out, lab




def rows(b, want):
    """Signal groups of the wanted channels."""
    d = b.d
    sel = {
        "S-AW": (lambda i, o: i["aw"], lambda i, o: o["aw_rdy"], "i_axi_aw", "o_axi_awready"),
        "S-AR": (lambda i, o: i["ar"], lambda i, o: o["ar_rdy"], "i_axi_ar", "o_axi_arready"),
        "M-AW": (lambda i, o: o["ma"], lambda i, o: i["ma_rdy"], "o_axi_aw", "i_axi_awready"),
        "M-AR": (lambda i, o: o["mar"], lambda i, o: i["mr_rdy"], "o_axi_ar", "i_axi_arready"),
    }
    out = []
    for ch, extra in want:
        g = []
        if ch in sel:
            get, rdy, p, r = sel[ch]
            g.append(b.level(p + "valid", lambda i, o: get(i, o) is not None))
            g.append(b.level(r, rdy))
            fields = {"id": lambda q: q.id, "addr": lambda q: f"{q.addr:X}", "len": lambda q: q.len,
                      "size": lambda q: q.size, "burst": lambda q: BT[q.burst],
                      "lock": lambda q: q.lock}
            for f in extra:
                g.append(b.bus(p + f, get, rdy, fields[f]))
        elif ch == "S-W":
            get, rdy = (lambda i, o: i["w"]), (lambda i, o: o["w_rdy"])
            g += [b.level("i_axi_wvalid", lambda i, o: i["w"] is not None),
                  b.level("o_axi_wready", rdy)]
            if "id" in extra:
                g.append(b.bus("i_axi_wid", get, rdy, lambda v: v[0]))
            g.append(b.bus("i_axi_wdata", get, rdy, lambda v: v[3]))
            if "strb" in extra:
                g.append(b.bus("i_axi_wstrb", get, rdy, lambda v: "%04X" % sum(
                    s << (n * d.mb) for n, s in enumerate(v[2]))))
            g.append(b.level("i_axi_wlast", lambda i, o: i["w"] is not None and i["w"][4]))
        elif ch == "M-W":
            get, rdy = (lambda i, o: o["mw"]), (lambda i, o: i["mw_rdy"])
            g += [b.level("o_axi_wvalid", lambda i, o: o["mw"] is not None),
                  b.level("i_axi_wready", rdy)]
            if "id" in extra:
                g.append(b.bus("o_axi_wid", get, rdy, lambda v: v[0]))
            g.append(b.bus("o_axi_wdata", get, rdy, lambda v: v[1]))
            if "strb" in extra:
                g.append(b.bus("o_axi_wstrb", get, rdy, lambda v: "%X" % v[2]))
            g.append(b.level("o_axi_wlast", lambda i, o: o["mw"] is not None and o["mw"][3]))
        elif ch in ("M-B", "S-B"):
            m = ch == "M-B"
            get = (lambda i, o: i["b"]) if m else (lambda i, o: o["sb"])
            rdy = (lambda i, o: o["b_rdy"]) if m else (lambda i, o: i["sb_rdy"])
            v, r, p = ("i_axi_bvalid", "o_axi_bready", "i_axi_b") if m else \
                ("o_axi_bvalid", "i_axi_bready", "o_axi_b")
            g += [b.level(v, lambda i, o: get(i, o) is not None), b.level(r, rdy)]
            if "id" in extra:
                g.append(b.bus(p + "id", get, rdy, lambda x: x[0]))
            g.append(b.bus(p + "resp", get, rdy, lambda x: RT[x[1]]))
        elif ch == "M-R":
            get, rdy = (lambda i, o: i["r"]), (lambda i, o: o["mr_rdy"])
            g += [b.level("i_axi_rvalid", lambda i, o: i["r"] is not None),
                  b.level("o_axi_rready", rdy),
                  b.bus("i_axi_rdata", get, rdy, lambda v: v[1])]
            if "resp" in extra:
                g.append(b.bus("i_axi_rresp", get, rdy, lambda v: RT[v[2]]))
        elif ch == "S-R":
            get, rdy = (lambda i, o: o["sr"]), (lambda i, o: i["sr_rdy"])
            g += [b.level("o_axi_rvalid", lambda i, o: o["sr"] is not None),
                  b.level("i_axi_rready", rdy),
                  b.bus("o_axi_rdata", get, rdy,
                        lambda v: next(x for x in v[1] if x).split(".")[0])]
            if "id" in extra:
                g.append(b.bus("o_axi_rid", get, rdy, lambda v: v[0]))
            if "resp" in extra:
                g.append(b.bus("o_axi_rresp", get, rdy, lambda v: RT[v[2]]))
            g.append(b.level("o_axi_rlast", lambda i, o: o["sr"] is not None and o["sr"][3]))
        side = {"S": "S side ", "M": "M side "}[ch[0]] + ch[2:]
        out.append((side, g))
    return out


def wave(b, want, keep, title, foot):
    """keep: list of (first, last) cycle ranges that are shown; a gap mark is put between them."""
    def cut(name, chars, labs):
        s, data = "", []
        for n, (a, z) in enumerate(keep):
            if n:
                s += "|"
            shown = None
            for k, c in enumerate(range(a, z + 1)):
                ch = chars[c]
                if labs is not None:
                    if ch == "." and k == 0:
                        ch = "="
                    if ch == "=":
                        data.append(labs[c])
                    if ch == "x" and shown == "x":
                        ch = "."
                    shown = "x" if ch == "x" or (ch == "." and shown == "x") else "="
                elif ch == shown and k:
                    ch = "."
                else:
                    shown = ch
                s += ch
        r = {"name": name, "wave": s}
        if labs is not None:
            r["data"] = data
        return r

    n = sum(z - a + 1 for a, z in keep) + len(keep) - 1
    sig = [{"name": "i_clk_axi", "wave": "p" + "." * (n - 1)}]
    if b.rst:
        sig.append(cut("i_rst_n_axi", ["0" if t is None else "1" for t in b.tr], None))
    cyc = [str(c) for a, z in keep for c in range(a, z + 1)]
    sig.append(cut("cycle", ["="] * len(b.tr), [str(c) for c in range(len(b.tr))]))
    for side, g in rows(b, want):
        sig.append([side] + [cut(*x) for x in g])
    return {"signal": sig, "head": {"text": title}, "foot": {"text": foot}}


A = ("addr", "len", "burst")
Q = lambda addr, bl, size=4, burst=INCR, idv=1, lock=0: Req(idv, addr, bl - 1, size, burst, lock)
WR = [("S-AW", A), ("S-W", ()), ("M-AW", A), ("M-W", ()), ("M-B", ()), ("S-B", ())]
RD = [("S-AR", A), ("M-AR", A), ("M-R", ()), ("S-R", ())]


def uw(t, b):
    return [0, 0xC, 0xF, 0xF] if b == 0 else ([0xF, 0xF, 0x3, 0] if b == 2 else [0xF] * 4)


def figures():
    f = {}
    F = "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."
    b = Bench(aw=[(1, Q(0x1000, 2))], n=24)
    f["001_write_incr"] = wave(b, WR, [(0, 20)], "WF-001 Write INCR: 2 beats of 16 bytes become 8 beats of 4 bytes", F)
    b = Bench(aw=[(1, Q(0x1006, 3))], n=26, strb=uw)
    f["002_write_unaligned"] = wave(
        b, [("S-AW", A), ("S-W", ("strb",)), ("M-AW", A), ("M-W", ("strb",)), ("S-B", ())],
        [(0, 22)], "WF-002 Write INCR, start 0x1006: the first M-side beat is at slot 1", F)
    b = Bench(aw=[(1, Q(0x1000, 65))], n=280)
    f["003_write_split256"] = wave(b, WR, [(0, 8), (257, 273)],
                                   "WF-003 Write INCR of 65 beats: 260 M-side beats, split into 256 and 4", F)
    b = Bench(aw=[(1, Q(0x1010, 2, burst=WRAP))], n=24)
    f["004_write_wrap"] = wave(b, WR, [(0, 20)], "WF-004 Write WRAP: 32-byte container stays one WRAP burst of 8 beats", F)
    b = Bench(aw=[(1, Q(0x1000, 2, burst=FIXED))], n=24)
    f["005_write_fixed"] = wave(b, WR, [(0, 20)], "WF-005 Write FIXED: every S-side beat becomes one INCR burst at the same address", F)
    b = Bench(aw=[(1, Q(0x1004, 4, size=2))], n=20)
    f["006_write_pass"] = wave(b, WR, [(0, 16)], "WF-006 Write pass-through: AxSIZE fits the M side, only the slot is selected", F)
    b = Bench(aw=[(5, Q(0x1000, 2))], n=40, w_at=1,
              stall=lambda c, k: (k == "ma" and c < 12) or (k == "mw" and c in (14, 15, 18)))
    f["007_write_backpress"] = wave(b, WR[:4], [(0, 23)], "WF-007 W before AW, and backpressure on the M-side AW and W", F)
    b = Bench(ar=[(1, Q(0x1000, 2))], n=24)
    f["008_read_incr"] = wave(b, RD, [(0, 19)], "WF-008 Read INCR: 8 beats of 4 bytes are packed into 2 beats of 16 bytes", F)
    b = Bench(ar=[(1, Q(0x1060, 8, burst=WRAP))], n=60)
    f["009_read_wrap_split"] = wave(b, RD, [(0, 20), (36, 44)],
                                    "WF-009 Read WRAP of 128 bytes from 0x1060: INCR of 8 beats, then INCR of 24 beats", F)
    b = Bench(ar=[(1, Q(0x1008, 3, size=2))], n=20)
    f["010_read_pass"] = wave(b, RD, [(0, 15)], "WF-010 Read pass-through: one S-side beat for each M-side beat", F)
    b = Bench(aw=[(1, Q(0x1000, 3, burst=FIXED))], n=30, bresp=[0, 2, 0])
    f["011_bresp_merge"] = wave(b, [("S-AW", A), ("M-AW", A), ("M-W", ()), ("M-B", ()), ("S-B", ())],
                                [(0, 23)], "WF-011 Error: SLVERR on the second of three M-side bursts", F)
    b = Bench(ar=[(1, Q(0x1000, 2))], n=24, rresp=[0, 2, 3, 0, 0, 0, 0, 0])
    f["012_rresp_merge"] = wave(b, [("S-AR", A), ("M-AR", A), ("M-R", ("resp",)), ("S-R", ("resp",))],
                                [(0, 19)], "WF-012 Error: SLVERR and DECERR in beat A0 merge to DECERR; beat A1 is OKAY", F)
    b = Bench(ar=[(1, Q(0x1000, 1, lock=1)), (2, Q(0x1080, 8, lock=1))], n=60, rresp=[1] * 4)
    f["013_exclusive"] = wave(b, [("S-AR", A + ("lock",)), ("M-AR", A + ("lock",)), ("M-R", ("resp",)),
                                  ("S-R", ("resp",))], [(0, 19), (42, 48)],
                              "WF-013 Exclusive: 4 beats keep the lock; 32 beats clear it and answer OKAY", F)
    b = Bench(cfg=dict(rd_depth=2), n=50,
              ar=[(1, Q(0x1000, 1)), (2, Q(0x1100, 1)), (3, Q(0x1200, 1)), (4, Q(0x1300, 1, idv=2))])
    f["014_id_wait_full"] = wave(b, [("S-AR", ("id", "addr")), ("M-AR", ("id", "addr")), ("M-R", ()),
                                     ("S-R", ("id",))], [(0, 31)],
                                 "WF-014 Read depth 2: the third request waits for a free entry, then ID 2 waits for ID 1", F)
    b = Bench(aw=[(1, Q(0x1000, 2))], n=32, rst=(9, 10))
    f["015_reset"] = wave(b, WR[:4], [(0, 25)], "WF-015 Reset during a write; a new write B after the release", F)
    b = Bench(cfg=dict(axi3=True, lanes=2), n=40, order=[0, 1, 0, 1],
              aw=[(1, Q(0x1000, 2, idv=1)), (2, Q(0x2000, 2, idv=2))])
    f["016_axi3_interleave"] = wave(
        b, [("S-AW", ("id", "addr", "len")), ("S-W", ("id",)), ("M-AW", ("id", "addr", "len")),
            ("M-W", ("id",)), ("S-B", ("id",))], [(0, 38)],
        "WF-016 AXI3 write data interleave, depth 2: each burst is sent when it is complete", F)
    b = Bench(cfg=dict(slices=""), aw=[(1, Q(0x1000, 2))], n=24)
    f["017_write_no_slice"] = wave(b, WR, [(0, 18)], "WF-017 The write of WF-001 with all register slices off", F)
    b = Bench(cfg=dict(slices=""), ar=[(1, Q(0x1000, 2))], n=24)
    f["018_read_no_slice"] = wave(b, RD, [(0, 17)], "WF-018 The read of WF-008 with all register slices off", F)
    return f


def measure():
    def first(b, f):
        return next(c for c, t in enumerate(b.tr) if t and f(*t))

    for name, cfg in (("AXI4 slices on", {}), ("AXI4 slices off", dict(slices="")),
                      ("AXI3 slices on", dict(axi3=True, lanes=2)),
                      ("AXI3 slices off", dict(axi3=True, lanes=2, slices=""))):
        b = Bench(cfg=cfg, aw=[(1, Q(0, 2))], ar=[(1, Q(0, 2))], n=60)
        t = b.tr
        aw = first(b, lambda i, o: i["aw"] and o["aw_rdy"])
        w = first(b, lambda i, o: i["w"] and o["w_rdy"])
        r4 = [c for c, x in enumerate(t) if x[0]["r"] and x[1]["mr_rdy"]][3]
        print(name, "| AW", first(b, lambda i, o: o["ma"]) - aw,
              "| first M W after S AW", first(b, lambda i, o: o["mw"]) - aw,
              "| AR", first(b, lambda i, o: o["mar"]) - first(b, lambda i, o: i["ar"] and o["ar_rdy"]),
              "| R last M beat to S", first(b, lambda i, o: o["sr"]) - r4,
              "| B", first(b, lambda i, o: o["sb"]) - first(b, lambda i, o: i["b"]))
        # W stage latency when the address is already issued
        b = Bench(cfg=cfg, aw=[(1, Q(0, 2))], n=60, w_at=20)
        print("   W handshake to M-side WVALID:", first(b, lambda i, o: o["mw"]) -
              first(b, lambda i, o: i["w"] and o["w_rdy"]))
        for lab, q in (("INCR 16 x 16 B", Q(0, 16)), ("pass-through 16 x 4 B", Q(0, 16, size=2))):
            b = Bench(cfg=dict(cfg, wr_depth=8, rd_depth=8), aw=[(1, q)] * 6, ar=[(1, q)] * 6, n=700, bd=1)
            mw = [c for c, x in enumerate(b.tr) if x[1]["mw"] and x[0]["mw_rdy"]]
            mr = [c for c, x in enumerate(b.tr) if x[0]["r"] and x[1]["mr_rdy"]]
            print(f"   {lab}: M-side W {len(mw)} beats in {mw[-1]-mw[0]+1} cycles, "
                  f"R {len(mr)} beats in {mr[-1]-mr[0]+1} cycles")


if __name__ == "__main__":
    if sys.argv[1] == "measure":
        measure()
    else:
        for k, v in figures().items():
            with open(f"{sys.argv[1]}/dns_wf{k}.json", "w", encoding="utf-8", newline="\n") as fh:
                json.dump(v, fh, indent=1)
                fh.write("\n")
        print("written")
