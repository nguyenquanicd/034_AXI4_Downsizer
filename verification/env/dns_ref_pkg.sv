// Reference functions of the AXI downsizer testbench (verification code, not part of the design file set).
//
// Source: specification VLSIT_AXI4_DOWNSIZER_HDS (REQ-FUNC-002 to REQ-FUNC-012, REQ-ERR-001) and IHI 0022H.c
// A3.4.1, A3.4.2. The functions work with plain byte addresses and divisions. They do not use the XOR form, the
// decode stage or any name of the RTL, so an error in the RTL is not repeated here.
`timescale 1ns/1ps
package dns_ref_pkg;

  localparam int FIXED = 0;
  localparam int INCR  = 1;
  localparam int WRAP  = 2;

  typedef struct {
    bit [63:0] addr;
    int        len;
    int        size;
    int        burst;
    int        lock;
  } bst_t;
  typedef bst_t bst_q_t [$];

  // address of beat n (A3.4.1)
  function automatic bit [63:0] beat_addr(input bst_t q, input int n); /* verilator no_inline_task */
    bit [63:0] nb, al, tot, lo, a;
    nb  = 64'd1 << q.size;
    al  = (q.addr / nb) * nb;
    tot = nb * 64'(q.len + 1);
    lo  = (q.addr / tot) * tot;
    if (q.burst == FIXED || n == 0) return q.addr;
    a = al + nb * 64'(n);
    if (q.burst == WRAP && a >= lo + tot) a = a - tot;
    return a;
  endfunction

  // address of the last byte of the beat that starts at a
  function automatic bit [63:0] beat_end(input bit [63:0] a, input int size); /* verilator no_inline_task */
    bit [63:0] nb;
    nb = 64'd1 << size;
    return (a / nb) * nb + nb - 1;
  endfunction

  // bursts of one INCR segment, bytes a to e-1 (REQ-FUNC-004, REQ-FUNC-008)
  function automatic bst_q_t cut_segment(input bit [63:0] a0, input bit [63:0] e, input int lm, input int lmax); /* verilator no_inline_task */
    bst_q_t o;
    bst_t   b;
    bit [63:0] a, m, n;
    m = 64'd1 << lm;
    a = a0;
    while (a < e) begin
      n = (e - (a / m) * m + m - 1) / m;
      if (n > 64'(lmax)) n = 64'(lmax);
      b.addr = a; b.len = int'(n) - 1; b.size = lm; b.burst = INCR; b.lock = 0;
      o.push_back(b);
      a = (a / m) * m + n * m;
    end
    return o;
  endfunction

  // M-side bursts of an S-side transaction (REQ-FUNC-002 to REQ-FUNC-008, REQ-FUNC-011)
  function automatic bst_q_t exp_bursts(input bst_t q, input int lm, input int lmax); /* verilator no_inline_task */
    bst_q_t o, s;
    bst_t   b;
    bit [63:0] nb, m, tot, lo;
    int k, i, keep;
    nb  = 64'd1 << q.size;
    m   = 64'd1 << lm;
    tot = nb * 64'(q.len + 1);
    lo  = (q.addr / tot) * tot;
    if (q.size <= lm) begin
      o.push_back(q);
      return o;
    end
    if (q.burst == FIXED) begin
      for (k = 0; k <= q.len; k++) begin
        s = cut_segment(q.addr, beat_end(q.addr, q.size) + 1, lm, lmax);
        for (i = 0; i < s.size(); i++) o.push_back(s[i]);
      end
    end else if (q.burst == WRAP && tot / m <= 16) begin
      b = q; b.len = int'(tot / m) - 1; b.size = lm;
      o.push_back(b);
    end else if (q.burst == WRAP) begin
      o = cut_segment(q.addr, lo + tot, lm, lmax);
      if (q.addr != lo) begin
        s = cut_segment(lo, q.addr, lm, lmax);
        for (i = 0; i < s.size(); i++) o.push_back(s[i]);
      end
    end else begin
      o = cut_segment(q.addr, (q.addr / nb) * nb + tot, lm, lmax);
    end
    keep = q.lock;
    if (q.lock == 1 && !(o.size() == 1 && o[0].len < 16)) keep = 0;
    for (i = 0; i < o.size(); i++) o[i].lock = keep;
    return o;
  endfunction

  // merged response: DECERR, SLVERR, OKAY, EXOKAY (REQ-ERR-001)
  function automatic int worst(input int a, input int b); /* verilator no_inline_task */
    if (a == 3 || b == 3) return 3;
    if (a == 2 || b == 2) return 2;
    if (a == 0 || b == 0) return 0;
    return 1;
  endfunction

endpackage
