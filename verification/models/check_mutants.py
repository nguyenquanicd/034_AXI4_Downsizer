"""Negative control: each injected fault of the model must be detected."""
import contextlib
import io
import sys
import types

SRC = open("dns_cycle_model.py", encoding="utf-8").read()
CHK = open("check_model.py", encoding="utf-8").read().replace("range(400000)", "range(30000)")
MUT = {
    "response priority is not DECERR first": ("lo = (a == 3 or b == 3) if hi else (a & b & 1)",
                                              "lo = 0 if hi else (a & b & 1)"),
    "EXOKAY wins over OKAY": ("else (a & b & 1)", "else ((a | b) & 1)"),
    "read ID wait removed": ("(self.rcnt == 0 or self.rid == self.ar.id)", "True"),
    "write ID wait removed": ("if l.cnt and l.id == idv:", "if not self.axi3 or l.cnt and l.id == idv:"),
    "second WRAP segment lost": ("if off:\n", "if off and False:\n"),
    "FIXED handled as INCR": ("elif q.burst == FIXED:", "elif False:"),
    "unaligned start ignored": ("else (1 << rs) - 1)\n", "else 0)\n"),
    "exclusive lock kept on a split": ("lock = 0", "pass"),
    "AXI3 address issued while another burst is sent": ('self.sl["A"].out is None and o["w_lane"] is None:',
                                                        'self.sl["A"].out is None:'),
    "AXI3 address issued before the burst is stored": ("self.ws[4] == k) > n", "self.ws[4] == k) > 0"),
    "WLAST one beat late": ("st[k], rem == 1)", "st[k], rem == 2)"),
    "merged BRESP not cleared": ("ln.resp, ln.cnt = EXOKAY, ln.cnt - 1", "ln.cnt = ln.cnt - 1"),
}
bad = 0
PART = int(sys.argv[1]) if len(sys.argv) > 1 else None   # 0 to 3: one quarter of the list
MUT = {k: v for n, (k, v) in enumerate(MUT.items()) if PART is None or n % 4 == PART}
for name, (a, b) in MUT.items():
    assert SRC.count(a) == 1, name
    mod = types.ModuleType("dns_cycle_model")
    exec(compile(SRC.replace(a, b), "mutant", "exec"), mod.__dict__)
    sys.modules["dns_cycle_model"] = mod
    chk = {"__name__": "chk"}
    exec(compile(CHK, "chk", "exec"), chk)
    res = "NOT DETECTED"
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            chk["check_conv"](600, False)
    except AssertionError:
        res = "detected (conversion check)"
    for cfg in () if res[0] == "d" else ("CFG-AXI4-DEF", "CFG-AXI3-DEF"):
        for seed in (2, 3):
            try:
                chk["run"](chk["CFGS"][cfg], seed, 60)
            except (AssertionError, IndexError, StopIteration, ValueError) as e:
                res = f"detected ({type(e).__name__}: {str(e)[:50]})"
                break
        if res[0] == "d":
            break
    bad += res[0] != "d"
    print(f"{name}: {res}", flush=True)
print("RESULT:", "FAIL" if bad else "PASS", len(MUT), "faults")
