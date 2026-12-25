"""WaveJSON sources of the module waveforms (section 8 of the module specifications).

  python gen_module_waveforms.py OUT_DIR
"""
import json
import sys
from dns_cycle_model import BeatAddr, Downsizer, FIXED, INCR, Slice, Split, WRAP
from gen_waveforms import BT, RT, Bench, Q


def bits(name, vals):
    w, prev = "", None
    for v in vals:
        c = "1" if v else "0"
        w += "." if c == prev else c
        prev = c
    return {"name": name, "wave": w}


def bus(name, vals):
    """None is 'no valid value'."""
    w, d, prev = "", [], object()
    for v in vals:
        if v is None:
            w += "." if prev is None else "x"
        elif v == prev:
            w += "."
        else:
            w += "="
            d.append(str(v))
        prev = v
    return {"name": name, "wave": w, "data": d}


def doc(title, foot, n, *groups):
    sig = [{"name": "i_clk_axi", "wave": "p" + "." * (n - 1)}, bus("cycle", list(range(n)))]
    for g in groups:
        sig.append([g[0]] + [dict(x, wave=x["wave"][:n], data=x.get("data", [])) if "data" in x
                             else dict(x, wave=x["wave"][:n]) for x in g[1:]])
    return {"signal": sig, "head": {"text": title}, "foot": {"text": foot}}


class Probe(Bench):
    """Bench that also records internal registers at the start of every cycle."""

    def __init__(self, probe, **kw):
        self.probe, self.pr = probe, []
        real = Downsizer.eval

        def ev(d, i):
            o = real(d, i)
            self.pr.append(probe(d, i, o))
            return o
        Downsizer.eval = ev
        try:
            super().__init__(**kw)
        finally:
            Downsizer.eval = real

    def c(self, k):
        return [p[k] for p in self.pr]


def wr_probe(d, i, o):
    ws, l = d.ws, d.lanes
    return dict(
        wv=i["w"] is not None, wr=o["w_rdy"], wd=i["w"] and i["w"][3], wid=i["w"] and i["w"][0],
        wa=d.wa and d.wa[3], ws=ws is not None, slot=ws and ws[2], last=ws and ws[3],
        lane=ws and ws[4], b0=len(l[0].buf), b1=len(l[1].buf) if len(l) > 1 else 0, f0=l[0].full,
        f1=l[1].full if len(l) > 1 else False, upid=o["w_up"] and o["w_up"][0], up=o["w_up"] and o["w_up"][1], fire=o["w_fire"],
        wl=bool(o["w_up"] and o["w_up"][3]), uprdy=d.sl["W"].ready(i["mw_rdy"], d.run),
        opn=d.opn, av=o["a_up"] is not None, aa=o["a_up"] and f"{o['a_up'].addr:X}",
        al=o["a_up"] and o["a_up"].len, afire=o["a_fire"], push=o["push"] is not None,
        bv=i["b"] is not None, br=o["b_rdy"], bre=i["b"] and RT[i["b"][1]],
        bup=o["b_up"] is not None, bupr=o["b_up"] and RT[o["b_up"][1]],
        resp=RT[l[0].resp], cnt=l[0].cnt, brem=l[0].brem, lenn=len(l[0].lenq), respn=len(l[0].respq),
        attr=len(l[0].q), pushed=l[0].pushed, go=o["aw_go"] is not None,
        cnt1=l[1].cnt if len(l) > 1 else 0,
        lid=l[0].id if l[0].cnt else None, lid1=l[1].id if len(l) > 1 and l[1].cnt else None,
        aws=d.aw is not None, awid=d.aw and d.aw.id, awr=o["aw_rdy"], awv=i["aw"] is not None)


def rd_probe(d, i, o):
    rw = d.rw
    return dict(
        arv=i["ar"] is not None, arr=o["ar_rdy"], arid=i["ar"] and i["ar"].id, st=d.ar is not None,
        stid=d.ar and d.ar.id, go=o["ar_go"], cnt=d.rcnt, rid=d.rid if d.rcnt else None,
        rv=i["r"] is not None, rr=o["mr_rdy"], rd=i["r"] and i["r"][1], rs=i["r"] and RT[i["r"][2]],
        full=bool(rw and rw[4]), slot=rw[5] if rw and not rw[4] else None,
        wresp=rw and RT[rw[1]], upv=o["sr_up"] is not None, upl=bool(o["sr_up"] and o["sr_up"][3]),
        uprdy=d.sl["r"].ready(i["sr_rdy"], d.run))


F = "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."


def split_wave(title, reqs, n, rdy=lambda c: True, max_beats=256):
    d = Downsizer(axi3=max_beats == 16)
    s, reqs, r = Split(d), list(reqs), []
    for c in range(n):
        fire = s.out() is not None and rdy(c)
        take = bool(reqs) and s.can_take(fire)
        o = s.out()
        r.append(dict(iv=bool(reqs), ir=s.can_take(fire), ia=reqs[0] if reqs else None,
                      dv=s.dec is not None, ov=o is not None, o=o, rdy=rdy(c), st=state(s)))
        s.step(fire, reqs[0] if take else None)
        if take:
            reqs.pop(0)
    col = lambda f: [f(x) for x in r]
    q = lambda k: (lambda x: None if x["ia"] is None else k(x["ia"]))
    m = lambda k: (lambda x: None if x["o"] is None else k(x["o"][0]))
    return doc(title, F, n,
               ["request in", bits("i_req_valid", col(lambda x: x["iv"])), bits("o_req_ready", col(lambda x: x["ir"])),
                bus("i_req_addr", col(q(lambda v: f"{v.addr:X}"))), bus("i_req_len", col(q(lambda v: v.len))),
                bus("i_req_size", col(q(lambda v: v.size))), bus("i_req_burst", col(q(lambda v: BT[v.burst]))),
                bus("i_req_lock", col(q(lambda v: v.lock)))],
               ["state", bits("reg_dec_valid", col(lambda x: x["dv"])), bus("reg_fsm_split_current_state", col(lambda x: x["st"]))],
               ["burst out", bits("o_bst_valid", col(lambda x: x["ov"])), bits("i_bst_ready", col(lambda x: x["rdy"])),
                bus("o_bst_addr", col(m(lambda v: f"{v.addr:X}"))), bus("o_bst_len", col(m(lambda v: v.len))),
                bus("o_bst_burst", col(m(lambda v: BT[v.burst]))), bus("o_bst_lock", col(m(lambda v: v.lock))),
                bits("o_bst_last", col(lambda x: x["o"] is not None and x["o"][1]))])


def state(s):
    """Name of the FSM state of section 10.1 for the request in the loop."""
    if not s.loop:
        return "IDLE"
    return s.names[-len(s.loop)]


_step = Split.step


def step(self, fire, new):
    load = self.dec if self.dec is not None and (not self.loop or (fire and len(self.loop) == 1)) else None
    _step(self, fire, new)
    if load is not None:
        names = []
        for b, _ in self.loop:
            if load.burst == WRAP and b.burst == INCR and b.addr < load.addr:
                names.append("SEG1")
            else:
                names.append("SEG0")
        self.names = names


Split.step = step


def beat_wave(title, q, n, stall=()):
    d = Downsizer()
    b, r = BeatAddr(q, d), []
    for c in range(n):
        if b.n > q.len:
            r.append(None)
            continue
        k0, k1 = b.slots()
        adv = c not in stall
        r.append((f"{b.lo:X}", b.n, k0, k1, b.last(), adv))
        if adv:
            b.advance()
    col = lambda k: [None if x is None else x[k] for x in r]
    return doc(title, F, n,
               ["entry", bits("o_ent_valid", [x is not None for x in r]),
                bus("w_ent_addr", [None if x is None else f"{q.addr & 15:X}" for x in r]),
                bus("w_ent_size", [None if x is None else q.size for x in r]),
                bus("w_ent_burst", [None if x is None else BT[q.burst] for x in r])],
               ["beat", bits("i_beat_nxt", [bool(x and x[5]) for x in r]), bus("w_beat_addr", col(0)),
                bus("reg_beat_cnt", col(1)), bus("o_slot_first", col(2)), bus("o_slot_last", col(3)),
                bits("o_beat_last", [bool(x and x[4]) for x in r])])


def slice_wave(title, en, rdy, n, count=6):
    s, src, r = Slice(en), 0, []
    run = False
    for c in range(n):
        up = f"D{src}" if src < count and c >= 1 else None
        dn = c not in rdy
        ir = s.ready(dn, run)
        r.append((up is not None, ir, up, s.valid(up) is not None, dn, s.valid(up),
                  s.skid is not None))
        fire = up is not None and ir
        s.step(up, fire, dn)
        run = True
        src += fire
    col = lambda k: [x[k] for x in r]
    return doc(title, F, n,
               ["in", bits("i_up_valid", col(0)), bits("o_up_ready", col(1)), bus("i_up_data", col(2))],
               ["state", bits("reg_skid_valid", col(6))],
               ["out", bits("o_dn_valid", col(3)), bits("i_dn_ready", col(4)), bus("o_dn_data", col(5))])


def run_wave(title, rst):
    """Run flag: cleared by the reset at once, set at the first edge that samples the reset at 1."""
    run, vals = 0, []
    for k, r in enumerate(rst):
        run = 1 if r and k and rst[k - 1] else 0
        vals.append(run)
    return doc(title, "The reset is released synchronously. o_run follows at the next rising edge.", len(rst),
               ["reset", bits("i_rst_n_axi", rst)], ["out", bits("o_run", vals)])


def figures():
    f = {}
    W3 = dict(axi3=True, lanes=2)
    il = dict(cfg=W3, n=44, order=[0, 1, 0, 1], aw=[(1, Q(0x1000, 2, idv=1)), (2, Q(0x2000, 2, idv=2))])
    p = Probe(wr_probe, aw=[(1, Q(0x1000, 2))], n=30, stall=lambda c, k: k == "mw" and c in (8, 9, 10))
    f["m01_serialize"] = doc(
        "MWF-01 Write beats are cut into slots; the W slice fills when the M side stalls", F, 20,
        ["S side W", bits("i_axi_wvalid", p.c("wv")), bits("o_axi_wready", p.c("wr")), bus("i_axi_wdata", p.c("wd"))],
        ["W stage", bits("reg_ws_valid", p.c("ws")), bus("reg_ws_slot", p.c("slot")), bus("reg_ws_slot_last", p.c("last"))],
        ["to W slice", bus("w_up_wdata", p.c("up")), bits("w_lane_beat_last", p.c("wl")), bits("w_up_wready", p.c("uprdy"))])
    p = Probe(wr_probe, **il)
    f["m01_lane_select"] = doc(
        "MWF-02 AXI3: each beat goes to the buffer of its lane; a burst opens when all its beats are stored", F, 36,
        ["S side W", bits("i_axi_wvalid", p.c("wv")), bits("o_axi_wready", p.c("wr")), bus("i_axi_wid", p.c("wid"))],
        ["stages", bus("reg_wa_data", p.c("wa")), bits("reg_ws_valid", p.c("ws")), bus("reg_ws_lane", p.c("lane")),
         bus("reg_ws_slot", p.c("slot"))],
        ["lane buffers", bus("gen_buf[0].w_buf_cnt", p.c("b0")), bus("gen_buf[1].w_buf_cnt", p.c("b1")),
         bits("reg_bst_full[0]", p.c("f0")), bits("reg_bst_full[1]", p.c("f1"))],
        ["AW select", bits("u_lane.w_len_push", p.c("push")), bits("w_up_awvalid", p.c("av")),
         bus("w_up_aw (address)", p.c("aa"))],
        ["to W slice", bits("w_up_wfire", p.c("fire")), bus("w_up_wid", p.c("upid"))])
    p = Probe(wr_probe, aw=[(1, Q(0x1000, 3, burst=FIXED))], n=30, bresp=[0, 2, 0])
    f["m01_resp_error"] = doc(
        "MWF-03 Error: SLVERR of the second of three bursts is kept until the last response", F, 27,
        ["M side B", bits("i_axi_bvalid", p.c("bv")), bits("o_axi_bready", p.c("br")), bus("i_axi_bresp", p.c("bre"))],
        ["lane", bus("u_lane.reg_resp_merged", p.c("resp")), bus("u_lane.reg_txn_cnt", p.c("cnt"))],
        ["to B slice", bits("w_up_bvalid", p.c("bup")), bus("w_up_bresp", p.c("bupr"))])
    p = Probe(wr_probe, aw=[(1, Q(0x1000, 3, burst=FIXED))], n=30, cfg=dict(slices="WBRr"),
              stall=lambda c, k: k == "ma" and c < 8)
    f["m02_lane_track"] = doc(
        "MWF-01 AW slice off: burst lengths are queued when AWVALID is first presented, even if AWREADY is low", F, 27,
        ["request", bits("i_req_valid", p.c("go")), bus("reg_txn_cnt", p.c("cnt"))],
        ["burst out", bits("o_bst_valid", p.c("av")), bits("i_bst_ready", p.c("afire")), bits("w_len_push", p.c("push")),
         bits("reg_pushed", p.c("pushed"))],
        ["beats", bus("w_len_cnt", p.c("lenn")), bus("reg_beat_rem", p.c("brem")), bits("i_beat_fire", p.c("fire")),
         bits("o_beat_last", p.c("wl"))],
        ["response", bus("u_resp_fifo.o_count", p.c("respn")), bits("i_resp_valid", p.c("bv")), bits("o_resp_last", p.c("bup"))])
    p = Probe(wr_probe, aw=[(1, Q(0x1000, 2, burst=FIXED))], n=30, bresp=[3, 2])
    f["m02_resp_priority"] = doc(
        "MWF-02 Error: DECERR then SLVERR; the merged response is DECERR and the register is cleared", F, 24,
        ["response", bits("i_resp_valid", p.c("bv")), bus("i_resp_code", p.c("bre")), bus("u_resp_fifo.o_count", p.c("respn")),
         bus("reg_resp_merged", p.c("resp")), bits("o_resp_last", p.c("bup")), bus("o_resp_code", p.c("bupr"))],
        ["lane", bus("reg_txn_cnt", p.c("cnt"))])
    ar = [(1, Q(0x1000, 1)), (2, Q(0x1100, 1)), (3, Q(0x1300, 1, idv=2))]
    p = Probe(rd_probe, ar=ar, n=34)
    f["m03_id_wait"] = doc(
        "MWF-01 Two requests of ID 1 are in flight; ID 2 waits until both are finished", F, 28,
        ["S side AR", bits("i_axi_arvalid", p.c("arv")), bits("o_axi_arready", p.c("arr")), bus("i_axi_arid", p.c("arid"))],
        ["AR stage", bits("reg_ar_valid", p.c("st")), bus("reg_ar_id", p.c("stid")), bits("w_ar_go", p.c("go"))],
        ["ID rule", bus("reg_rd_id", p.c("rid")), bus("reg_rd_cnt", p.c("cnt"))],
        ["M side R", bits("i_axi_rvalid", p.c("rv")), bus("i_axi_rdata", p.c("rd"))])
    p = Probe(rd_probe, ar=[(1, Q(0x1008, 4))], n=40, rresp=[0, 0, 0, 2] + [0] * 10,
              stall=lambda c, k: k == "sr" and 10 <= c <= 21)
    f["m03_pack_error"] = doc(
        "MWF-02 Unaligned read: slots 2 and 3, then 0 to 3; SLVERR in the second beat; S side stall to cycle 21", F, 30,
        ["M side R", bits("i_axi_rvalid", p.c("rv")), bits("o_axi_rready", p.c("rr")), bus("i_axi_rdata", p.c("rd")),
         bus("i_axi_rresp", p.c("rs"))],
        ["word register", bus("reg_word_slot", p.c("slot")), bits("reg_word_full", p.c("full")),
         bus("reg_word_resp", p.c("wresp"))],
        ["to R slice", bits("reg_word_full", p.c("upv")), bits("w_up_rready", p.c("uprdy")), bits("full & reg_word_last", p.c("upl"))])
    ar = [(1, Q(0x1000, 1)), (2, Q(0x1100, 1)), (3, Q(0x1200, 1)), (4, Q(0x1300, 1)), (5, Q(0x1400, 1)), (6, Q(0x1500, 1))]
    p = Probe(rd_probe, ar=ar, n=34, cfg=dict(rd_depth=2))
    f["m03_full"] = doc(
        "MWF-03 Read depth 2: the queue is full and the AR stage holds the next request", F, 26,
        ["S side AR", bits("i_axi_arvalid", p.c("arv")), bits("o_axi_arready", p.c("arr"))],
        ["AR stage", bits("reg_ar_valid", p.c("st")), bits("w_ar_go", p.c("go")), bus("reg_rd_cnt", p.c("cnt"))],
        ["word register", bits("reg_word_full", p.c("full")), bits("full & reg_word_last", p.c("upl"))])
    f["m04_incr_wrap"] = split_wave(
        "MWF-01 INCR of 8 beats, then WRAP of 8 beats at 0x1060 (two segments), back to back",
        [Q(0x1000, 2), Q(0x1060, 8, burst=WRAP)], 9)
    f["m04_fixed_stall"] = split_wave(
        "MWF-02 FIXED of 3 beats at 0x1004; the receiver stalls in cycles 3 and 4",
        [Q(0x1004, 3, burst=FIXED)], 11, lambda c: c not in (3, 4))
    f["m04_lock_pass"] = split_wave(
        "MWF-03 Lock kept (4 beats), lock cleared (32 beats), pass-through with lock",
        [Q(0x1000, 1, lock=1), Q(0x1080, 8, lock=1), Q(0x1004, 1, size=2, lock=1)], 9)
    f["m04_axi3_chunk"] = split_wave(
        "MWF-04 AXI3: INCR of 11 beats of 16 bytes, 44 beats in bursts of 16, 16 and 12",
        [Q(0x1000, 11)], 8, max_beats=16)
    f["m05_incr"] = beat_wave("MWF-01 INCR, 16-byte beats from offset 6", Q(0x1006, 3), 6)
    f["m05_wrap"] = beat_wave("MWF-02 Narrow WRAP, 4 beats of 8 bytes from offset 8, one wait cycle",
                              Q(0x1008, 4, size=3, burst=WRAP), 8, (1,))
    f["m05_fixed"] = beat_wave("MWF-03 FIXED, 3 beats of 8 bytes at offset 0xC", Q(0x100C, 3, size=3, burst=FIXED), 6)
    f["m06_stall"] = slice_wave("MWF-01 Slice on: full rate, then a stall fills the skid register", True, (4, 5, 6), 13)
    f["m06_bypass"] = slice_wave("MWF-02 Slice off: valid, data and ready are wires", False, (4, 5), 11)
    f["m07_reset"] = run_wave("MWF-01 Release of the reset, then a second reset", [0, 0, 0, 1, 1, 1, 1, 0, 0, 1, 1, 1])
    return f


if __name__ == "__main__":
    for k, v in figures().items():
        with open(f"{sys.argv[1]}/dns_{k}.json", "w", encoding="utf-8", newline="\n") as fh:
            json.dump(v, fh, indent=1)
            fh.write("\n")
    print("written")
