// Self-checking testbench of the AXI4 / AXI3 downsizer (verification code, not part of the design file set).
//
// Derived from the specification VLSIT_AXI4_DOWNSIZER_HDS (requirements of section 3, latencies of section 10.3, test
// plan of section 15.2) and from IHI 0022H.c. The RTL is read only for the port names, widths and parameters.
//
//   S side : AXI manager model (random gaps, W before AW, AXI3 write interleaving), golden byte memory
//   M side : AXI subordinate model with a byte memory (random stalls, responses, B reordering between IDs)
//   Checks : table C01..C26 below, AXI rules in dns_axi_chk on both sides, internal checks in dns_bind_chk
//   A test passes when no check fails, at least five different checks were active, and nothing is left at its end.
//
// Plusargs: +SEED=<n> +TEST=<number, 0 = all> +VCD=<file> +VCDCYC=<cycles> +NTX=<transactions of a random batch>
`timescale 1ns/1ps

module tb_dns import dns_ref_pkg::*; #(
  parameter int PROFILE  = 4,     // 4 = AXI4 top, 3 = AXI3 top
  parameter int S_W      = 128,
  parameter int M_W      = 32,
  parameter int ADDR_W   = 32,
  parameter int ID_W     = 4,
  parameter int WR_DEPTH = 4,
  parameter int RD_DEPTH = 4,
  parameter int BD       = 8,
  parameter int IL_DEPTH = 2,
  parameter int AW_EN    = 1,
  parameter int W_EN     = 1,
  parameter int B_EN     = 1,
  parameter int AR_EN    = 1,
  parameter int R_EN     = 1,
  parameter int NTX      = 150
) ();

  localparam int SB    = S_W / 8;
  localparam int MB    = M_W / 8;
  localparam int LS    = $clog2(SB);
  localparam int LM    = $clog2(MB);
  localparam int RATIO = S_W / M_W;
  localparam bit AXI3  = (PROFILE == 3);
  localparam int LMAX  = AXI3 ? 16 : 256;
  localparam int NID   = (ID_W >= 2) ? 4 : 2;      // IDs that the stimulus uses
  localparam int NK    = AXI3 ? NID : 1;           // W streams: one for each ID in AXI3, one in AXI4
  localparam int NT    = 4096;                     // transactions of one batch
  localparam int NC    = 27;
  logic glitch = 1'b0;
  logic [ID_W-1:0] s_awid;
  logic [ADDR_W-1:0] s_awaddr;
  logic [7:0] s_awlen;
  logic [2:0] s_awsize;
  logic [1:0] s_awburst;
  logic [1:0] s_awlock;
  logic [3:0] s_awcache;
  logic [2:0] s_awprot;
  logic [3:0] s_awqos;
  logic [3:0] s_awregion;
  logic s_awvalid;
  wire  s_awready;
  logic [ID_W-1:0] s_wid;
  logic [S_W-1:0] s_wdata;
  logic [SB-1:0] s_wstrb;
  logic s_wlast;
  logic s_wvalid;
  wire  s_wready;
  wire  [ID_W-1:0] s_bid;
  wire  [1:0] s_bresp;
  wire  s_bvalid;
  logic s_bready;
  logic [ID_W-1:0] s_arid;
  logic [ADDR_W-1:0] s_araddr;
  logic [7:0] s_arlen;
  logic [2:0] s_arsize;
  logic [1:0] s_arburst;
  logic [1:0] s_arlock;
  logic [3:0] s_arcache;
  logic [2:0] s_arprot;
  logic [3:0] s_arqos;
  logic [3:0] s_arregion;
  logic s_arvalid;
  wire  s_arready;
  wire  [ID_W-1:0] s_rid;
  wire  [S_W-1:0] s_rdata;
  wire  [1:0] s_rresp;
  wire  s_rlast;
  wire  s_rvalid;
  logic s_rready;
  wire  [ID_W-1:0] m_awid;
  wire  [ADDR_W-1:0] m_awaddr;
  wire  [7:0] m_awlen;
  wire  [2:0] m_awsize;
  wire  [1:0] m_awburst;
  wire  [1:0] m_awlock;
  wire  [3:0] m_awcache;
  wire  [2:0] m_awprot;
  wire  [3:0] m_awqos;
  wire  [3:0] m_awregion;
  wire  m_awvalid;
  logic m_awready;
  wire  [ID_W-1:0] m_wid;
  wire  [M_W-1:0] m_wdata;
  wire  [MB-1:0] m_wstrb;
  wire  m_wlast;
  wire  m_wvalid;
  logic m_wready;
  logic [ID_W-1:0] m_bid;
  logic [1:0] m_bresp;
  logic m_bvalid;
  wire  m_bready;
  wire  [ID_W-1:0] m_arid;
  wire  [ADDR_W-1:0] m_araddr;
  wire  [7:0] m_arlen;
  wire  [2:0] m_arsize;
  wire  [1:0] m_arburst;
  wire  [1:0] m_arlock;
  wire  [3:0] m_arcache;
  wire  [2:0] m_arprot;
  wire  [3:0] m_arqos;
  wire  [3:0] m_arregion;
  wire  m_arvalid;
  logic m_arready;
  logic [ID_W-1:0] m_rid;
  logic [M_W-1:0] m_rdata;
  logic [1:0] m_rresp;
  logic m_rlast;
  logic m_rvalid;
  wire  m_rready;

  // inputs of the DUT: the driven value, inverted by a random mask between two clock edges in TEST-019
  wire  [ID_W-1:0] g_s_awid = s_awid ^ {$bits(s_awid){glitch}};
  wire  [ADDR_W-1:0] g_s_awaddr = s_awaddr ^ {$bits(s_awaddr){glitch}};
  wire  [7:0] g_s_awlen = s_awlen ^ {$bits(s_awlen){glitch}};
  wire  [2:0] g_s_awsize = s_awsize ^ {$bits(s_awsize){glitch}};
  wire  [1:0] g_s_awburst = s_awburst ^ {$bits(s_awburst){glitch}};
  wire  [1:0] g_s_awlock = s_awlock ^ {$bits(s_awlock){glitch}};
  wire  [3:0] g_s_awcache = s_awcache ^ {$bits(s_awcache){glitch}};
  wire  [2:0] g_s_awprot = s_awprot ^ {$bits(s_awprot){glitch}};
  wire  [3:0] g_s_awqos = s_awqos ^ {$bits(s_awqos){glitch}};
  wire  [3:0] g_s_awregion = s_awregion ^ {$bits(s_awregion){glitch}};
  wire  g_s_awvalid = s_awvalid ^ {$bits(s_awvalid){glitch}};
  wire  [ID_W-1:0] g_s_wid = s_wid ^ {$bits(s_wid){glitch}};
  wire  [S_W-1:0] g_s_wdata = s_wdata ^ {$bits(s_wdata){glitch}};
  wire  [SB-1:0] g_s_wstrb = s_wstrb ^ {$bits(s_wstrb){glitch}};
  wire  g_s_wlast = s_wlast ^ {$bits(s_wlast){glitch}};
  wire  g_s_wvalid = s_wvalid ^ {$bits(s_wvalid){glitch}};
  wire  g_s_bready = s_bready ^ {$bits(s_bready){glitch}};
  wire  [ID_W-1:0] g_s_arid = s_arid ^ {$bits(s_arid){glitch}};
  wire  [ADDR_W-1:0] g_s_araddr = s_araddr ^ {$bits(s_araddr){glitch}};
  wire  [7:0] g_s_arlen = s_arlen ^ {$bits(s_arlen){glitch}};
  wire  [2:0] g_s_arsize = s_arsize ^ {$bits(s_arsize){glitch}};
  wire  [1:0] g_s_arburst = s_arburst ^ {$bits(s_arburst){glitch}};
  wire  [1:0] g_s_arlock = s_arlock ^ {$bits(s_arlock){glitch}};
  wire  [3:0] g_s_arcache = s_arcache ^ {$bits(s_arcache){glitch}};
  wire  [2:0] g_s_arprot = s_arprot ^ {$bits(s_arprot){glitch}};
  wire  [3:0] g_s_arqos = s_arqos ^ {$bits(s_arqos){glitch}};
  wire  [3:0] g_s_arregion = s_arregion ^ {$bits(s_arregion){glitch}};
  wire  g_s_arvalid = s_arvalid ^ {$bits(s_arvalid){glitch}};
  wire  g_s_rready = s_rready ^ {$bits(s_rready){glitch}};
  wire  g_m_awready = m_awready ^ {$bits(m_awready){glitch}};
  wire  g_m_wready = m_wready ^ {$bits(m_wready){glitch}};
  wire  [ID_W-1:0] g_m_bid = m_bid ^ {$bits(m_bid){glitch}};
  wire  [1:0] g_m_bresp = m_bresp ^ {$bits(m_bresp){glitch}};
  wire  g_m_bvalid = m_bvalid ^ {$bits(m_bvalid){glitch}};
  wire  g_m_arready = m_arready ^ {$bits(m_arready){glitch}};
  wire  [ID_W-1:0] g_m_rid = m_rid ^ {$bits(m_rid){glitch}};
  wire  [M_W-1:0] g_m_rdata = m_rdata ^ {$bits(m_rdata){glitch}};
  wire  [1:0] g_m_rresp = m_rresp ^ {$bits(m_rresp){glitch}};
  wire  g_m_rlast = m_rlast ^ {$bits(m_rlast){glitch}};
  wire  g_m_rvalid = m_rvalid ^ {$bits(m_rvalid){glitch}};

  // ---------------------------------------------------------------------------------------------------------
  // clock, reset, random numbers
  // ---------------------------------------------------------------------------------------------------------
  logic clk    = 1'b0;
  logic rst_n  = 1'b1;
  logic s_wlast_true, m_rlast_true;                // correct last flags, also when a test drives a wrong one
  always #5 clk = ~clk;

  int unsigned rng;
  function automatic int unsigned rnd();
    rng = rng ^ (rng << 13);
    rng = rng ^ (rng >> 17);
    rng = rng ^ (rng << 5);
    return rng;
  endfunction
  function automatic bit pct(input int p);
    return int'(rnd() % 100) < p;
  endfunction
  function automatic int rr(input int n);          // 0 .. n-1
    return int'(rnd() % n);
  endfunction

  // ---------------------------------------------------------------------------------------------------------
  // device under test and protocol assertions
  // ---------------------------------------------------------------------------------------------------------
  generate
    if (PROFILE == 4) begin : g_dut
      m_vlsit_axi4_downsizer #(
        .PARA_AXI_S_DATA_W (S_W), .PARA_AXI_M_DATA_W (M_W), .PARA_AXI_ADDR_W (ADDR_W), .PARA_AXI_ID_W (ID_W),
        .PARA_AXI_WR_OUTSTANDING_DEPTH (WR_DEPTH), .PARA_AXI_RD_OUTSTANDING_DEPTH (RD_DEPTH), .PARA_AXI_WR_BURST_DEPTH (BD),
        .PARA_AXI_AW_SLICE_EN (AW_EN), .PARA_AXI_W_SLICE_EN (W_EN), .PARA_AXI_B_SLICE_EN (B_EN),
        .PARA_AXI_AR_SLICE_EN (AR_EN), .PARA_AXI_R_SLICE_EN (R_EN)
      ) u_dut (
        .i_clk_axi (clk), .i_rst_n_axi (rst_n),
        .i_axi_awid (g_s_awid), .i_axi_awaddr (g_s_awaddr), .i_axi_awlen (g_s_awlen), .i_axi_awsize (g_s_awsize),
        .i_axi_awburst (g_s_awburst), .i_axi_awlock (g_s_awlock[0]), .i_axi_awcache (g_s_awcache),
        .i_axi_awprot (g_s_awprot), .i_axi_awqos (g_s_awqos), .i_axi_awregion (g_s_awregion),
        .i_axi_awvalid (g_s_awvalid), .o_axi_awready (s_awready), .i_axi_arid (g_s_arid), .i_axi_araddr (g_s_araddr),
        .i_axi_arlen (g_s_arlen), .i_axi_arsize (g_s_arsize), .i_axi_arburst (g_s_arburst),
        .i_axi_arlock (g_s_arlock[0]), .i_axi_arcache (g_s_arcache), .i_axi_arprot (g_s_arprot),
        .i_axi_arqos (g_s_arqos), .i_axi_arregion (g_s_arregion), .i_axi_arvalid (g_s_arvalid),
        .o_axi_arready (s_arready), .i_axi_wdata (g_s_wdata), .i_axi_wstrb (g_s_wstrb), .i_axi_wlast (g_s_wlast),
        .i_axi_wvalid (g_s_wvalid), .o_axi_wready (s_wready), .o_axi_bid (s_bid), .o_axi_bresp (s_bresp),
        .o_axi_bvalid (s_bvalid), .i_axi_bready (g_s_bready), .o_axi_rid (s_rid), .o_axi_rdata (s_rdata),
        .o_axi_rresp (s_rresp), .o_axi_rlast (s_rlast), .o_axi_rvalid (s_rvalid), .i_axi_rready (g_s_rready),
        .o_axi_awid (m_awid), .o_axi_awaddr (m_awaddr), .o_axi_awlen (m_awlen), .o_axi_awsize (m_awsize),
        .o_axi_awburst (m_awburst), .o_axi_awlock (m_awlock[0]), .o_axi_awcache (m_awcache), .o_axi_awprot (m_awprot),
        .o_axi_awqos (m_awqos), .o_axi_awregion (m_awregion), .o_axi_awvalid (m_awvalid),
        .i_axi_awready (g_m_awready), .o_axi_arid (m_arid), .o_axi_araddr (m_araddr), .o_axi_arlen (m_arlen),
        .o_axi_arsize (m_arsize), .o_axi_arburst (m_arburst), .o_axi_arlock (m_arlock[0]), .o_axi_arcache (m_arcache),
        .o_axi_arprot (m_arprot), .o_axi_arqos (m_arqos), .o_axi_arregion (m_arregion), .o_axi_arvalid (m_arvalid),
        .i_axi_arready (g_m_arready), .o_axi_wdata (m_wdata), .o_axi_wstrb (m_wstrb), .o_axi_wlast (m_wlast),
        .o_axi_wvalid (m_wvalid), .i_axi_wready (g_m_wready), .i_axi_bid (g_m_bid), .i_axi_bresp (g_m_bresp),
        .i_axi_bvalid (g_m_bvalid), .o_axi_bready (m_bready), .i_axi_rid (g_m_rid), .i_axi_rdata (g_m_rdata),
        .i_axi_rresp (g_m_rresp), .i_axi_rlast (g_m_rlast), .i_axi_rvalid (g_m_rvalid), .o_axi_rready (m_rready)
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
        .i_axi_awid (g_s_awid), .i_axi_awaddr (g_s_awaddr), .i_axi_awlen (g_s_awlen[3:0]), .i_axi_awsize (g_s_awsize),
        .i_axi_awburst (g_s_awburst), .i_axi_awlock (g_s_awlock), .i_axi_awcache (g_s_awcache),
        .i_axi_awprot (g_s_awprot), .i_axi_awvalid (g_s_awvalid), .o_axi_awready (s_awready), .i_axi_arid (g_s_arid),
        .i_axi_araddr (g_s_araddr), .i_axi_arlen (g_s_arlen[3:0]), .i_axi_arsize (g_s_arsize),
        .i_axi_arburst (g_s_arburst), .i_axi_arlock (g_s_arlock), .i_axi_arcache (g_s_arcache),
        .i_axi_arprot (g_s_arprot), .i_axi_arvalid (g_s_arvalid), .o_axi_arready (s_arready), .i_axi_wid (g_s_wid),
        .i_axi_wdata (g_s_wdata), .i_axi_wstrb (g_s_wstrb), .i_axi_wlast (g_s_wlast), .i_axi_wvalid (g_s_wvalid),
        .o_axi_wready (s_wready), .o_axi_bid (s_bid), .o_axi_bresp (s_bresp), .o_axi_bvalid (s_bvalid),
        .i_axi_bready (g_s_bready), .o_axi_rid (s_rid), .o_axi_rdata (s_rdata), .o_axi_rresp (s_rresp),
        .o_axi_rlast (s_rlast), .o_axi_rvalid (s_rvalid), .i_axi_rready (g_s_rready), .o_axi_awid (m_awid),
        .o_axi_awaddr (m_awaddr), .o_axi_awlen (m_awlen[3:0]), .o_axi_awsize (m_awsize), .o_axi_awburst (m_awburst),
        .o_axi_awlock (m_awlock), .o_axi_awcache (m_awcache), .o_axi_awprot (m_awprot), .o_axi_awvalid (m_awvalid),
        .i_axi_awready (g_m_awready), .o_axi_arid (m_arid), .o_axi_araddr (m_araddr), .o_axi_arlen (m_arlen[3:0]),
        .o_axi_arsize (m_arsize), .o_axi_arburst (m_arburst), .o_axi_arlock (m_arlock), .o_axi_arcache (m_arcache),
        .o_axi_arprot (m_arprot), .o_axi_arvalid (m_arvalid), .i_axi_arready (g_m_arready), .o_axi_wid (m_wid),
        .o_axi_wdata (m_wdata), .o_axi_wstrb (m_wstrb), .o_axi_wlast (m_wlast), .o_axi_wvalid (m_wvalid),
        .i_axi_wready (g_m_wready), .i_axi_bid (g_m_bid), .i_axi_bresp (g_m_bresp), .i_axi_bvalid (g_m_bvalid),
        .o_axi_bready (m_bready), .i_axi_rid (g_m_rid), .i_axi_rdata (g_m_rdata), .i_axi_rresp (g_m_rresp),
        .i_axi_rlast (g_m_rlast), .i_axi_rvalid (g_m_rvalid), .o_axi_rready (m_rready)
      );
      assign m_awlen[7:4] = 4'b0;
      assign m_arlen[7:4] = 4'b0;
      assign m_awqos = 4'b0;
      assign m_awregion = 4'b0;
      assign m_arqos = 4'b0;
      assign m_arregion = 4'b0;
    end
  endgenerate

  localparam int OUT_W = 10 + 5*ID_W + 2*(ADDR_W + 28) + 2*2 + S_W + M_W + MB + 2;
    wire [OUT_W-1:0] all_out = {s_awready, s_wready, s_arready, s_bid, s_bresp, s_bvalid, s_rid, s_rdata, s_rresp,
      s_rlast, s_rvalid, m_awid, m_awaddr, m_awlen, m_awsize, m_awburst, m_awlock, m_awcache, m_awprot, m_awqos,
      m_awregion, m_awvalid, m_arid, m_araddr, m_arlen, m_arsize, m_arburst, m_arlock, m_arcache, m_arprot, m_arqos,
      m_arregion, m_arvalid, m_wid, m_wdata, m_wstrb, m_wlast, m_wvalid, m_bready, m_rready};

  dns_axi_chk #(.DW (S_W), .IDW (ID_W), .AXI3 (AXI3), .NAME (0)) u_chk_s (
    .clk (clk), .rst_n (rst_n),
    .awvalid (s_awvalid), .awready (s_awready), .awid (s_awid), .awlen (s_awlen), .awsize (s_awsize), .awburst
    (s_awburst), .awlock (s_awlock), .awcache (s_awcache), .awprot (s_awprot), .arvalid (s_arvalid), .arready
    (s_arready), .arid (s_arid), .arlen (s_arlen), .arsize (s_arsize), .arburst (s_arburst), .arlock (s_arlock),
    .arcache (s_arcache), .arprot (s_arprot), .awaddr (64'(s_awaddr)), .awqr ({s_awqos, s_awregion}), .araddr
    (64'(s_araddr)), .arqr ({s_arqos, s_arregion}), .wvalid (s_wvalid), .wready (s_wready), .wstrb (s_wstrb),
    .wdata (s_wdata), .wid (AXI3 ? s_wid : '0), .wlast (s_wlast_true), .bvalid (s_bvalid), .bready (s_bready),
    .bid (s_bid), .bresp (s_bresp), .rvalid (s_rvalid), .rready (s_rready), .rid (s_rid), .rresp (s_rresp),
    .rdata (s_rdata), .rlast (s_rlast)
  );

  dns_axi_chk #(.DW (M_W), .IDW (ID_W), .AXI3 (AXI3), .NAME (1)) u_chk_m (
    .clk (clk), .rst_n (rst_n),
    .awvalid (m_awvalid), .awready (m_awready), .awid (m_awid), .awlen (m_awlen), .awsize (m_awsize), .awburst
    (m_awburst), .awlock (m_awlock), .awcache (m_awcache), .awprot (m_awprot), .arvalid (m_arvalid), .arready
    (m_arready), .arid (m_arid), .arlen (m_arlen), .arsize (m_arsize), .arburst (m_arburst), .arlock (m_arlock),
    .arcache (m_arcache), .arprot (m_arprot), .awaddr (64'(m_awaddr)), .awqr ({m_awqos, m_awregion}), .araddr
    (64'(m_araddr)), .arqr ({m_arqos, m_arregion}), .wvalid (m_wvalid), .wready (m_wready), .wstrb (m_wstrb),
    .wdata (m_wdata), .wid (AXI3 ? m_wid : '0), .wlast (m_wlast), .bvalid (m_bvalid), .bready (m_bready), .bid
    (m_bid), .bresp (m_bresp), .rvalid (m_rvalid), .rready (m_rready), .rid (m_rid), .rresp (m_rresp), .rdata
    (m_rdata), .rlast (m_rlast_true)
  );

  // ---------------------------------------------------------------------------------------------------------
  // checks
  // ---------------------------------------------------------------------------------------------------------
  string cn [NC];
  int    ch [NC], cf [NC], ch0 [NC];
  int    cyc, cur_test, test_fails;
  initial begin
    cn[0]  = "C00 not used";
    cn[1]  = "C01 M-side AW: address, length, size, type, lock, ID, CACHE, PROT, QOS, REGION (REQ-FUNC-002..011)";
    cn[2]  = "C02 M-side AR: same fields, in the order of acceptance (REQ-FUNC-002..011, 019)";
    cn[3]  = "C03 M-side W: data, strobes and WID of every slot (REQ-FUNC-012, 013, 022)";
    cn[4]  = "C04 M-side WLAST only on the last beat of a burst (REQ-FUNC-013, 017)";
    cn[5]  = "C05 WVALID not before the AWVALID of its burst (REQ-FUNC-015, SVA-005)";
    cn[6]  = "C06 AXI3: first data beats follow the order of the addresses (REQ-FUNC-022, SVA-009)";
    cn[7]  = "C07 S-side RDATA bytes of the transfer (REQ-FUNC-001, 016)";
    cn[8]  = "C08 S-side RDATA is 0 in the other slots (REQ-FUNC-016)";
    cn[9]  = "C09 S-side RRESP is the merged response (REQ-ERR-001, SVA-006)";
    cn[10] = "C10 S-side RLAST and RID (REQ-FUNC-016, 017, SVA-006)";
    cn[11] = "C11 S-side BRESP is the merged response, BID (REQ-FUNC-018, REQ-ERR-001, SVA-007)";
    cn[12] = "C12 S-side B only after the last M-side B of its AW (REQ-FUNC-018, SVA-007)";
    cn[13] = "C13 W beat accepted only while an accepted AW has beats to take (REQ-FUNC-014, SVA-004)";
    cn[14] = "C14 AXI4: one write ID in flight on the M side (REQ-FUNC-020, SVA-008)";
    cn[15] = "C15 writes in flight of one ID not above the depth (REQ-PARAM-003, SVA-008)";
    cn[16] = "C16 one read ID in flight on the M side (REQ-FUNC-019, SVA-008)";
    cn[17] = "C17 reads in flight not above the depth (REQ-PARAM-003, SVA-008)";
    cn[18] = "C18 memory of the subordinate equals the golden memory (REQ-FUNC-001, SVA-001)";
    cn[19] = "C19 every transaction is complete, no expected item is left (REQ-FUNC-018, REQ-ERR-002)";
    cn[20] = "C20 VALID and READY outputs 0 in reset (REQ-IF-004, REQ-RESET-001)";
    cn[21] = "C21 READY 0 until the first clock edge after the reset, then 1 (REQ-IF-004)";
    cn[22] = "C22 outputs do not follow the inputs between clock edges (REQ-IF-003)";
    cn[23] = "C23 latency of section 10.3 (REQ-PERF-003, REQ-IF-005)";
    cn[24] = "C24 throughput without backpressure (REQ-PERF-001, 002)";
    cn[25] = "C25 AXI3: write IDs in flight not above the interleave depth (REQ-FUNC-021, SVA-008)";
    cn[26] = "C26 limit reached: depth or interleave depth is really used (REQ-FUNC-019..021)";
  end

  function automatic void chk(input int id, input bit ok, input string msg);
    ch[id]++;
    if (!ok) begin
      cf[id]++; test_fails++;
      if (cf[id] <= 5) $display("CHECK FAIL @%0t TEST-%03d C%02d %s", $time, cur_test, id, msg);
    end
  endfunction

  // ---------------------------------------------------------------------------------------------------------
  // knobs
  // ---------------------------------------------------------------------------------------------------------
  int p_awv, p_wv, p_arv, p_sbr, p_srr, p_mawr, p_mwr, p_mb, p_marr, p_mr;     // percent of the cycles
  int err_pct, strb_mode;             // strobes: 0 all bytes, 1 random, 2 sparse with empty slots
  bit hold_b, hold_r, hold_aw;        // stop the B, R or AWREADY of the subordinate
  int aw_after_w;                     // AWREADY only after 1: the last W beat of the burst was taken, 2: its first WVALID
  bit w_early;                        // W may be offered before its AW was accepted
  bit wlast_bad, rlast_bad;           // wrong last flags (REQ-FUNC-017)
  bit glitch_en;
  int aw_at, w_at;                    // first cycle of AW and W
  int rs_script [$], bs_script [$];   // fixed responses of the next M-side beats and bursts

  // ---------------------------------------------------------------------------------------------------------
  // transactions and model state
  // ---------------------------------------------------------------------------------------------------------
  typedef struct { bst_t b; int txn; bit first; bit last; } exp_t;

  bst_t wq [NT];  int w_id [NT];  bit [14:0] w_side [NT];  int w_nb [NT];  bit w_acc [NT];  int w_bleft [NT];
  int   w_worst [NT];  int w_prev [NT];
  bst_t rq [NT];  int r_id [NT];  bit [14:0] r_side [NT];
  int   wgen, rgen, awk, ark, wlo, w_done, r_done;
  exp_t exp_aw [NK][$], exp_ar [$], acc_aw [NK][$], acc_ar [$];
  exp_t cur_aw, cur_ar;
  logic [M_W-1:0] ewd [NK][$];  logic [MB-1:0] ews [NK][$];  bit ewl [NK][$];
  logic [M_W-1:0] mwd [NK][$];  logic [MB-1:0] mws [NK][$];
  int   blen [NK][$], brem [NK];
  int   awp [NK], wst [NK], wdn [NK], aca [NK], mwcnt [NK];     // bursts: shown, W started, W done, AW accepted
  int   ord3 [$];
  int   inf_w [NID], inf_r, inf_rid, max_w, max_r, max_ids, wpend;
  int   sbq [NID][$];
  int   pb_txn [$], pb_lock [$], pb_t [$], mb_txn, mb_resp;
  int   mr_n, mr_txn, mr_beat, mr_left, mr_w, mr_prev;
  int   er_txn [$], er_beat [$], er_resp [$];
  bit   q_mawv, q_mawr, q_marv, q_marr;
  int   lat [13];
  int   last_wk;
  byte unsigned gmem [bit [63:0]], mmem [bit [63:0]];
  bit [63:0] page;                    // address bits above the 4KB pages of the IDs
  int unsigned rdseed;

  // coverage
  int cov_req [2][3][2][2][3];        // COV-001: write/read, burst, pass or convert, start slot 0 or other, length group
  int cov_rp [4][4], cov_bp [4][4];   // COV-003: pairs of responses in one S-side beat and in one write
  int cov_ids [9], cov_sw;            // COV-004: write IDs in flight, switch of the stream inside a burst

  function automatic logic [ID_W-1:0] idval(input int k); /* verilator no_inline_task */
    logic [63:0] v;
    v = 64'hA5C3_96F0_5A3C_69F0 | 64'(k);
    return (ID_W <= 2) ? ID_W'(k) : v[ID_W-1:0];
  endfunction
  function automatic int idx(input logic [ID_W-1:0] v); /* verilator no_inline_task */
    return int'(v) & (NID - 1);
  endfunction
  function automatic byte unsigned fpat(input bit [63:0] a);
    bit [63:0] x;
    x = (a ^ {32'd0, rdseed}) * 64'h9E37_79B9_7F4A_7C15;
    x = x ^ (x >> 29);
    return x[23:16];
  endfunction
  function automatic bit [63:0] amask(input bit [63:0] a); /* verilator no_inline_task */
    return (ADDR_W >= 64) ? a : a & ((64'd1 << ADDR_W) - 1);
  endfunction

  // new transaction. The page depends on the ID, so writes of different IDs never overlap.
  function automatic void add(input bit wr, input int id, input int off, input int len, input int size, input int burst,
                              input int lock);
    bst_t q;
    q.addr = amask(page | (64'(id) << 12) | 64'(off));
    q.len = len; q.size = size; q.burst = burst; q.lock = lock;
    if (wr) begin wq[wgen] = q; w_id[wgen] = id; wgen = wgen + 1; end
    else begin rq[rgen] = q; r_id[rgen] = id; rgen = rgen + 1; end
  endfunction

  // expected bursts of all transactions of the batch, called once when the models start
  function automatic void expand();
    bst_t q;  bst_q_t o;  exp_t e;  int t, i, lg, wr;
    for (wr = 0; wr < 2; wr++) for (t = 0; t < (wr != 0 ? wgen : rgen); t++) begin
      q = (wr != 0) ? wq[t] : rq[t];
      o = exp_bursts(q, LM, LMAX);
      lg = (q.len == 0) ? 0 : (q.len < 16) ? 1 : 2;
      cov_req[wr][q.burst][int'(q.size > LM)][int'((int'(q.addr) & (SB - 1)) >= MB)][lg]++;
      for (i = 0; i < o.size(); i++) begin
        e.b = o[i]; e.txn = t; e.first = (i == 0); e.last = (i == o.size() - 1);
        if (wr != 0) exp_aw[AXI3 ? w_id[t] : 0].push_back(e); else exp_ar.push_back(e);
      end
      if (wr != 0) begin
        w_side[t] = 15'(rnd()); w_nb[t] = 0; w_acc[t] = 0; w_bleft[t] = o.size(); w_worst[t] = 1; w_prev[t] = -1;
      end else r_side[t] = 15'(rnd());
    end
  endfunction
  function automatic void add2(input int id, input int off, input int len, input int size, input int burst, input int lock);
    add(1, id, off, len, size, burst, lock);
    add(0, id, off, len, size, burst, lock);
  endfunction

  // random legal transaction
  function automatic void add_rnd(input bit wr, input int id);
    int size, burst, nb, bl, off, lock, room;
    size  = pct(55) ? LS : rr(LS + 1);
    burst = pct(55) ? INCR : (pct(50) ? WRAP : FIXED);
    nb    = 1 << size;
    if (burst == WRAP) begin bl = 2 << rr(4); off = (rr(4096) / nb) * nb; end
    else if (burst == FIXED) begin bl = 1 + rr(16); off = rr(4096); end
    else begin
      off  = rr(4096);
      room = (4096 - (off / nb) * nb) / nb;
      bl   = 1 + rr(AXI3 || pct(80) ? 16 : 256);
      if (bl > room) bl = room;
    end
    lock = 0;
    if (pct(12)) begin
      if (AXI3 && pct(50)) lock = 2;
      else if ($onehot(bl) && bl <= 16 && nb * bl <= 128 && (burst != FIXED || bl == 1)) begin
        lock = 1; off = (off / (nb * bl)) * (nb * bl);
      end
    end
    add(wr, id, off, bl - 1, size, burst, lock);
  endfunction

  // ---------------------------------------------------------------------------------------------------------
  // monitors: one call for each clock edge, before the drivers
  // ---------------------------------------------------------------------------------------------------------
  function automatic void ev(input int k, input bit keep_last);
    if (lat[k] < 0 || keep_last) lat[k] = cyc;
  endfunction

  function automatic bit same(input exp_t e, input bit [63:0] a, input int len, input int size, input int burst, input int lock); /* verilator no_inline_task */
    return e.b.addr == a && e.b.len == len && e.b.size == size && e.b.burst == burst && e.b.lock == lock;
  endfunction

  function automatic void mon_addr();
    int k, i, n;
    bit nw;
    // S side: beats that accepted requests can take
    if (s_wvalid && s_wready) begin
      chk(13, wpend > 0, "W beat accepted without a request that can take it");
      wpend--; ev(2, 0);
    end
    if (s_awvalid && s_awready) begin wpend += wq[awk].len + 1; w_acc[awk] = 1; awk++; ev(0, 0); end
    if (s_arvalid && s_arready) begin ark++; ev(6, 0); end
    // M side: a new write burst
    nw = m_awvalid && !(q_mawv && !q_mawr);
    k  = AXI3 ? idx(m_awid) : 0;
    if (nw) begin
      ev(1, 0);
      if (exp_aw[k].size() == 0) chk(1, 0, "M-side AW that no request asks for");
      else begin
        cur_aw = exp_aw[k].pop_front();
        i = cur_aw.txn;
        chk(1, same(cur_aw, 64'(m_awaddr), int'(m_awlen), int'(m_awsize), int'(m_awburst), int'(m_awlock)) &&
               m_awid == idval(w_id[i]) && {m_awcache, m_awprot, m_awqos, m_awregion} ==
               (AXI3 ? w_side[i] & 15'h7f00 : w_side[i]),
            $sformatf("AW txn %0d got %h len %0d size %0d burst %0d lock %0d, want %h len %0d size %0d burst %0d lock %0d", i,
                      m_awaddr, m_awlen, m_awsize, m_awburst, m_awlock, cur_aw.b.addr, cur_aw.b.len, cur_aw.b.size,
                      cur_aw.b.burst, cur_aw.b.lock));
        if (cur_aw.first) begin
          inf_w[w_id[i]]++;
          n = 0;
          for (int j = 0; j < NID; j++) n += (inf_w[j] > 0);
          if (AXI3) chk(25, n <= IL_DEPTH, "more write IDs in flight than lanes");
          else chk(14, n == 1, "two write IDs in flight");
          chk(15, inf_w[w_id[i]] <= WR_DEPTH, "more writes of one ID than the depth");
          if (inf_w[w_id[i]] > max_w) max_w = inf_w[w_id[i]];
          if (n > max_ids) max_ids = n;
          cov_ids[n]++;
        end
      end
      awp[k]++;
      if (AXI3) ord3.push_back(k);
    end
    if (m_awvalid && m_awready) begin acc_aw[k].push_back(cur_aw); aca[k]++; end
    q_mawv = m_awvalid; q_mawr = m_awready;
    // M side: a new read burst
    nw = m_arvalid && !(q_marv && !q_marr);
    if (nw) begin
      ev(7, 0);
      if (exp_ar.size() == 0) chk(2, 0, "M-side AR that no request asks for");
      else begin
        cur_ar = exp_ar.pop_front();
        i = cur_ar.txn;
        chk(2, same(cur_ar, 64'(m_araddr), int'(m_arlen), int'(m_arsize), int'(m_arburst), int'(m_arlock)) &&
               m_arid == idval(r_id[i]) && {m_arcache, m_arprot, m_arqos, m_arregion} ==
               (AXI3 ? r_side[i] & 15'h7f00 : r_side[i]),
            $sformatf("AR txn %0d got %h len %0d size %0d burst %0d lock %0d, want %h len %0d size %0d burst %0d lock %0d", i,
                      m_araddr, m_arlen, m_arsize, m_arburst, m_arlock, cur_ar.b.addr, cur_ar.b.len, cur_ar.b.size,
                      cur_ar.b.burst, cur_ar.b.lock));
        if (cur_ar.first) begin
          chk(16, inf_r == 0 || inf_rid == r_id[i], "two read IDs in flight");
          inf_r++; inf_rid = r_id[i];
          chk(17, inf_r <= RD_DEPTH, "more reads in flight than the depth");
          if (inf_r > max_r) max_r = inf_r;
        end
      end
    end
    if (m_arvalid && m_arready) acc_ar.push_back(cur_ar);
    q_marv = m_arvalid; q_marr = m_arready;
  endfunction

  function automatic void mon_w();
    int k, i, n, lo;
    bit [63:0] a, e;
    exp_t x;
    logic [M_W-1:0] d;  logic [MB-1:0] st;
    k = AXI3 ? idx(m_wid) : 0;
    if (m_wvalid) begin
      ev(3, 0);
      if (mwcnt[k] == 0) chk(5, awp[k] > wst[k], "WVALID before the AWVALID of the burst");
    end
    if (m_wvalid && m_wready) begin
      ev(10, 0); ev(11, 1);
      if (mwcnt[k] == 0) begin
        wst[k]++;
        if (AXI3) begin
          chk(6, ord3.size() > 0 && ord3[0] == k, "first data beat out of the address order");
          if (ord3.size() > 0) void'(ord3.pop_front());
        end
      end
      if (AXI3 && last_wk >= 0 && last_wk != k && mwcnt[last_wk] != 0) cov_sw++;
      last_wk = k;
      if (ewd[k].size() == 0) chk(3, 0, "M-side W beat that no S-side beat asks for");
      else begin
        chk(3, m_wdata === ewd[k][0] && m_wstrb === ews[k][0] && (!AXI3 || m_wid === idval(k)),
            $sformatf("W got %h/%h want %h/%h", m_wdata, m_wstrb, ewd[k][0], ews[k][0]));
        chk(4, m_wlast === ewl[k][0], $sformatf("WLAST got %0d", m_wlast));
        mwcnt[k] = ewl[k][0] ? 0 : mwcnt[k] + 1;
        if (ewl[k][0]) wdn[k]++;
        void'(ewd[k].pop_front()); void'(ews[k].pop_front()); void'(ewl[k].pop_front());
      end
      mwd[k].push_back(m_wdata); mws[k].push_back(m_wstrb);
    end
    // subordinate memory: a burst is written when its address and all its beats are there
    for (k = 0; k < NK; k++)
      while (acc_aw[k].size() > 0 && mwd[k].size() > acc_aw[k][0].b.len) begin
        x = acc_aw[k].pop_front();
        for (n = 0; n <= x.b.len; n++) begin
          d = mwd[k].pop_front(); st = mws[k].pop_front();
          a = beat_addr(x.b, n);
          for (i = 0; i < MB; i++) if (st[i]) mmem[(a / 64'(MB)) * 64'(MB) + 64'(i)] = d[i*8 +: 8];
        end
        pb_txn.push_back(x.txn); pb_lock.push_back(x.b.lock); pb_t.push_back(cyc + 1);
      end
  endfunction

  function automatic void mon_b();
    int t, k;
    if (m_bvalid) ev(4, 1);
    if (m_bvalid && m_bready) begin
      t = mb_txn;
      if (w_prev[t] >= 0) cov_bp[w_prev[t]][mb_resp]++;
      w_prev[t] = mb_resp;
      w_worst[t] = worst(w_worst[t], mb_resp);
      w_bleft[t]--;
      if (w_bleft[t] == 0) begin inf_w[w_id[t]]--; sbq[w_id[t]].push_back(t); end
    end
    if (s_bvalid) ev(5, 0);
    if (s_bvalid && s_bready) begin
      k = idx(s_bid);
      chk(12, sbq[k].size() > 0, "S-side B before the last M-side B");
      if (sbq[k].size() > 0) begin
        t = sbq[k].pop_front();
        chk(11, int'(s_bresp) == w_worst[t] && s_bid === idval(k), $sformatf("BRESP txn %0d got %0d want %0d", t, s_bresp, w_worst[t]));
      end
      w_done++;
    end
  endfunction

  function automatic void mon_r();
    int t, n, i, lo, hi, resp;
    bit [63:0] a;
    bit ok, z;
    if (m_rvalid && m_rready) begin
      ev(12, 0); ev(8, 1);
      if (mr_left == 0) begin
        a = beat_addr(rq[mr_txn], mr_beat);
        mr_left = (int'(beat_end(a, rq[mr_txn].size)) & (SB - 1)) / MB - (int'(a) & (SB - 1)) / MB + 1;
        mr_w = 1; mr_prev = -1;
      end
      resp = int'(m_rresp);
      if (mr_prev >= 0) cov_rp[mr_prev][resp]++;
      mr_prev = resp;
      mr_w = worst(mr_w, resp);
      mr_left--;
      if (mr_left == 0) begin
        er_txn.push_back(mr_txn); er_beat.push_back(mr_beat); er_resp.push_back(mr_w);
        mr_beat++;
        if (mr_beat > rq[mr_txn].len) begin mr_beat = 0; mr_txn++; inf_r--; end
      end
    end
    if (s_rvalid) ev(9, 0);
    if (s_rvalid && s_rready) begin
      if (er_txn.size() == 0) chk(7, 0, "S-side R beat that is not complete on the M side");
      else begin
        t = er_txn.pop_front(); n = er_beat.pop_front(); resp = er_resp.pop_front();
        a  = beat_addr(rq[t], n);
        lo = int'(a) & (SB - 1);
        hi = int'(beat_end(a, rq[t].size)) & (SB - 1);
        ok = 1; z = 1;
        for (i = 0; i < SB; i++)
          if (i >= lo && i <= hi) ok &= (s_rdata[i*8 +: 8] === fpat(a - 64'(lo) + 64'(i)));
          else if (i / MB < lo / MB || i / MB > hi / MB) z &= (s_rdata[i*8 +: 8] === 8'd0);
        chk(7, ok, $sformatf("RDATA txn %0d beat %0d got %h", t, n, s_rdata));
        if (hi / MB - lo / MB + 1 < RATIO) chk(8, z, $sformatf("RDATA txn %0d beat %0d not 0 in an unused slot: %h", t, n, s_rdata));
        chk(9, int'(s_rresp) == resp, $sformatf("RRESP txn %0d beat %0d got %0d want %0d", t, n, s_rresp, resp));
        chk(10, s_rlast === (n == rq[t].len) && s_rid === idval(r_id[t]), $sformatf("RLAST or RID txn %0d beat %0d", t, n));
        if (n == rq[t].len) r_done++;
      end
    end
  endfunction

  // ---------------------------------------------------------------------------------------------------------
  // drivers
  // ---------------------------------------------------------------------------------------------------------
  function automatic int pick_w();
    int c [$];
    int i, ns, k;
    bit clash;
    if (!AXI3) return (wlo < wgen && (w_acc[wlo] || w_early)) ? wlo : -1;
    ns = 0;
    for (i = wlo; i < wgen; i++) begin
      if (w_nb[i] > wq[i].len) continue;
      if (w_nb[i] > 0) begin c.push_back(i); ns++; end
      else begin
        clash = 0;
        for (k = 0; k < c.size(); k++) clash |= (w_id[c[k]] == w_id[i]);
        if (ns < IL_DEPTH && !clash && (w_acc[i] || (w_early && i == awk))) c.push_back(i);
        break;
      end
    end
    return (c.size() == 0) ? -1 : c[rr(c.size())];
  endfunction

  // one S-side W beat: random data, strobes, expected M-side beats and golden memory
  function automatic void make_w(input int t, output logic [S_W-1:0] d, output logic [SB-1:0] st);
    int n, lo, hi, i, k, s;
    bit [63:0] a;
    bst_q_t o;
    k = AXI3 ? w_id[t] : 0;
    n = w_nb[t];
    if (n == 0) begin
      o = exp_bursts(wq[t], LM, LMAX);
      for (i = 0; i < o.size(); i++) blen[k].push_back(o[i].len);
    end
    a  = beat_addr(wq[t], n);
    lo = int'(a) & (SB - 1);
    hi = int'(beat_end(a, wq[t].size)) & (SB - 1);
    for (i = 0; i < SB; i++) begin
      d[i*8 +: 8] = 8'(rnd());
      st[i] = (i >= lo && i <= hi) && ((strb_mode == 0) || (strb_mode == 1 && pct(80)) || (strb_mode == 2 && ((i / MB) + n) % 2 == 0));
      if (st[i]) gmem[a - 64'(lo) + 64'(i)] = d[i*8 +: 8];
    end
    for (s = lo / MB; s <= hi / MB; s++) begin
      if (brem[k] == 0) brem[k] = blen[k].pop_front() + 1;
      brem[k]--;
      ewd[k].push_back(d[s*M_W +: M_W]); ews[k].push_back(st[s*MB +: MB]); ewl[k].push_back(brem[k] == 0);
    end
    w_nb[t]++;
    while (wlo < wgen && w_nb[wlo] > wq[wlo].len) wlo++;
  endfunction

  task automatic drv_s();
    int t;
    logic [S_W-1:0] d;  logic [SB-1:0] st;
    if (!(s_awvalid && !s_awready)) begin
      if (awk < wgen && cyc >= aw_at && pct(p_awv)) begin
        s_awvalid <= 1; s_awid <= idval(w_id[awk]); s_awaddr <= ADDR_W'(wq[awk].addr); s_awlen <= 8'(wq[awk].len);
        s_awsize <= 3'(wq[awk].size); s_awburst <= 2'(wq[awk].burst); s_awlock <= 2'(wq[awk].lock);
        {s_awcache, s_awprot, s_awqos, s_awregion} <= w_side[awk];
      end else s_awvalid <= 0;
    end
    if (!(s_arvalid && !s_arready)) begin
      if (ark < rgen && cyc >= aw_at && pct(p_arv)) begin
        s_arvalid <= 1; s_arid <= idval(r_id[ark]); s_araddr <= ADDR_W'(rq[ark].addr); s_arlen <= 8'(rq[ark].len);
        s_arsize <= 3'(rq[ark].size); s_arburst <= 2'(rq[ark].burst); s_arlock <= 2'(rq[ark].lock);
        {s_arcache, s_arprot, s_arqos, s_arregion} <= r_side[ark];
      end else s_arvalid <= 0;
    end
    if (!(s_wvalid && !s_wready)) begin
      t = (cyc >= w_at && pct(p_wv)) ? pick_w() : -1;
      if (t >= 0) begin
        make_w(t, d, st);
        s_wvalid <= 1; s_wid <= idval(w_id[t]); s_wdata <= d; s_wstrb <= st;
        s_wlast_true <= (w_nb[t] > wq[t].len);
        s_wlast <= wlast_bad ? pct(50) : (w_nb[t] > wq[t].len);
      end else s_wvalid <= 0;
    end
    s_bready <= pct(p_sbr);
    s_rready <= pct(p_srr);
  endtask

  task automatic drv_m();
    int c [$];
    int i, j, k, resp;
    bit seen, any;
    exp_t x;
    logic [M_W-1:0] d;
    bit [63:0] a;
    // AWREADY: with aw_after_w it waits for data of the burst. IHI0022 A3.3.1 lets a subordinate wait for WVALID. A wait
    // for the whole burst (value 1) stopped the AXI3 write path before the lanes stored their data (BUG-004).
    any = 0;
    for (k = 0; k < NK; k++) any |= (wdn[k] > aca[k] || (aw_after_w == 2 && (wst[k] > aca[k] || (m_wvalid && (!AXI3 || idx(m_wid) == k))))) && (!AXI3 || (m_awvalid && !m_awready && idx(m_awid) == k));
    m_awready <= !hold_aw && pct(p_mawr) && (!aw_after_w || (any && !m_awready));
    m_arready <= pct(p_marr);
    m_wready  <= pct(p_mwr);
    if (!(m_bvalid && !m_bready)) begin
      if (m_bvalid) begin
        for (i = 0; i < pb_txn.size(); i++) if (pb_txn[i] == mb_txn) begin pb_txn.delete(i); pb_lock.delete(i); pb_t.delete(i); break; end
      end
      m_bvalid <= 0;
      if (pb_txn.size() > 0 && !hold_b && pct(p_mb)) begin
        for (i = 0; i < pb_txn.size(); i++) begin
          seen = 0;
          for (j = 0; j < i; j++) seen |= (w_id[pb_txn[j]] == w_id[pb_txn[i]]);
          if (!seen && pb_t[i] <= cyc) c.push_back(i);
        end
        if (c.size() > 0) begin
          i = c[rr(c.size())];
          mb_txn = pb_txn[i];
          if (bs_script.size() > 0) resp = bs_script.pop_front();
          else resp = pct(err_pct) ? 2 + rr(2) : ((pb_lock[i] == 1 && pct(70)) ? 1 : 0);
          mb_resp = resp;
          m_bvalid <= 1; m_bid <= idval(w_id[mb_txn]); m_bresp <= 2'(resp);
        end
      end
    end
    if (!(m_rvalid && !m_rready)) begin
      m_rvalid <= 0;
      if (acc_ar.size() > 0 && !hold_r && pct(p_mr)) begin
        x = acc_ar[0];
        a = beat_addr(x.b, mr_n);
        for (i = 0; i < MB; i++) begin
          d[i*8 +: 8] = 8'(rnd());
          if (i >= int'(a % 64'(MB)) && i <= int'(beat_end(a, x.b.size) % 64'(MB))) d[i*8 +: 8] = fpat((a / 64'(MB)) * 64'(MB) + 64'(i));
        end
        if (rs_script.size() > 0) resp = rs_script.pop_front();
        else resp = pct(err_pct) ? 2 + rr(2) : ((x.b.lock == 1 && pct(70)) ? 1 : 0);
        m_rvalid <= 1; m_rid <= idval(r_id[x.txn]); m_rdata <= d; m_rresp <= 2'(resp);
        m_rlast_true <= (mr_n == x.b.len);
        m_rlast <= rlast_bad ? pct(50) : (mr_n == x.b.len);
        if (mr_n == x.b.len) begin mr_n = 0; void'(acc_ar.pop_front()); end
        else mr_n++;
      end
    end
  endtask

  function automatic void clear_model();
    int k;
    wgen = 0; rgen = 0; awk = 0; ark = 0; wlo = 0; w_done = 0; r_done = 0;
    for (k = 0; k < NK; k++) begin
      exp_aw[k].delete(); acc_aw[k].delete(); ewd[k].delete(); ews[k].delete(); ewl[k].delete(); mwd[k].delete();
      mws[k].delete(); blen[k].delete(); brem[k] = 0; awp[k] = 0; wst[k] = 0; wdn[k] = 0; aca[k] = 0; mwcnt[k] = 0;
    end
    for (k = 0; k < NID; k++) begin inf_w[k] = 0; sbq[k].delete(); end
    exp_ar.delete(); acc_ar.delete(); ord3.delete(); pb_txn.delete(); pb_lock.delete(); pb_t.delete();
    er_txn.delete(); er_beat.delete(); er_resp.delete(); rs_script.delete(); bs_script.delete();
    inf_r = 0; inf_rid = 0; max_w = 0; max_r = 0; max_ids = 0; wpend = 0; mr_n = 0; mr_txn = 0; mr_beat = 0; mr_left = 0;
    last_wk = -1; q_mawv = 0; q_marv = 0; q_mawr = 0; q_marr = 0;
    for (k = 0; k < 13; k++) lat[k] = -1;
    gmem.delete(); mmem.delete();
    page = {rnd(), rnd()} & ~64'h3fff;
    rdseed = rnd();
  endfunction

  int ntx;                  // transactions of a random batch
  bit active;               // 1 after the first cycle of a batch
  bit stop;                 // 1 while the models are held
  always @(posedge clk) begin : p_models
    cyc = cyc + 1;
    if (!rst_n || stop) begin
      s_awvalid <= 0; s_wvalid <= 0; s_arvalid <= 0; s_bready <= 0; s_rready <= 0;
      m_awready <= 0; m_wready <= 0; m_arready <= 0; m_bvalid <= 0; m_rvalid <= 0;
      active = 0;
    end else begin
      if (!active) expand();
      active = 1;
      mon_addr(); mon_w(); mon_b(); mon_r();
      drv_s(); drv_m();
    end
  end

  // TEST-019: between two clock edges every input is inverted for 1 ns
  logic [OUT_W-1:0] snap;
  always @(negedge clk) if (glitch_en && rst_n && !stop) begin
    #1 snap = all_out;
    glitch = 1'b1;
    #1 chk(22, all_out === snap, "an output follows an input");
    glitch = 1'b0;
  end

  // ---------------------------------------------------------------------------------------------------------
  // test support
  // ---------------------------------------------------------------------------------------------------------
  function automatic void knobs(input int p);
    p_awv = p; p_wv = p; p_arv = p; p_sbr = p; p_srr = p; p_mawr = p; p_mwr = p; p_mb = p; p_marr = p; p_mr = p;
    err_pct = 0; strb_mode = 0; hold_b = 0; hold_r = 0; hold_aw = 0; aw_after_w = 0; w_early = 0; wlast_bad = 0;
    rlast_bad = 0; glitch_en = 0; aw_at = 0; w_at = 0;
  endfunction
  function automatic void knobs_rnd();
    int l [4];
    l = '{30, 60, 85, 100};
    knobs(100);
    p_awv = l[rr(4)]; p_wv = l[rr(4)]; p_arv = l[rr(4)]; p_sbr = l[rr(4)]; p_srr = l[rr(4)];
    p_mawr = l[rr(4)]; p_mwr = l[rr(4)]; p_mb = l[rr(4)]; p_marr = l[rr(4)]; p_mr = l[rr(4)];
    err_pct = pct(50) ? 0 : 15; strb_mode = rr(3); w_early = pct(50); aw_after_w = pct(20) ? (pct(50) ? 2 : 1) : 0;
  endfunction

  // the models are stopped while the transactions of a batch are written
  task automatic batch_begin();
    stop = 1;
    @(posedge clk); #1;
    clear_model();
  endtask

  // run the batch to its end, then compare the memories
  task automatic batch_end();
    int idle, a0, b0, left;
    stop = 0; idle = 0; a0 = -1; b0 = 0;
    while ((w_done < wgen || r_done < rgen) && idle < 5000) begin
      @(posedge clk); #1;
      b0 = w_done + r_done + wst[0] + er_txn.size() + int'(m_wvalid && m_wready) + int'(m_rvalid && m_rready);
      idle = (b0 == a0) ? idle + 1 : 0;
      a0 = b0;
    end
    repeat (4) @(posedge clk);
    #1;
    left = exp_ar.size() + acc_ar.size() + er_txn.size() + pb_txn.size();
    for (int k = 0; k < NK; k++) left += exp_aw[k].size() + acc_aw[k].size() + ewd[k].size() + mwd[k].size();
    if (idle >= 5000) begin                          // state of a batch that stopped
      $display("HANG aw_after_w=%0d w_early=%0d | S AW %b/%b id %h W %b/%b id %h | M AW %b/%b id %h len %0d W %b/%b id %h B %b/%b", aw_after_w,
               w_early, s_awvalid, s_awready, s_awid, s_wvalid, s_wready, s_wid, m_awvalid, m_awready, m_awid, m_awlen, m_wvalid,
               m_wready, m_wid, m_bvalid, m_bready);
      for (int k = 0; k < NK; k++)
        $display("HANG key %0d id %h: M AW presented %0d accepted %0d, M bursts with complete data %0d, beats of the open burst %0d", k,
                 idval(k), awp[k], aca[k], wdn[k], mwcnt[k]);
    end
    chk(19, w_done == wgen && r_done == rgen && left == 0,
        $sformatf("writes %0d of %0d, reads %0d of %0d, left %0d", w_done, wgen, r_done, rgen, left));
    if (wgen > 0) begin
      left = 0;
      foreach (gmem[a]) if (!mmem.exists(a) || mmem[a] != gmem[a]) left++;
      chk(18, left == 0 && mmem.num() == gmem.num(), $sformatf("%0d bytes differ, sizes %0d and %0d", left, mmem.num(), gmem.num()));
    end
    stop = 1;
    @(posedge clk); #1;
  endtask

  task automatic do_reset(input bit check);
    #2 rst_n = 0;
    #1 if (check) chk(20, {s_awready, s_wready, s_arready, s_bvalid, s_rvalid, m_awvalid, m_wvalid, m_arvalid, m_bready, m_rready} === 10'd0,
                      "an output is not 0 in reset");
    repeat (4) begin
      @(posedge clk); #1;
      if (check) chk(20, {s_awready, s_wready, s_arready, s_bvalid, s_rvalid, m_awvalid, m_wvalid, m_arvalid, m_bready, m_rready} === 10'd0,
                     "an output is not 0 in reset");
    end
    stop = 1;
    #6 rst_n = 1;
    #1 if (check) chk(21, {s_awready, s_wready, s_arready, m_bready, m_rready} === 5'd0, "READY before the first clock edge");
    @(posedge clk); #1;
    if (check) chk(21, s_awready && s_arready && !s_wready, "AWREADY and ARREADY after the first clock edge");
  endtask

  // latency of a single write and a single read, throughput of a row of bursts (section 10.3)
  task automatic timing();
    int x, n, st;
    // AXI3 with two or more lanes: the first burst waits for its last beat (DEC-018)
    st = (AXI3 && IL_DEPTH > 1) ? ((2 * RATIO < 16) ? 2 * RATIO : 16) - 1 : 0;
    batch_begin(); knobs(100);
    w_at = cyc + 25;
    add2(0, 0, 1, LS, INCR, 0);
    batch_end();
    if (!AXI3) chk(23, lat[1] - lat[0] == 3 + AW_EN, $sformatf("AW latency %0d", lat[1] - lat[0]));
    else       chk(23, lat[1] - lat[2] == 2 + st + AW_EN, $sformatf("AXI3 W to AWVALID %0d", lat[1] - lat[2]));
    chk(23, lat[3] - lat[2] == (AXI3 ? 3 + st : 1) + W_EN, $sformatf("W latency %0d", lat[3] - lat[2]));
    chk(23, lat[5] - lat[4] == B_EN, $sformatf("B latency %0d", lat[5] - lat[4]));
    chk(23, lat[7] - lat[6] == 3 + AR_EN, $sformatf("AR latency %0d", lat[7] - lat[6]));
    batch_begin(); knobs(100);
    add(0, 0, 0, 0, LS, INCR, 0);
    batch_end();
    chk(23, lat[9] - lat[8] == 1 + R_EN, $sformatf("R latency %0d", lat[9] - lat[8]));
    for (x = LM; x <= LS; x += LS - LM) begin
      batch_begin(); knobs(100);
      for (n = 0; n < 6; n++) add2(0, 0, 15, x, INCR, 0);
      batch_end();
      n = 6 * 16 * (1 << (x - LM));
      chk(24, lat[8] - lat[12] + 1 == n, $sformatf("R: %0d beats in %0d cycles", n, lat[8] - lat[12] + 1));
      if (!AXI3) chk(24, lat[11] - lat[10] + 1 == n, $sformatf("W: %0d beats in %0d cycles", n, lat[11] - lat[10] + 1));
      else       chk(24, lat[11] - lat[10] + 1 <= n + n / 16, $sformatf("AXI3 W: %0d beats in %0d cycles", n, lat[11] - lat[10] + 1));
      $display("PERF size %0d: %0d beats, W %0d cycles, R %0d cycles", x, n, lat[11] - lat[10] + 1, lat[8] - lat[12] + 1);
    end
  endtask

  task automatic random_batch(input int n);
    batch_begin(); knobs_rnd();
    rlast_bad = pct(50); wlast_bad = pct(50);
    for (int i = 0; i < n; i++) begin add_rnd(1, pct(70) ? 0 : rr(NID)); add_rnd(0, pct(70) ? 0 : rr(NID)); end
    batch_end();
  endtask

`include "dns_tests.svh"

  // ---------------------------------------------------------------------------------------------------------
  // main
  // ---------------------------------------------------------------------------------------------------------
  int seed, only, nact, abad, anone, vcdcyc;
  string vf;
  initial begin
    if (!$value$plusargs("SEED=%d", seed)) seed = 1;
    if (!$value$plusargs("TEST=%d", only)) only = 0;
    if (!$value$plusargs("NTX=%d", ntx)) ntx = NTX;
    if (!$value$plusargs("VCDCYC=%d", vcdcyc)) vcdcyc = 0;
    rng = 32'h1234_5678 ^ (seed * 32'h9E37_79B9);
    if (rng == 0) rng = 1;
    repeat (5) void'(rnd());
    if ($value$plusargs("VCD=%s", vf)) begin $dumpfile(vf); $dumpvars; end
`ifdef VLSIT_SYNTHESIS
    $display("SIM-BRANCH: synthesis");
`endif
    $display("RUN tb_dns profile=%0d S=%0d M=%0d addr=%0d id=%0d wd=%0d rd=%0d bd=%0d il=%0d slices=%0d%0d%0d%0d%0d seed=%0d test=%0d",
             PROFILE, S_W, M_W, ADDR_W, ID_W, WR_DEPTH, RD_DEPTH, BD, IL_DEPTH, AW_EN, W_EN, B_EN, AR_EN, R_EN, seed, only);
    stop = 1; cyc = 0; cur_test = 0; test_fails = 0;
    knobs(100);
    clear_model();
    rst_n = 1; #1 rst_n = 0;                            // an edge, so that the asynchronous reset is seen at time 0
    repeat (2) @(posedge clk);
    do_reset(0);
    for (int t = 1; t <= 19 && cf[19] == 0; t++) if (only == 0 || only == t) begin
      cur_test = t; test_fails = 0;
      for (int i = 0; i < NC; i++) ch0[i] = ch[i];
      run_test(t);
      nact = 0;
      for (int i = 0; i < NC; i++) nact += (ch[i] > ch0[i]);
      if (nact == 0) $display("TEST-%03d N/A in this configuration", t);
      else begin
        if (nact < 5) begin cf[0]++; $display("CHECK FAIL TEST-%03d only %0d checks active", t, nact); end
        $write("TEST-%03d %s checks active: ", t, (test_fails == 0 && nact >= 5) ? "PASS" : "FAIL");
        for (int i = 1; i < NC; i++) if (ch[i] > ch0[i]) $write("C%02d=%0d ", i, ch[i] - ch0[i]);
        $display("");
      end
    end
    // report
    abad = 0; anone = 0; nact = 0;
    for (int i = 1; i < NC; i++) begin $display("%-100s hits %8d fails %0d", cn[i], ch[i], cf[i]); nact += cf[i]; end
    nact += cf[0];
    for (int i = 0; i < 35; i++) begin
      $display("%-100s S hits %7d fails %0d | M hits %7d fails %0d", u_chk_s.nm[i], u_chk_s.hit[i], u_chk_s.bad[i], u_chk_m.hit[i], u_chk_m.bad[i]);
      abad += u_chk_s.bad[i] + u_chk_m.bad[i];
      if (only == 0) anone += int'(u_chk_s.en[i] != 0 && u_chk_s.hit[i] == 0) + int'(u_chk_m.en[i] != 0 && u_chk_m.hit[i] == 0);
    end
    for (int w = 0; w < 2; w++) for (int b = 0; b < 3; b++) for (int c = 0; c < 2; c++)
      $display("COV-001 %s %s %s slot0 len1=%0d len2-16=%0d len17+=%0d | other slot len1=%0d len2-16=%0d len17+=%0d", w ? "WR" : "RD",
               b == 0 ? "FIXED" : b == 1 ? "INCR" : "WRAP", c ? "convert" : "pass", cov_req[w][b][c][0][0], cov_req[w][b][c][0][1],
               cov_req[w][b][c][0][2], cov_req[w][b][c][1][0], cov_req[w][b][c][1][1], cov_req[w][b][c][1][2]);
    for (int i = 0; i < 4; i++) $display("COV-003 first=%0d R pairs %0d %0d %0d %0d | B pairs %0d %0d %0d %0d", i, cov_rp[i][0], cov_rp[i][1],
                                         cov_rp[i][2], cov_rp[i][3], cov_bp[i][0], cov_bp[i][1], cov_bp[i][2], cov_bp[i][3]);
    $display("COV-004 write IDs in flight 1:%0d 2:%0d 3:%0d 4:%0d, stream switches inside a burst %0d", cov_ids[1], cov_ids[2], cov_ids[3], cov_ids[4], cov_sw);
    $display("cycles %0d, check failures: %0d", cyc, nact);
    $display("assertion failures: %0d, assertions never exercised: %0d", abad, anone);
    if (nact == 0 && abad == 0 && anone == 0) begin $display("PASS tb_dns"); $finish; end
    else begin $display("FAIL tb_dns"); $fatal(1); end
  end

  initial begin
    @(posedge clk);
    if (vcdcyc > 0) begin repeat (vcdcyc) @(posedge clk); $dumpoff; end
  end

endmodule
