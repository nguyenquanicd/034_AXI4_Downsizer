// Cycle-exact replay of the cycle model on the RTL (verification code, not part of the design file set).
//
// Purpose : the waveforms WF-001 to WF-018 of specification section 10.3 come from verification/models. This testbench
//           drives the inputs of one vector file of gen_replay.py and compares every output in every clock cycle.
// Vector  : one line for each cycle, see gen_replay.py. Line n is the cycle between clock edge n and edge n + 1.
// Checks  : P01 to P05 S-side ready, B and R; P06 to P12 M-side requests, W and ready. Payload only while valid is 1.
// Plusargs: +VEC=file, +VCD=file, +NAME=text
`timescale 1ns/1ps
module tb_dns_replay;
  parameter int PROFILE  = 4;
  parameter int S_W      = 128;
  parameter int M_W      = 32;
  parameter int ADDR_W   = 32;
  parameter int ID_W     = 4;
  parameter int WR_DEPTH = 4;
  parameter int RD_DEPTH = 4;
  parameter int BD       = 8;
  parameter int IL_DEPTH = 2;
  parameter int AW_EN = 1, W_EN = 1, B_EN = 1, AR_EN = 1, R_EN = 1;
  localparam int SB = S_W / 8;
  localparam int MB = M_W / 8;
  localparam bit AXI3 = (PROFILE == 3);

  logic clk = 1'b0;
  logic rst_n = 1'b1;
  logic [ID_W-1:0]   s_awid, s_arid, s_wid, s_bid, s_rid, m_awid, m_arid, m_wid, m_bid, m_rid;
  logic [ADDR_W-1:0] s_awaddr, s_araddr, m_awaddr, m_araddr;
  logic [7:0]        s_awlen, s_arlen, m_awlen, m_arlen;
  logic [2:0]        s_awsize, s_arsize, m_awsize, m_arsize, m_awprot, m_arprot;
  logic [1:0]        s_awburst, s_arburst, m_awburst, m_arburst, s_awlock, s_arlock, m_awlock, m_arlock;
  logic [1:0]        s_bresp, s_rresp, m_bresp, m_rresp;
  logic [3:0]        s_awcache = 4'h3, s_awqos = 4'h5, s_awregion = 4'h2, s_arcache = 4'hb, s_arqos = 4'h1, s_arregion = 4'h9;
  logic [2:0]        s_awprot = 3'h2, s_arprot = 3'h1;
  logic [3:0]        m_awcache, m_awqos, m_awregion, m_arcache, m_arqos, m_arregion;
  logic [S_W-1:0]    s_wdata, s_rdata;
  logic [SB-1:0]     s_wstrb;
  logic [M_W-1:0]    m_wdata, m_rdata;
  logic [MB-1:0]     m_wstrb;
  logic s_awvalid, s_awready, s_arvalid, s_arready, s_wvalid, s_wready, s_wlast, s_bvalid, s_bready, s_rvalid, s_rready, s_rlast;
  logic m_awvalid, m_awready, m_arvalid, m_arready, m_wvalid, m_wready, m_wlast, m_bvalid, m_bready, m_rvalid, m_rready;
  logic m_rlast = 1'b0;      // not used by the IP (REQ-FUNC-017)

  generate
    if (PROFILE == 4) begin : g_dut
      m_vlsit_axi4_downsizer #(
        .PARA_AXI_S_DATA_W (S_W), .PARA_AXI_M_DATA_W (M_W), .PARA_AXI_ADDR_W (ADDR_W), .PARA_AXI_ID_W (ID_W),
        .PARA_AXI_WR_OUTSTANDING_DEPTH (WR_DEPTH), .PARA_AXI_RD_OUTSTANDING_DEPTH (RD_DEPTH), .PARA_AXI_WR_BURST_DEPTH (BD),
        .PARA_AXI_AW_SLICE_EN (AW_EN), .PARA_AXI_W_SLICE_EN (W_EN), .PARA_AXI_B_SLICE_EN (B_EN),
        .PARA_AXI_AR_SLICE_EN (AR_EN), .PARA_AXI_R_SLICE_EN (R_EN)
      ) u_dut (
        .i_clk_axi (clk), .i_rst_n_axi (rst_n),
        .i_axi_awid (s_awid), .i_axi_awaddr (s_awaddr), .i_axi_awlen (s_awlen), .i_axi_awsize (s_awsize),
        .i_axi_awburst (s_awburst), .i_axi_awlock (s_awlock[0]), .i_axi_awcache (s_awcache),
        .i_axi_awprot (s_awprot), .i_axi_awqos (s_awqos), .i_axi_awregion (s_awregion),
        .i_axi_awvalid (s_awvalid), .o_axi_awready (s_awready), .i_axi_arid (s_arid), .i_axi_araddr (s_araddr),
        .i_axi_arlen (s_arlen), .i_axi_arsize (s_arsize), .i_axi_arburst (s_arburst),
        .i_axi_arlock (s_arlock[0]), .i_axi_arcache (s_arcache), .i_axi_arprot (s_arprot),
        .i_axi_arqos (s_arqos), .i_axi_arregion (s_arregion), .i_axi_arvalid (s_arvalid),
        .o_axi_arready (s_arready), .i_axi_wdata (s_wdata), .i_axi_wstrb (s_wstrb), .i_axi_wlast (s_wlast),
        .i_axi_wvalid (s_wvalid), .o_axi_wready (s_wready), .o_axi_bid (s_bid), .o_axi_bresp (s_bresp),
        .o_axi_bvalid (s_bvalid), .i_axi_bready (s_bready), .o_axi_rid (s_rid), .o_axi_rdata (s_rdata),
        .o_axi_rresp (s_rresp), .o_axi_rlast (s_rlast), .o_axi_rvalid (s_rvalid), .i_axi_rready (s_rready),
        .o_axi_awid (m_awid), .o_axi_awaddr (m_awaddr), .o_axi_awlen (m_awlen), .o_axi_awsize (m_awsize),
        .o_axi_awburst (m_awburst), .o_axi_awlock (m_awlock[0]), .o_axi_awcache (m_awcache), .o_axi_awprot (m_awprot),
        .o_axi_awqos (m_awqos), .o_axi_awregion (m_awregion), .o_axi_awvalid (m_awvalid),
        .i_axi_awready (m_awready), .o_axi_arid (m_arid), .o_axi_araddr (m_araddr), .o_axi_arlen (m_arlen),
        .o_axi_arsize (m_arsize), .o_axi_arburst (m_arburst), .o_axi_arlock (m_arlock[0]), .o_axi_arcache (m_arcache),
        .o_axi_arprot (m_arprot), .o_axi_arqos (m_arqos), .o_axi_arregion (m_arregion), .o_axi_arvalid (m_arvalid),
        .i_axi_arready (m_arready), .o_axi_wdata (m_wdata), .o_axi_wstrb (m_wstrb), .o_axi_wlast (m_wlast),
        .o_axi_wvalid (m_wvalid), .i_axi_wready (m_wready), .i_axi_bid (m_bid), .i_axi_bresp (m_bresp),
        .i_axi_bvalid (m_bvalid), .o_axi_bready (m_bready), .i_axi_rid (m_rid), .i_axi_rdata (m_rdata),
        .i_axi_rresp (m_rresp), .i_axi_rlast (m_rlast), .i_axi_rvalid (m_rvalid), .o_axi_rready (m_rready)
      );
      assign m_awlock[1] = 1'b0;
      assign m_arlock[1] = 1'b0;
      assign m_wid = '0;
    end else begin : g_dut
      m_vlsit_axi3_downsizer #(
        .PARA_AXI_S_DATA_W (S_W), .PARA_AXI_M_DATA_W (M_W), .PARA_AXI_ADDR_W (ADDR_W), .PARA_AXI_ID_W (ID_W),
        .PARA_AXI_WR_OUTSTANDING_DEPTH (WR_DEPTH), .PARA_AXI_RD_OUTSTANDING_DEPTH (RD_DEPTH), .PARA_AXI_WR_BURST_DEPTH (BD),
        .PARA_AXI_AW_SLICE_EN (AW_EN), .PARA_AXI_W_SLICE_EN (W_EN), .PARA_AXI_B_SLICE_EN (B_EN),
        .PARA_AXI_AR_SLICE_EN (AR_EN), .PARA_AXI_R_SLICE_EN (R_EN),
        .PARA_AXI_WR_INTERLEAVE_DEPTH (IL_DEPTH)
      ) u_dut (
        .i_clk_axi (clk), .i_rst_n_axi (rst_n),
        .i_axi_awid (s_awid), .i_axi_awaddr (s_awaddr), .i_axi_awlen (s_awlen[3:0]), .i_axi_awsize (s_awsize),
        .i_axi_awburst (s_awburst), .i_axi_awlock (s_awlock), .i_axi_awcache (s_awcache),
        .i_axi_awprot (s_awprot), .i_axi_awvalid (s_awvalid), .o_axi_awready (s_awready), .i_axi_arid (s_arid),
        .i_axi_araddr (s_araddr), .i_axi_arlen (s_arlen[3:0]), .i_axi_arsize (s_arsize),
        .i_axi_arburst (s_arburst), .i_axi_arlock (s_arlock), .i_axi_arcache (s_arcache),
        .i_axi_arprot (s_arprot), .i_axi_arvalid (s_arvalid), .o_axi_arready (s_arready), .i_axi_wid (s_wid),
        .i_axi_wdata (s_wdata), .i_axi_wstrb (s_wstrb), .i_axi_wlast (s_wlast), .i_axi_wvalid (s_wvalid),
        .o_axi_wready (s_wready), .o_axi_bid (s_bid), .o_axi_bresp (s_bresp), .o_axi_bvalid (s_bvalid),
        .i_axi_bready (s_bready), .o_axi_rid (s_rid), .o_axi_rdata (s_rdata), .o_axi_rresp (s_rresp),
        .o_axi_rlast (s_rlast), .o_axi_rvalid (s_rvalid), .i_axi_rready (s_rready), .o_axi_awid (m_awid),
        .o_axi_awaddr (m_awaddr), .o_axi_awlen (m_awlen[3:0]), .o_axi_awsize (m_awsize), .o_axi_awburst (m_awburst),
        .o_axi_awlock (m_awlock), .o_axi_awcache (m_awcache), .o_axi_awprot (m_awprot), .o_axi_awvalid (m_awvalid),
        .i_axi_awready (m_awready), .o_axi_arid (m_arid), .o_axi_araddr (m_araddr), .o_axi_arlen (m_arlen[3:0]),
        .o_axi_arsize (m_arsize), .o_axi_arburst (m_arburst), .o_axi_arlock (m_arlock), .o_axi_arcache (m_arcache),
        .o_axi_arprot (m_arprot), .o_axi_arvalid (m_arvalid), .i_axi_arready (m_arready), .o_axi_wid (m_wid),
        .o_axi_wdata (m_wdata), .o_axi_wstrb (m_wstrb), .o_axi_wlast (m_wlast), .o_axi_wvalid (m_wvalid),
        .i_axi_wready (m_wready), .i_axi_bid (m_bid), .i_axi_bresp (m_bresp), .i_axi_bvalid (m_bvalid),
        .o_axi_bready (m_bready), .i_axi_rid (m_rid), .i_axi_rdata (m_rdata), .i_axi_rresp (m_rresp),
        .i_axi_rlast (m_rlast), .i_axi_rvalid (m_rvalid), .o_axi_rready (m_rready)
      );
      assign m_awlen[7:4] = 4'b0;
      assign m_arlen[7:4] = 4'b0;
      assign m_awqos = 4'b0;
      assign m_awregion = 4'b0;
      assign m_arqos = 4'b0;
      assign m_arregion = 4'b0;
    end
  endgenerate

  always #5 clk = ~clk;

  // one request: valid, id, addr, len, size, burst, lock
  typedef struct packed { bit v; bit [3:0] id; bit [31:0] addr; bit [7:0] len; bit [2:0] size; bit [1:0] burst; bit [1:0] lock; } req_t;
  // one line of the vector file
  typedef struct packed {
    bit rst;
    req_t aw, ar;
    bit wv; bit [3:0] wid; bit [127:0] wd; bit [15:0] ws; bit wl;
    bit bv; bit [3:0] bid; bit [1:0] br;
    bit rv; bit [3:0] rid; bit [31:0] rd; bit [1:0] rr;
    bit ma_rdy, mw_rdy, sb_rdy, mr_rdy, sr_rdy;
    bit e_awr, e_arr, e_wr, e_br, e_rr;
    req_t maw, mar;
    bit mwv; bit [3:0] mwid; bit [31:0] mwd; bit [3:0] mws; bit mwl;
    bit sbv; bit [3:0] sbid; bit [1:0] sbr;
    bit srv; bit [3:0] srid; bit [127:0] srd; bit [1:0] srr; bit srl;
  } vec_t;

  localparam int NV = 1 << 17;
  logic [$bits(vec_t)-1:0] mem [NV];
  vec_t  v;
  int    n = 0, fails = 0, cnt [1:12];
  string vf, cf, nm;

  function automatic void chk(input int id, input bit ok, input string s);
    cnt[id]++;
    if (!ok) begin
      fails++;
      if (fails < 12) $display("CHECK FAIL @%0t %s P%02d cycle %0d %s", $time, nm, id, n, s);
    end
  endfunction

  function automatic bit same(input req_t e, input bit [3:0] id, input bit [31:0] a, input bit [7:0] l, input bit [2:0] z,
                              input bit [1:0] b, input bit [1:0] k);
    return {e.id, e.addr, e.len, e.size, e.burst, e.lock} == {id, a, l, z, b, k};
  endfunction

  initial begin
    if (!$value$plusargs("NAME=%s", nm)) nm = "replay";
    if (!$value$plusargs("VEC=%s", vf)) $fatal(1, "no +VEC");
    if ($value$plusargs("VCD=%s", cf)) begin $dumpfile(cf); $dumpvars; end
    foreach (mem[i]) mem[i] = '0;
    $readmemh(vf, mem);
    n = int'(mem[0][31:0]);                    // line 0: number of cycles
    #1;
    for (int i = 1, last = n; i <= last; i++) begin
      n = i - 1;
      v = vec_t'(mem[i]);
      rst_n = !v.rst;
      s_awvalid = v.aw.v; s_awid = v.aw.id; s_awaddr = v.aw.addr; s_awlen = v.aw.len; s_awsize = v.aw.size;
      s_awburst = v.aw.burst; s_awlock = v.aw.lock;
      s_arvalid = v.ar.v; s_arid = v.ar.id; s_araddr = v.ar.addr; s_arlen = v.ar.len; s_arsize = v.ar.size;
      s_arburst = v.ar.burst; s_arlock = v.ar.lock;
      s_wvalid = v.wv; s_wid = v.wid; s_wdata = v.wd; s_wstrb = v.ws; s_wlast = v.wl;
      m_bvalid = v.bv; m_bid = v.bid; m_bresp = v.br;
      m_rvalid = v.rv; m_rid = v.rid; m_rdata = v.rd; m_rresp = v.rr;
      m_awready = v.ma_rdy; m_wready = v.mw_rdy; s_bready = v.sb_rdy; m_arready = v.mr_rdy; s_rready = v.sr_rdy;
      @(negedge clk);
      chk(1, s_awready == v.e_awr, "S AWREADY");
      chk(2, s_arready == v.e_arr, "S ARREADY");
      chk(3, s_wready == v.e_wr, "S WREADY");
      chk(4, s_bvalid == v.sbv && (!v.sbv || {s_bid, s_bresp} == {v.sbid, v.sbr}), "S B");
      chk(5, s_rvalid == v.srv && (!v.srv || {s_rid, s_rdata, s_rresp, s_rlast} == {v.srid, v.srd, v.srr, v.srl}), "S R");
      chk(6, m_awvalid == v.maw.v && (!v.maw.v || same(v.maw, m_awid, m_awaddr, m_awlen, m_awsize, m_awburst, m_awlock)), "M AW");
      chk(7, m_arvalid == v.mar.v && (!v.mar.v || same(v.mar, m_arid, m_araddr, m_arlen, m_arsize, m_arburst, m_arlock)), "M AR");
      chk(8, m_wvalid == v.mwv && (!v.mwv || {m_wdata, m_wstrb, m_wlast} == {v.mwd, v.mws, v.mwl}), "M W");
      chk(9, m_bready == v.e_br, "M BREADY");
      chk(10, m_rready == v.e_rr, "M RREADY");
      if (AXI3) chk(11, !v.mwv || m_wid == v.mwid, "M WID");
      if (v.maw.v) chk(12, {m_awcache, m_awprot, m_awqos, m_awregion} == (AXI3 ? 15'({4'h3, 3'h2, 8'h0}) : 15'({4'h3, 3'h2, 4'h5, 4'h2})), "M AW attributes");
      @(posedge clk);
      #1;
    end
    $display("REPLAY %s %s cycles %0d, failures %0d", nm, (fails == 0) ? "PASS" : "FAIL", n + 1, fails);
    if (fails == 0) $display("PASS tb_dns_replay");
    $finish;
  end
endmodule
