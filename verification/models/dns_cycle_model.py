"""Cycle model of the AXI4/AXI3 downsizer, written from the specification.

It is not RTL. One call of step() is one rising edge of i_clk_axi.
Data and strobes of a beat are lists with one item per slot (M-side word):
the item is any token, so a figure can use labels and a test can use bytes.
"""
from collections import deque, namedtuple

FIXED, INCR, WRAP = 0, 1, 2
OKAY, EXOKAY, SLVERR, DECERR = 0, 1, 2, 3
Req = namedtuple("Req", "id addr len size burst lock")


def log2(v):
    return v.bit_length() - 1


def merge(a, b):
    """Merged response, REQ-ERR-001: DECERR > SLVERR > OKAY > EXOKAY."""
    hi = (a | b) & 2
    lo = (a == 3 or b == 3) if hi else (a & b & 1)
    return hi | int(lo)


def decode(q, lm, max_beats):
    """Closed form of the conversion (section 10.2). No multiply, no remainder."""
    if q.size <= lm:
        return None
    rs = q.size - lm
    word = (q.addr >> lm) & ((4096 >> lm) - 1)
    inc = (q.len + 1) << rs
    span = (q.len << rs) | ((1 << rs) - 1)
    off = word & (span if q.burst == WRAP else (1 << rs) - 1)
    n0 = (span ^ off) + 1          # equals inc - off: off only has bits that are 1 in span
    lock = q.lock
    if q.lock == 1 and (inc > 16 or (q.burst == FIXED and q.len != 0)):
        lock = 0
    if q.burst == WRAP:
        if inc <= 16:
            segs = [(q.addr, inc, WRAP)]
        else:
            segs = [(q.addr, n0, INCR)]
            if off:
                segs.append((q.addr & ~((span << lm) | ((1 << lm) - 1)), off, INCR))
    elif q.burst == FIXED:
        segs = [(q.addr, (((1 << rs) - 1) ^ off) + 1, INCR)] * (q.len + 1)
    else:
        segs = [(q.addr, n0, INCR)]
    return segs, lock


def bursts(q, lm, max_beats):
    """All M-side requests of one S-side request, with the last flag."""
    d = decode(q, lm, max_beats)
    if d is None:
        return [(q, True)]
    segs, lock = d
    out = []
    for addr, n, typ in segs:
        while n:
            c = min(n, max_beats)
            out.append(Req(q.id, addr, c - 1, lm, typ, lock))
            addr = ((addr >> lm) + c) << lm
            n -= c
    return [(b, i == len(out) - 1) for i, b in enumerate(out)]


class Slice:
    """Output register plus skid register with a registered READY; or wires."""

    def __init__(self, en):
        self.en = en
        self.reset()

    def reset(self):
        self.out, self.skid, self.rdy = None, None, False

    def ready(self, dn_ready, run):
        return self.rdy if self.en else (dn_ready and run)

    def valid(self, up):
        return self.out if self.en else up

    def step(self, up, fire_in, dn_ready):
        if not self.en:
            return
        if self.out is None or dn_ready:
            if self.skid is not None:
                self.out, self.skid = self.skid, None
            else:
                self.out = up if fire_in else None
        elif fire_in:
            self.skid = up
        self.rdy = self.skid is None


class Split:
    """Decode stage and split loop: one M-side request per cycle."""

    def __init__(self, m):
        self.m = m
        self.dec, self.loop = None, deque()

    def can_take(self, fire):
        loop_free = not self.loop or (fire and len(self.loop) == 1)
        return self.dec is None or loop_free

    def out(self):
        return self.loop[0] if self.loop else None

    def step(self, fire, new):
        if fire:
            self.loop.popleft()
        if self.dec is not None and not self.loop:
            self.loop.extend(bursts(self.dec, self.m.lm, self.m.max_beats))
            self.dec = None
        if new is not None:
            assert self.dec is None
            self.dec = new


class BeatAddr:
    """Low address of each S beat; first and last slot of the beat."""

    def __init__(self, q, m):
        self.q, self.m, self.n = q, m, 0
        self.lo = q.addr & (m.sb - 1)

    def slots(self):
        nb = (1 << self.q.size) - 1
        return self.lo >> self.m.lm, ((self.lo | nb) & (self.m.sb - 1)) >> self.m.lm

    def last(self):
        return self.n == self.q.len

    def advance(self):
        q, nb = self.q, 1 << self.q.size
        t = ((self.lo | (nb - 1)) + 1) & (self.m.sb - 1)
        if q.burst == WRAP:
            mask = (q.len << q.size) | (nb - 1)
            t = (self.lo & ~mask) | (t & mask)
        if q.burst != FIXED:
            self.lo = t & (self.m.sb - 1)
        self.n += 1


class Lane:
    def __init__(self, m):
        self.id, self.cnt = None, 0
        self.split = Split(m)
        self.q = deque()          # attributes, one per transaction with S beats to take
        self.lenq = deque()       # M-side burst lengths, REQ-FUNC-012
        self.respq = deque()      # last flag of each M-side write burst
        self.brem = 0
        self.resp = EXOKAY
        self.pushed = False
        self.buf = deque()        # stored M-side beats, AXI3 with two or more lanes (DEC-018)
        self.full = False         # a burst waits and all its beats are in the IP


class Downsizer:
    def __init__(self, s=128, m=32, axi3=False, wr_depth=4, rd_depth=4, burst_depth=8,
                 lanes=1, slices="AWBRr"):
        self.sb, self.mb = s // 8, m // 8
        self.lm, self.ratio = log2(self.mb), s // m
        self.axi3, self.max_beats = axi3, 16 if axi3 else 256
        self.wd, self.rd, self.bd, self.nl = wr_depth, rd_depth, burst_depth, lanes
        self.sl = {c: Slice(c in slices) for c in "AWBRr"}  # AW W B AR(R) R(r)
        self.store = axi3 and lanes > 1
        self.reset()

    def reset(self):
        for s in self.sl.values():
            s.reset()
        self.run = False
        self.aw = self.ar = None
        self.aw_hit = None
        self.lanes = [Lane(self) for _ in range(self.nl)]
        self.wa = self.ws = None
        self.opn = None
        self.rr = 0               # first lane of the next round-robin search
        self.rid, self.rcnt = None, 0
        self.rsplit = Split(self)
        self.rq = deque()
        self.rw = None            # [data, resp, id, last, full, slot]

    # -- combinational view of the cycle ------------------------------------
    def eval(self, i):
        """i: aw ar w b r payload or None, and *_rdy of the five outputs."""
        o, run = {}, self.run
        # B: accepted with the state of the B slice only
        o["b_rdy"] = self.sl["B"].ready(i["sb_rdy"], run)
        b_up = None
        if i["b"] is not None:
            ln = self._lane(i["b"][0])
            if ln.respq and ln.respq[0]:
                b_up = (i["b"][0], merge(ln.resp, i["b"][1]))
        o["b_up"] = b_up
        o["sb"] = self.sl["B"].valid(b_up)
        # W: M-side beat from the W stage
        w_rdy = self.sl["W"].ready(i["mw_rdy"], run)
        mw, o["w_lane"] = None, None
        if self.store:            # only the lane with the open burst sends, from its buffer
            for n, ln in enumerate(self.lanes):
                rem = ln.brem or (ln.lenq[0] if ln.lenq else 0)
                if rem:
                    assert o["w_lane"] is None
                    o["w_lane"] = n
                    if ln.buf:
                        mw = (ln.id, *ln.buf[0], rem == 1)
        elif self.ws:
            o["w_lane"] = self.ws[4]
            d, st, k, kl, li, wid = self.ws
            ln = self.lanes[li]
            # the newest burst may be hidden in the skid register of the AW slice (REQ-FUNC-015)
            hidden = not self.axi3 and self.sl["A"].en and not self.sl["A"].rdy and len(ln.lenq) == 1
            rem = ln.brem or (ln.lenq[0] if ln.lenq and not hidden else 0)
            if rem:
                mw = (wid, d[k], st[k], rem == 1)
        o["w_up"], o["w_fire"] = mw, mw is not None and w_rdy
        o["mw"] = self.sl["W"].valid(mw)
        if self.store:            # a slot leaves the W stage when the buffer of its lane has room
            o["ser"] = self.ws is not None and len(self.lanes[self.ws[4]].buf) < self.max_beats
        else:
            o["ser"] = o["w_fire"]
        ws_done = o["ser"] and self.ws[2] == self.ws[3]
        ws_free = self.ws is None or ws_done
        pend = any(l.q for l in self.lanes)
        if self.axi3:
            wl = None
            if self.wa:
                wl = next((n for n, l in enumerate(self.lanes)
                           if l.q and l.id == self.wa[0]), None)
            o["wa_move"] = wl if (wl is not None and ws_free) else None
            if self.wa is None:
                o["w_rdy"] = run and pend
            else:                 # the beat that moves out is still counted in its lane (REQ-FUNC-014)
                more = any(l.q and (n != wl or len(l.q) > 1 or not l.q[0].last()) for n, l in enumerate(self.lanes))
                o["w_rdy"] = run and more and o["wa_move"] is not None
        else:
            o["w_rdy"] = run and pend and ws_free
        o["ws_done"] = ws_done
        # AW: split output, one lane drives the channel
        a_rdy = self.sl["A"].ready(i["ma_rdy"], run)
        o["push"] = None
        sel = None
        if self.axi3:
            if self.opn is not None:
                sel = self.opn
            elif self.store:
                if self.sl["A"].out is None and o["w_lane"] is None:
                    order = [*range(self.rr, self.nl), *range(self.rr)]
                    li = next((n for n in order if self.lanes[n].full), None)
                    if li is not None:
                        sel, o["push"] = li, li
            elif self.ws:
                li = self.ws[4]
                ln = self.lanes[li]
                if (not ln.brem and not ln.lenq and ln.split.out() and
                        self.sl["A"].out is None and len(ln.respq) < self.bd):
                    sel, o["push"] = li, li
        else:
            ln = self.lanes[0]
            if ln.split.out():
                if ln.pushed:
                    sel = 0
                elif len(ln.lenq) < self.bd and len(ln.respq) < self.bd and (self.sl["A"].rdy or not self.sl["A"].en):
                    sel, o["push"] = 0, 0
        up = self.lanes[sel].split.out()[0] if sel is not None else None
        o["a_sel"], o["a_up"], o["a_fire"] = sel, up, up is not None and a_rdy
        o["ma"] = self.sl["A"].valid(up)
        # AW request stage
        o["aw_go"] = None
        if self.aw:
            li = self._pick(self.aw.id) if (not self.axi3 or self.aw_hit) else None
            if li is not None:
                ln = self.lanes[li]
                fire = o["a_fire"] and sel == li
                if ln.cnt < self.wd and ln.split.can_take(fire):
                    o["aw_go"] = li
        o["aw_rdy"] = run and (self.aw is None or o["aw_go"] is not None)
        # AR
        r_rdy = self.sl["R"].ready(i["mr_rdy"], run)
        s = self.rsplit.out()
        o["r_up"], o["ar_fire"] = s[0] if s else None, bool(s) and r_rdy
        o["mar"] = self.sl["R"].valid(o["r_up"])
        o["ar_go"] = bool(self.ar) and (self.rcnt == 0 or self.rid == self.ar.id) and \
            self.rcnt < self.rd and self.rsplit.can_take(o["ar_fire"])
        o["ar_rdy"] = run and (self.ar is None or o["ar_go"])
        # R
        rs_rdy = self.sl["r"].ready(i["sr_rdy"], run)
        full = self.rw is not None and self.rw[4]
        o["sr_up"] = (self.rw[2], tuple(self.rw[0]), self.rw[1], self.rw[3]) if full else None
        o["sr_fire"] = full and rs_rdy
        o["sr"] = self.sl["r"].valid(o["sr_up"])
        o["mr_rdy"] = run and (not full or rs_rdy)
        return o

    def _lane(self, bid):
        if not self.axi3:
            return self.lanes[0]
        return next(l for l in self.lanes if l.cnt and l.id == bid)

    def _pick(self, idv):
        for n, l in enumerate(self.lanes):
            if l.cnt and l.id == idv:
                return n
        return next((n for n, l in enumerate(self.lanes) if not l.cnt), None)

    # -- clock edge ----------------------------------------------------------
    def step(self, i, o):
        pend = [bool(l.split.out()) and not l.pushed and len(l.lenq) < self.bd and len(l.respq) < self.bd
                and l.split.out()[0].len for l in self.lanes]      # AWLEN of the waiting burst or False
        # B
        if i["b"] is not None and o["b_rdy"]:
            ln = self._lane(i["b"][0])
            r = merge(ln.resp, i["b"][1])
            if ln.respq.popleft():
                ln.resp, ln.cnt = EXOKAY, ln.cnt - 1
            else:
                ln.resp = r
        self.sl["B"].step(o["b_up"], o["b_up"] is not None and o["b_rdy"], i["sb_rdy"])
        # M-side W and the W stage
        if o["w_fire"]:
            ln = self.lanes[o["w_lane"]]
            ln.brem = (ln.brem or ln.lenq.popleft()) - 1
            if self.store:
                ln.buf.popleft()
        if o["ser"]:
            if self.store:
                d, st, k = self.ws[:3]
                self.lanes[self.ws[4]].buf.append((d[k], st[k]))
            self.ws = None if o["ws_done"] else self.ws[:2] + (self.ws[2] + 1,) + self.ws[3:]
        self.sl["W"].step(o["w_up"], o["w_fire"], i["mw_rdy"])
        w_in = i["w"] if o["w_rdy"] else None
        if self.axi3:
            if o["wa_move"] is not None:
                self._load_ws(self.wa, o["wa_move"])
                self.wa = None
            if w_in:
                self.wa = w_in
        elif w_in:
            self._load_ws(w_in, 0)
        for k, (l, n) in enumerate(zip(self.lanes, pend)):     # stored beats and a beat that is still in the W stage
            l.full = n is not False and len(l.buf) + (self.ws is not None and self.ws[4] == k) > n
        # AW split
        if o["push"] is not None:
            ln = self.lanes[o["push"]]
            b, last = ln.split.out()
            ln.lenq.append(b.len + 1)
            ln.respq.append(last)
            ln.pushed = True
            if self.axi3:
                self.opn = o["push"]
                self.rr = (o["push"] + 1) % self.nl
        if o["a_fire"]:
            self.lanes[o["a_sel"]].pushed = False
            self.opn = None
        self.sl["A"].step(o["a_up"], o["a_fire"], i["ma_rdy"])
        for n, ln in enumerate(self.lanes):
            go = o["aw_go"] == n
            if go:
                ln.id, ln.cnt = self.aw.id, ln.cnt + 1
                ln.q.append(BeatAddr(self.aw, self))
            ln.split.step(o["a_fire"] and o["a_sel"] == n, self.aw if go else None)
        if o["aw_go"] is not None:
            self.aw, self.aw_hit = None, None
        elif self.aw:
            self.aw_hit = True
        if i["aw"] and o["aw_rdy"]:
            self.aw, self.aw_hit = i["aw"], None
        # R
        if o["sr_fire"]:
            self.rw = None
        self.sl["r"].step(o["sr_up"], o["sr_fire"], i["sr_rdy"])
        if i["r"] is not None and o["mr_rdy"]:
            rid, d, resp = i["r"]
            h = self.rq[0]
            k0, k1 = h.slots()
            if self.rw is None:
                self.rw = [[None] * self.ratio, EXOKAY, rid, h.last(), False, k0]
            self.rw[0][self.rw[5]] = d
            self.rw[1] = merge(self.rw[1], resp)
            if self.rw[5] == k1:
                self.rw[4] = True
                if h.last():
                    self.rq.popleft()
                    self.rcnt -= 1
                else:
                    h.advance()
            self.rw[5] += 1
        # AR
        self.sl["R"].step(o["r_up"], o["ar_fire"], i["mr_rdy"])
        if o["ar_go"]:
            self.rid, self.rcnt = self.ar.id, self.rcnt + 1
            self.rq.append(BeatAddr(self.ar, self))
        self.rsplit.step(o["ar_fire"], self.ar if o["ar_go"] else None)
        if o["ar_go"]:
            self.ar = None
        if i["ar"] and o["ar_rdy"]:
            self.ar = i["ar"]
        self.run = True

    def _load_ws(self, w, li):
        q = self.lanes[li].q
        k0, k1 = q[0].slots()
        self.ws = (w[1], w[2], k0, k1, li, w[0])
        if q[0].last():
            q.popleft()
        else:
            q[0].advance()
