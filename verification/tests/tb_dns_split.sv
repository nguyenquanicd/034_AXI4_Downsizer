// TEST-020: burst splitter alone against the reference functions (verification code, not part of the design file set).
//
// Requirement : REQ-RTL-004, REQ-FUNC-002 to REQ-FUNC-008, REQ-FUNC-011
// Flow        : 1. build every legal request: all sizes, burst types, lengths and start words, normal and exclusive;
//               2. put it at the start of a page, or let it end at the 4KB boundary;
//               3. send the requests with random gaps and take the bursts with random stalls;
//               4. compare every burst with dns_ref_pkg::exp_bursts, which does not use any RTL expression.
// Checks      : S01 address, S02 length, S03 size and burst type, S04 lock, S05 last flag, S06 attributes,
//               S07 output stable while stalled, S08 no burst without a request, S09 number of bursts, S10 4KB limit
`timescale 1ns/1ps
module tb_dns_split;
  import dns_ref_pkg::*;

  parameter int S_W  = 128;
  parameter int M_W  = 32;
  parameter int LMAX = 256;
  localparam int LEN_W = $clog2(LMAX);
  localparam int LOCK_W = (LMAX == 256) ? 1 : 2;
  localparam int LS = $clog2(S_W / 8);
  localparam int LM = $clog2(M_W / 8);

  logic              clk = 1'b0;
  logic              rst_n = 1'b1;
  logic              req_valid = 1'b0, req_ready;
  logic [31:0]       req_addr = '0;
  logic [LEN_W-1:0]  req_len = '0;
  logic [2:0]        req_size = '0;
  logic [1:0]        req_burst = '0;
  logic [LOCK_W-1:0] req_lock = '0;
  logic [18:0]       req_side = '0;
  logic              bst_valid, bst_ready = 1'b0, bst_last;
  logic [31:0]       bst_addr;
  logic [LEN_W-1:0]  bst_len;
  logic [2:0]        bst_size;
  logic [1:0]        bst_burst;
  logic [LOCK_W-1:0] bst_lock;
  logic [18:0]       bst_side;

  m_vlsit_dns_burst_split #(
    .PARA_AXI_M_DATA_W(M_W), .PARA_AXI_ADDR_W(32), .PARA_AXI_LEN_W(LEN_W), .PARA_AXI_LOCK_W(LOCK_W), .PARA_SIDE_W(19)
  ) u_dut (
    .i_clk_axi(clk), .i_rst_n_axi(rst_n),
    .i_req_valid(req_valid), .o_req_ready(req_ready), .i_req_addr(req_addr), .i_req_len(req_len), .i_req_size(req_size),
    .i_req_burst(req_burst), .i_req_lock(req_lock), .i_req_side(req_side),
    .o_bst_valid(bst_valid), .i_bst_ready(bst_ready), .o_bst_addr(bst_addr), .o_bst_len(bst_len), .o_bst_size(bst_size),
    .o_bst_burst(bst_burst), .o_bst_lock(bst_lock), .o_bst_side(bst_side), .o_bst_last(bst_last)
  );

  always #5 clk = ~clk;

  typedef struct { bst_t b; bit last; bit [18:0] side; } exp_t;
  exp_t sb [$];
  int   cnt [1:10];
  int   fails = 0, sent = 0, got = 0, want = 0;
  int   cov [3][8];

  function automatic void chk(input int id, input bit ok, input string s);
    cnt[id]++;
    if (!ok) begin
      fails++;
      if (fails < 20) $display("CHECK FAIL @%0t TEST-020 S%02d %s", $time, id, s);
    end
  endfunction

  // output monitor, samples before the clock edge
  logic              h_stall = 1'b0;
  logic [31:0]       h_addr;
  logic [LEN_W-1:0]  h_len;
  logic              h_last;
  exp_t              e;
  always @(posedge clk) begin
    if (h_stall) chk(7, bst_valid && bst_addr == h_addr && bst_len == h_len && bst_last == h_last, "burst changed in a stall");
    h_stall <= bst_valid && !bst_ready; h_addr <= bst_addr; h_len <= bst_len; h_last <= bst_last;
    if (bst_valid && bst_ready) begin
      got++;
      chk(8, sb.size() > 0, "burst without a request");
      if (sb.size() > 0) begin
        e = sb.pop_front();
        chk(1, 64'(bst_addr) == e.b.addr, $sformatf("addr got %h want %h", bst_addr, e.b.addr));
        chk(2, int'(bst_len) == e.b.len, $sformatf("len got %0d want %0d", bst_len, e.b.len));
        chk(3, int'(bst_size) == e.b.size && int'(bst_burst) == e.b.burst, "size or burst type");
        chk(4, int'(bst_lock) == e.b.lock, $sformatf("lock got %0d want %0d, addr %h len %0d burst %0d last %b", bst_lock, e.b.lock, bst_addr, bst_len, bst_burst, e.last));
        chk(5, bst_last == e.last, "last flag");
        chk(6, bst_side == e.side, "attributes");
        if (bst_burst == 2'd1)
          chk(10, int'(bst_addr[11:0]) / (1 << bst_size) + int'(bst_len) < 4096 / (1 << bst_size), "burst crosses 4KB");
      end
    end
    bst_ready <= ($urandom_range(0, 3) != 0);
  end

  task automatic send(input bit [31:0] a, input int len, input int size, input int burst, input int lock);
    bst_t q;  bst_q_t o;  exp_t x;  int i;
    q.addr = 64'(a); q.len = len; q.size = size; q.burst = burst; q.lock = lock;
    o = exp_bursts(q, LM, LMAX);
    x.side = 19'($urandom);
    for (i = 0; i < o.size(); i++) begin
      x.b = o[i]; x.last = (i == o.size() - 1);
      sb.push_back(x);
    end
    want += o.size(); sent++; cov[burst][size]++;
    req_valid <= 1; req_addr <= a; req_len <= LEN_W'(len); req_size <= 3'(size); req_burst <= 2'(burst);
    req_lock <= LOCK_W'(lock); req_side <= x.side;
    do @(posedge clk); while (!req_ready);
    if ($urandom_range(0, 7) == 0) begin
      req_valid <= 0;
      repeat ($urandom_range(1, 3)) @(posedge clk);
    end
  endtask

  // Waveform of the first cycles: +VCD=<file> +VCDCYC=<cycles>
  string vf;
  int    vcdcyc;
  initial if ($value$plusargs("VCD=%s", vf)) begin
    if (!$value$plusargs("VCDCYC=%d", vcdcyc)) vcdcyc = 300;
    $dumpfile(vf); $dumpvars;
    repeat (vcdcyc) @(posedge clk);
    $dumpoff;
  end

  int seed, sz, bt, ln, off, step, nb, tot, lk, base, hi;
  initial begin
    if (!$value$plusargs("SEED=%d", seed)) seed = 1;
    void'($urandom(seed));
    #1 rst_n = 1'b0;
    repeat (3) @(posedge clk);
    rst_n <= 1'b1;
    @(posedge clk);
    for (sz = 0; sz <= LS; sz++) for (bt = 0; bt < 3; bt++) for (ln = 0; ln < LMAX; ln++) begin
      nb = 1 << sz; tot = nb * (ln + 1); step = (sz > LM) ? (1 << LM) : nb;
      if (bt == FIXED && ln > 15) continue;
      if (bt == WRAP && !(ln == 1 || ln == 3 || ln == 7 || ln == 15)) continue;
      if (tot > 4096) continue;
      hi = (bt == WRAP) ? tot : nb;                      // WRAP starts at every beat of its container
      for (off = 0; off < hi; off += (bt == WRAP) ? nb : step) for (lk = 0; lk < LOCK_W + 1; lk++) begin
        // an exclusive access has an address aligned to all its bytes (IHI0022 A7.2.4); 2 is the AXI3 locked access
        if (lk == 1 && (off != 0 && bt != WRAP || bt == INCR && (tot & (tot - 1)) != 0)) continue;
        base = (($urandom & 1) != 0) ? 4096 - tot : 0;   // ends at the 4KB boundary, or starts the page
        send({20'($urandom), 12'(base + off + ((bt == WRAP || lk != 0) ? 0 : $urandom_range(0, step - 1)))}, ln, sz, bt, lk);
      end
    end
    req_valid <= 0;
    repeat (5000) if (sb.size() > 0) @(posedge clk);
    repeat (20) @(posedge clk);
    chk(9, got == want && sb.size() == 0, $sformatf("bursts got %0d want %0d", got, want));
    for (bt = 0; bt < 3; bt++) for (sz = 0; sz <= LS; sz++)
      if (cov[bt][sz] == 0) begin fails++; $display("CHECK FAIL @%0t TEST-020 no request of burst %0d size %0d", $time, bt, sz); end
    for (int i = 1; i <= 10; i++)
      if (cnt[i] == 0) begin fails++; $display("CHECK FAIL @%0t TEST-020 S%02d never active", $time, i); end
    $display("TEST-020 %s S=%0d M=%0d longest burst=%0d: %0d requests, %0d bursts, %0d failures, stall checks %0d",
             (fails == 0) ? "PASS" : "FAIL", S_W, M_W, LMAX, sent, got, fails, cnt[7]);
    if (fails == 0) $display("PASS tb_dns_split"); else $display("FAIL tb_dns_split");
    $finish;
  end

  initial begin
    #200ms;
    $display("CHECK FAIL @%0t TEST-020 time limit", $time);
    $fatal(1);
  end
endmodule
