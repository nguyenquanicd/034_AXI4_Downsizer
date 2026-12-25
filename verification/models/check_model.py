"""Checks of the cycle model against the AXI address rules (IHI 0022H.c A3.4).

  python check_model.py conv   closed form of the conversion against a byte list
  python check_model.py traffic SEED   random traffic on every configuration
"""
import random
import sys
from collections import defaultdict, deque
from dns_cycle_model import Downsizer, Req, bursts, log2, FIXED, INCR, WRAP

RANK = [1, 0, 2, 3]          # EXOKAY, OKAY, SLVERR, DECERR: lowest to highest priority


def worst(a, b):
    """Merged response, written independently of the model."""
    return RANK[max(RANK.index(a), RANK.index(b))]


def want_lock(q, lm):
    """AxLOCK expected on the M side, written independently of the model."""
    if q.lock != 1 or q.size <= lm:
        return q.lock
    one_beat_burst = q.burst != FIXED or q.len == 0
    return int(one_beat_burst and (q.len + 1) * (1 << q.size) // (1 << lm) <= 16)


def beat_bytes(q):
    """Byte addresses of every beat, from the pseudocode of A3.4.2."""
    nb, bl = 1 << q.size, q.len + 1
    al, total = q.addr // nb * nb, nb * bl
    lo = q.addr // total * total
    out, a = [], q.addr
    for n in range(bl):
        out.append(list(range(a, a // nb * nb + nb)))
        if q.burst != FIXED:
            a = a // nb * nb + nb
            if q.burst == WRAP and a >= lo + total:
                a = lo
    return out


def legal(q, lm, axi3):
    nb, bl = 1 << q.size, q.len + 1
    assert q.size <= lm
    assert bl <= (16 if axi3 or q.burst != INCR or q.lock == 1 else 256)
    if q.burst == WRAP:
        assert bl in (2, 4, 8, 16) and q.addr % nb == 0
    if q.burst == INCR:
        assert q.addr // 4096 == (q.addr // nb * nb + nb * bl - 1) // 4096
    if q.lock == 1:
        assert q.addr % (nb * bl) == 0 and nb * bl <= 128


def make_req(rnd, ls, axi3, idv, lock=None):
    size = rnd.randint(0, ls) if rnd.random() < .5 else ls
    burst = rnd.choice([FIXED, INCR, INCR, WRAP])
    nb = 1 << size
    if burst == WRAP:
        bl = rnd.choice([2, 4, 8, 16])
        addr = rnd.randrange(4096) // nb * nb
    elif burst == FIXED:
        bl, addr = rnd.randint(1, 16), rnd.randrange(4096)
    else:
        addr = rnd.randrange(4096)
        room = (4096 - addr // nb * nb) // nb
        bl = rnd.randint(1, min(room, 16 if axi3 or rnd.random() < .7 else 256))
    lk = 0
    if rnd.random() < .1:
        if axi3 and rnd.random() < .5:
            lk = 2
        elif burst != FIXED and bl in (1, 2, 4, 8, 16) and nb * bl <= 128:
            lk, addr = 1, addr // (nb * bl) * (nb * bl)
    return Req(idv, addr, bl - 1, size, burst, lk)


def check_conv(rand=6000, sweep=True):
    n = 0
    rnd = random.Random(1)
    for s, m in ((128, 32), (1024, 8), (1024, 512), (64, 32), (256, 64), (16, 8)):
        ls, lm = log2(s // 8), log2(m // 8)
        for axi3 in (False, True):
            mx = 16 if axi3 else 256
            reqs = [make_req(rnd, ls, axi3, 0) for _ in range(rand)]
            for off in range(0, 4096 if sweep else 0, max(1, s // 32)):
                for burst in (FIXED, INCR, WRAP):
                    for bl in ((2, 4, 8, 16) if burst == WRAP else (1, 2, 3, 16)):
                        nb = s // 8
                        if burst == WRAP and off % nb:
                            continue
                        if burst == INCR and off // nb * nb + nb * bl > 4096:
                            continue
                        reqs.append(Req(0, off, bl - 1, ls, burst, 0))
            for q in reqs:
                got = []
                bs = bursts(q, lm, mx)
                for b, _ in bs:
                    legal(b, lm, axi3)
                    got += sum(beat_bytes(b), [])
                    assert b.addr // 4096 == q.addr // 4096
                assert got == sum(beat_bytes(q), []), q
                assert all(b.lock == want_lock(q, lm) for b, _ in bs), q
                assert q.lock != 1 or bs[0][0].lock == 0 or len(bs) == 1
                n += 1
    print(f"conv: {n} transactions, 0 differences")


def run(cfg, seed, txns, reorder=True, late_aw=False):
    """late_aw: the subordinate gives AWREADY only after it took the complete burst (BUG-004)."""
    rnd = random.Random(seed)
    d = Downsizer(**cfg)
    lm, ls, R, mb, sb = d.lm, log2(d.sb), d.ratio, d.mb, d.sb
    ids = 4
    pv, pr = rnd.choice([.4, .8, 1]), rnd.choice([.3, .7, 1])
    # stimulus
    awq = deque(make_req(rnd, ls, d.axi3, rnd.randrange(ids)) for _ in range(txns))
    arq = deque(make_req(rnd, ls, d.axi3, rnd.randrange(ids)) for _ in range(txns))
    wr_log, exp_wr = defaultdict(list), defaultdict(list)
    wsrc, wait_aw = [], 0
    for q in awq:
        beats = []
        for by in beat_bytes(q):
            data = [[rnd.randrange(256) for _ in range(mb)] for _ in range(R)]
            st = [0] * R
            for a in by:
                if rnd.random() < .85:
                    st[a % sb // mb] |= 1 << (a % mb)
                    exp_wr[q.id].append((a, data[a % sb // mb][a % mb]))
            beats.append((q.id, data, st))
        wsrc.append((q.id, deque(beats)))
    wsrc = deque(wsrc)
    exp_b, exp_r = defaultdict(deque), defaultdict(deque)
    for q in awq:
        exp_b[q.id].append(q)
    for q in arq:
        for n, by in enumerate(beat_bytes(q)):
            exp_r[q.id].append((by, n == q.len))
    b_seen = defaultdict(deque)          # responses per id, in order
    r_log = defaultdict(deque)           # bytes returned per id, in order
    m_aw, m_ar = deque(), []             # accepted by the subordinate
    m_w_open = {}
    m_b, wbeats = [], defaultdict(deque)
    pend = dict(aw=None, ar=None, w=None, b=None, r=None)
    w_active, first_order, order_seen = [], deque(), []
    left_b, left_r = txns, txns
    hold = {}
    accepted_aw, w_started = 0, 0
    max_ids = 0
    done, taken = defaultdict(int), defaultdict(int)     # M-side bursts of a stream: complete data, address taken
    for cyc in range(400000):
        if not left_b and not left_r:
            break
        if pend["aw"] is None and awq and rnd.random() < pv:
            pend["aw"] = awq[0]
        if pend["ar"] is None and arq and rnd.random() < pv:
            pend["ar"] = arq[0]
        if pend["w"] is None and rnd.random() < pv:
            # manager interleaves among the oldest transactions, distinct ids
            depth = d.nl if d.axi3 else 1
            pick = []
            for t in list(wsrc)[:depth]:
                if t[0] in [p[0] for p in pick]:
                    break
                pick.append(t)
            if d.axi3:
                pick = pick[:max(0, accepted_aw - (txns - len(wsrc)))]
            # first items follow the address order
            ok = []
            for t in pick:
                ok.append(t)
                if not any(t is x for x in w_active):
                    break
            if ok:
                t = rnd.choice(ok)
                if not any(t is x for x in w_active):
                    w_active.append(t)
                pend["w"] = t[1].popleft()
                if not t[1]:
                    wsrc = deque(x for x in wsrc if x is not t)
                    w_active = [x for x in w_active if x is not t]
        if pend["b"] is None and m_b and rnd.random() < pr:
            first = {}
            for x in m_b:
                first.setdefault(x[0], x)
            x = rnd.choice(list(first.values())) if reorder else m_b[0]
            m_b.remove(x)
            pend["b"] = x
        if pend["r"] is None and m_ar and rnd.random() < pr:
            first = {}
            for x in m_ar:
                first.setdefault(x[0].id, x)
            x = rnd.choice(list(first.values())) if reorder else m_ar[0]
            q, bl = x
            by = bl.popleft()
            data = [rnd.randrange(256) for _ in range(mb)]
            resp = rnd.choice([0, 0, 0, 0, 1 if q.lock == 1 else 0, 2, 3])
            for a in by:
                r_log[q.id].append((a, data[a % mb], resp))
            pend["r"] = (q.id, data, resp)
            if not bl:
                m_ar.remove(x)
        i = dict(pend)
        for k in ("ma_rdy", "mw_rdy", "sb_rdy", "mr_rdy", "sr_rdy"):
            i[k] = rnd.random() < pr
        if late_aw:
            k = hold["ma"].id if "ma" in hold and d.axi3 else 0
            i["ma_rdy"] = "ma" in hold and done[k] > taken[k]
        if cyc == 0:
            i.update(aw=None, ar=None, w=None, b=None, r=None)
        o = d.eval(i)
        # stability of the outputs (REQ-IF-002)
        for k, r in (("ma", "ma_rdy"), ("mw", "mw_rdy"), ("sb", "sb_rdy"), ("mar", "mr_rdy"),
                     ("sr", "sr_rdy")):
            if k in hold:
                assert o[k] == hold[k], (k, cyc)
            hold.pop(k, None)
            if o[k] is not None and not i[r]:
                hold[k] = o[k]
        d.step(i, o)
        if i["aw"] and o["aw_rdy"]:
            awq.popleft(); pend["aw"] = None; accepted_aw += 1
        if i["ar"] and o["ar_rdy"]:
            arq.popleft(); pend["ar"] = None
        if i["w"] and o["w_rdy"]:
            pend["w"] = None
        if i["b"] and o["b_rdy"]:
            pend["b"] = None
        if i["r"] and o["mr_rdy"]:
            pend["r"] = None
        if o["ma"] and i["ma_rdy"]:
            taken[o["ma"].id if d.axi3 else 0] += 1
            legal(o["ma"], lm, d.axi3)
            m_aw.append(o["ma"])
            if d.axi3:
                first_order.append(o["ma"].id)
        max_ids = max(max_ids, sum(1 for l in d.lanes if l.cnt))
        if o["mw"] and i["mw_rdy"]:
            done[o["mw"][0] if d.axi3 else 0] += o["mw"][3]
            wid, data, st, last = o["mw"]
            wbeats[wid if d.axi3 else 0].append((data, st, last))
            if d.axi3 and wid not in m_w_open:      # first data item: order of the addresses
                order_seen.append(wid)
                m_w_open[wid] = 1
            if d.axi3:
                assert len(m_w_open) <= d.nl
                if last:
                    del m_w_open[wid]
        # subordinate consumes write bursts whose data is complete
        for q in list(m_aw):
            key = q.id if d.axi3 else 0
            if any(p is not q and (p.id == q.id or not d.axi3)
                   for p in list(m_aw)[:[x is q for x in m_aw].index(True)]):
                continue
            wb = wbeats[key]
            if len(wb) >= q.len + 1:
                for n, by in enumerate(beat_bytes(q)):
                    data, st, last = wb.popleft()
                    assert last == (n == q.len), "WLAST"
                    ok = sum(1 << (a % mb) for a in by)
                    assert st & ~ok == 0, "strobe outside the beat"
                    wr_log[q.id] += [(a, data[a % mb]) for a in by if st >> (a % mb) & 1]
                resp = rnd.choice([0, 0, 0, 2, 3, 1 if q.lock == 1 else 0])
                m_b.append((q.id, resp))
                b_seen[q.id].append(resp)
                m_aw = deque(x for x in m_aw if x is not q)
        if o["mar"] and i["mr_rdy"]:
            legal(o["mar"], lm, d.axi3)
            m_ar.append((o["mar"], deque(beat_bytes(o["mar"]))))
            assert len({x[0].id for x in m_ar}) == 1, "one read ID at a time"
        if o["sb"] and i["sb_rdy"]:
            bid, resp = o["sb"]
            q = exp_b[bid].popleft()
            e = 1
            for _ in bursts(q, lm, d.max_beats):
                e = worst(e, b_seen[bid].popleft())
            assert e == resp, "BRESP"
            left_b -= 1
        if o["sr"] and i["sr_rdy"]:
            rid, data, resp, last = o["sr"]
            by, l = exp_r[rid].popleft()
            e, used = 1, set()
            for a in by:
                aa, v, rr = r_log[rid].popleft()
                assert a == aa and data[a % sb // mb][a % mb] == v, "RDATA"
                e = worst(e, rr); used.add(a % sb // mb)
            assert e == resp and l == last, "RRESP/RLAST"
            assert all(x is None for n, x in enumerate(data) if n not in used)
            left_r -= not l and 0 or int(l)
    else:
        raise AssertionError(f"deadlock {cfg} seed {seed}")
    assert wr_log == exp_wr or all(wr_log[k] == exp_wr[k] for k in set(wr_log) | set(exp_wr))
    if d.axi3:
        assert order_seen == list(first_order), "AXI3 first data item order"
    return cyc, max_ids


CFGS = {
    "CFG-AXI4-DEF": dict(),
    "CFG-AXI4-BYP": dict(slices=""),
    "CFG-AXI3-DEF": dict(axi3=True, lanes=2),
    "CFG-AXI3-IL4": dict(axi3=True, lanes=4, wr_depth=8, slices="A"),
    "CFG-AXI3-BYP": dict(axi3=True, lanes=2, slices=""),
    "CFG-MIN-RATIO": dict(s=1024, m=512),
    "CFG-MAX-RATIO": dict(s=1024, m=8),
    "CFG-MAX-AXI3": dict(s=1024, m=8, axi3=True, lanes=2),
    "CFG-DEPTH-2": dict(wr_depth=2, rd_depth=2, burst_depth=2),
}

if __name__ == "__main__":
    if sys.argv[1] == "conv":
        check_conv()
    else:
        for name, cfg in CFGS.items():
            for k in range(3):
                n = 12 if "MAX" in name else 120
                seed = int(sys.argv[2]) * 100 + k
                for late in (False, True):
                    c, m = run(cfg, seed, n, late_aw=late)
                    print(f"{name} seed {seed}: {n}+{n} transactions, {c} cycles, max write IDs {m}"
                          f"{', AWREADY after the burst' if late else ''}, PASS")
