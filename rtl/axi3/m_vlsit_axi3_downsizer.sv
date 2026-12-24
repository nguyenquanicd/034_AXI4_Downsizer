/*
 * Project      : VLSIT AXI4 Downsizer RTL
 * Author       : Nguyen Quan and Claude Opus 5.6 (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-24
 * Description  : AXI3 top of the AXI downsizer: a subordinate of S bits and a manager of M bits,
 *                S larger than M, with write data interleaving between
 *                PARA_AXI_WR_INTERLEAVE_DEPTH write IDs (DEC-008). The AXI3 profile has 4-bit
 *                lengths, a 2-bit lock and WID, and no QOS and REGION; these path inputs are tied
 *                to 0. The top contains the instances of the write path and the read path and the
 *                run flag, which keeps every ready output at 0 from the reset to the first clock
 *                edge after it (REQ-IF-004). One clock and one reset, no registers for software.
 */
`timescale 1ns/1ps
module m_vlsit_axi3_downsizer #(
  // Parameter Description: data width of the wide subordinate side. Larger than PARA_AXI_M_DATA_W.
  // Parameter values: a power of 2 from 8 to 1024; default is 128.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_S_DATA_W = 128,
  // Parameter Description: data width of the narrow manager side. Smaller than PARA_AXI_S_DATA_W.
  // Parameter values: a power of 2 from 8 to 1024; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_M_DATA_W = 32,
  // Parameter Description: address width of both sides.
  // Parameter values: 12 to 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_ADDR_W = 32,
  // Parameter Description: transaction ID width of both sides.
  // Parameter values: 1 to 32; default is 4.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_ID_W = 4,
  // Parameter Description: write transactions in flight, for each write ID lane.
  // Parameter values: a power of 2 of 2 or more; default is 4.
  // Parameter unit: count
  parameter logic [31:0] PARA_AXI_WR_OUTSTANDING_DEPTH = 4,
  // Parameter Description: read transactions in flight.
  // Parameter values: a power of 2 of 2 or more; default is 4.
  // Parameter unit: count
  parameter logic [31:0] PARA_AXI_RD_OUTSTANDING_DEPTH = 4,
  // Parameter Description: narrow write bursts of one lane that wait for a response.
  // Parameter values: a power of 2 of 2 or more; default is 8.
  // Parameter unit: count
  parameter logic [31:0] PARA_AXI_WR_BURST_DEPTH = 8,
  // Parameter Description: write ID lanes, the write streams that can be interleaved.
  // Parameter values: 1 to 8; default is 2.
  // Parameter unit: count
  parameter logic [31:0] PARA_AXI_WR_INTERLEAVE_DEPTH = 2,
  // Parameter Description: register slice of the AW channel; 0 replaces it by wires.
  // Parameter values: 0 or 1; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_AXI_AW_SLICE_EN = 1,
  // Parameter Description: register slice of the W channel; 0 replaces it by wires.
  // Parameter values: 0 or 1; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_AXI_W_SLICE_EN = 1,
  // Parameter Description: register slice of the B channel; 0 replaces it by wires.
  // Parameter values: 0 or 1; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_AXI_B_SLICE_EN = 1,
  // Parameter Description: register slice of the AR channel; 0 replaces it by wires.
  // Parameter values: 0 or 1; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_AXI_AR_SLICE_EN = 1,
  // Parameter Description: register slice of the R channel; 0 replaces it by wires.
  // Parameter values: 0 or 1; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_AXI_R_SLICE_EN = 1,
  localparam logic [31:0] LPARA_TIE_W = 8,
  localparam logic [31:0] LPARA_AXI_LEN_W = 4,
  localparam logic [31:0] LPARA_AXI_LOCK_W = 2
) (
  // Clock and reset
  input  wire                            i_clk_axi,
  input  wire                            i_rst_n_axi,

  // Subordinate side, write address channel
  input  wire  [PARA_AXI_ID_W-1:0]       i_axi_awid,
  input  wire  [PARA_AXI_ADDR_W-1:0]     i_axi_awaddr,
  input  wire  [LPARA_AXI_LEN_W-1:0]     i_axi_awlen,
  input  wire  [2:0]                     i_axi_awsize,
  input  wire  [1:0]                     i_axi_awburst,
  input  wire  [LPARA_AXI_LOCK_W-1:0]    i_axi_awlock,
  input  wire  [3:0]                     i_axi_awcache,
  input  wire  [2:0]                     i_axi_awprot,
  input  wire                            i_axi_awvalid,
  output logic                           o_axi_awready,

  // Subordinate side, write data channel
  input  wire  [PARA_AXI_ID_W-1:0]       i_axi_wid,
  input  wire  [PARA_AXI_S_DATA_W-1:0]   i_axi_wdata,
  input  wire  [PARA_AXI_S_DATA_W/8-1:0] i_axi_wstrb,
  input  wire                            i_axi_wlast,
  input  wire                            i_axi_wvalid,
  output logic                           o_axi_wready,

  // Subordinate side, write response channel
  output logic [PARA_AXI_ID_W-1:0]       o_axi_bid,
  output logic [1:0]                     o_axi_bresp,
  output logic                           o_axi_bvalid,
  input  wire                            i_axi_bready,

  // Subordinate side, read address channel
  input  wire  [PARA_AXI_ID_W-1:0]       i_axi_arid,
  input  wire  [PARA_AXI_ADDR_W-1:0]     i_axi_araddr,
  input  wire  [LPARA_AXI_LEN_W-1:0]     i_axi_arlen,
  input  wire  [2:0]                     i_axi_arsize,
  input  wire  [1:0]                     i_axi_arburst,
  input  wire  [LPARA_AXI_LOCK_W-1:0]    i_axi_arlock,
  input  wire  [3:0]                     i_axi_arcache,
  input  wire  [2:0]                     i_axi_arprot,
  input  wire                            i_axi_arvalid,
  output logic                           o_axi_arready,

  // Subordinate side, read data channel
  output logic [PARA_AXI_ID_W-1:0]       o_axi_rid,
  output logic [PARA_AXI_S_DATA_W-1:0]   o_axi_rdata,
  output logic [1:0]                     o_axi_rresp,
  output logic                           o_axi_rlast,
  output logic                           o_axi_rvalid,
  input  wire                            i_axi_rready,

  // Manager side, write address channel
  output logic [PARA_AXI_ID_W-1:0]       o_axi_awid,
  output logic [PARA_AXI_ADDR_W-1:0]     o_axi_awaddr,
  output logic [LPARA_AXI_LEN_W-1:0]     o_axi_awlen,
  output logic [2:0]                     o_axi_awsize,
  output logic [1:0]                     o_axi_awburst,
  output logic [LPARA_AXI_LOCK_W-1:0]    o_axi_awlock,
  output logic [3:0]                     o_axi_awcache,
  output logic [2:0]                     o_axi_awprot,
  output logic                           o_axi_awvalid,
  input  wire                            i_axi_awready,

  // Manager side, write data channel
  output logic [PARA_AXI_ID_W-1:0]       o_axi_wid,
  output logic [PARA_AXI_M_DATA_W-1:0]   o_axi_wdata,
  output logic [PARA_AXI_M_DATA_W/8-1:0] o_axi_wstrb,
  output logic                           o_axi_wlast,
  output logic                           o_axi_wvalid,
  input  wire                            i_axi_wready,

  // Manager side, write response channel
  input  wire  [PARA_AXI_ID_W-1:0]       i_axi_bid,
  input  wire  [1:0]                     i_axi_bresp,
  input  wire                            i_axi_bvalid,
  output logic                           o_axi_bready,

  // Manager side, read address channel
  output logic [PARA_AXI_ID_W-1:0]       o_axi_arid,
  output logic [PARA_AXI_ADDR_W-1:0]     o_axi_araddr,
  output logic [LPARA_AXI_LEN_W-1:0]     o_axi_arlen,
  output logic [2:0]                     o_axi_arsize,
  output logic [1:0]                     o_axi_arburst,
  output logic [LPARA_AXI_LOCK_W-1:0]    o_axi_arlock,
  output logic [3:0]                     o_axi_arcache,
  output logic [2:0]                     o_axi_arprot,
  output logic                           o_axi_arvalid,
  input  wire                            i_axi_arready,

  // Manager side, read data channel
  input  wire  [PARA_AXI_ID_W-1:0]       i_axi_rid,
  input  wire  [PARA_AXI_M_DATA_W-1:0]   i_axi_rdata,
  input  wire  [1:0]                     i_axi_rresp,
  input  wire                            i_axi_rlast,
  input  wire                            i_axi_rvalid,
  output logic                           o_axi_rready
);

  // Internal signal declarations
  logic [LPARA_TIE_W-1:0] w_tie_zero;
  logic reg_run;

  // Run flag, set once and cleared only by the reset by design: 0 in reset, 1 from the first clock
  // edge after the release. It gates the ready outputs.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_run
    if (!i_rst_n_axi)
      reg_run <= 1'b0;
    else
      reg_run <= 1'b1;
  end

  // Tie of the QOS and REGION inputs of both paths, which AXI3 does not have.
  m_vlsit_tie #(
    .PARA_TIE_WIDTH (LPARA_TIE_W),
    .PARA_TIE_VALUE (32'd0)
  ) u_tie_qos_region (
    .o_tie (w_tie_zero)
  );

  // Write path: AW, W and B channels.
  m_vlsit_dns_wr_path #(
    .PARA_AXI_S_DATA_W             (PARA_AXI_S_DATA_W),
    .PARA_AXI_M_DATA_W             (PARA_AXI_M_DATA_W),
    .PARA_AXI_ADDR_W               (PARA_AXI_ADDR_W),
    .PARA_AXI_ID_W                 (PARA_AXI_ID_W),
    .PARA_AXI_LEN_W                (LPARA_AXI_LEN_W),
    .PARA_AXI_LOCK_W               (LPARA_AXI_LOCK_W),
    .PARA_AXI3_EN                  (1),
    .PARA_LANE_NUM                 (PARA_AXI_WR_INTERLEAVE_DEPTH),
    .PARA_AXI_WR_OUTSTANDING_DEPTH (PARA_AXI_WR_OUTSTANDING_DEPTH),
    .PARA_AXI_WR_BURST_DEPTH       (PARA_AXI_WR_BURST_DEPTH),
    .PARA_AXI_AW_SLICE_EN          (PARA_AXI_AW_SLICE_EN),
    .PARA_AXI_W_SLICE_EN           (PARA_AXI_W_SLICE_EN),
    .PARA_AXI_B_SLICE_EN           (PARA_AXI_B_SLICE_EN)
  ) u_wr_path (
    .i_clk_axi      (i_clk_axi),
    .i_rst_n_axi    (i_rst_n_axi),
    .i_run          (reg_run),
    .i_axi_awid     (i_axi_awid),
    .i_axi_awaddr   (i_axi_awaddr),
    .i_axi_awlen    (i_axi_awlen),
    .i_axi_awsize   (i_axi_awsize),
    .i_axi_awburst  (i_axi_awburst),
    .i_axi_awlock   (i_axi_awlock),
    .i_axi_awcache  (i_axi_awcache),
    .i_axi_awprot   (i_axi_awprot),
    .i_axi_awqos    (w_tie_zero[3:0]),
    .i_axi_awregion (w_tie_zero[7:4]),
    .i_axi_awvalid  (i_axi_awvalid),
    .o_axi_awready  (o_axi_awready),
    .i_axi_wid      (i_axi_wid),
    .i_axi_wdata    (i_axi_wdata),
    .i_axi_wstrb    (i_axi_wstrb),
    .i_axi_wlast    (i_axi_wlast),
    .i_axi_wvalid   (i_axi_wvalid),
    .o_axi_wready   (o_axi_wready),
    .o_axi_bid      (o_axi_bid),
    .o_axi_bresp    (o_axi_bresp),
    .o_axi_bvalid   (o_axi_bvalid),
    .i_axi_bready   (i_axi_bready),
    .o_axi_awid     (o_axi_awid),
    .o_axi_awaddr   (o_axi_awaddr),
    .o_axi_awlen    (o_axi_awlen),
    .o_axi_awsize   (o_axi_awsize),
    .o_axi_awburst  (o_axi_awburst),
    .o_axi_awlock   (o_axi_awlock),
    .o_axi_awcache  (o_axi_awcache),
    .o_axi_awprot   (o_axi_awprot),
    .o_axi_awqos    (),
    .o_axi_awregion (),
    .o_axi_awvalid  (o_axi_awvalid),
    .i_axi_awready  (i_axi_awready),
    .o_axi_wid      (o_axi_wid),
    .o_axi_wdata    (o_axi_wdata),
    .o_axi_wstrb    (o_axi_wstrb),
    .o_axi_wlast    (o_axi_wlast),
    .o_axi_wvalid   (o_axi_wvalid),
    .i_axi_wready   (i_axi_wready),
    .i_axi_bid      (i_axi_bid),
    .i_axi_bresp    (i_axi_bresp),
    .i_axi_bvalid   (i_axi_bvalid),
    .o_axi_bready   (o_axi_bready)
  );

  // Read path: AR and R channels.
  m_vlsit_dns_rd_path #(
    .PARA_AXI_S_DATA_W             (PARA_AXI_S_DATA_W),
    .PARA_AXI_M_DATA_W             (PARA_AXI_M_DATA_W),
    .PARA_AXI_ADDR_W               (PARA_AXI_ADDR_W),
    .PARA_AXI_ID_W                 (PARA_AXI_ID_W),
    .PARA_AXI_LEN_W                (LPARA_AXI_LEN_W),
    .PARA_AXI_LOCK_W               (LPARA_AXI_LOCK_W),
    .PARA_AXI_RD_OUTSTANDING_DEPTH (PARA_AXI_RD_OUTSTANDING_DEPTH),
    .PARA_AXI_AR_SLICE_EN          (PARA_AXI_AR_SLICE_EN),
    .PARA_AXI_R_SLICE_EN           (PARA_AXI_R_SLICE_EN)
  ) u_rd_path (
    .i_clk_axi      (i_clk_axi),
    .i_rst_n_axi    (i_rst_n_axi),
    .i_run          (reg_run),
    .i_axi_arid     (i_axi_arid),
    .i_axi_araddr   (i_axi_araddr),
    .i_axi_arlen    (i_axi_arlen),
    .i_axi_arsize   (i_axi_arsize),
    .i_axi_arburst  (i_axi_arburst),
    .i_axi_arlock   (i_axi_arlock),
    .i_axi_arcache  (i_axi_arcache),
    .i_axi_arprot   (i_axi_arprot),
    .i_axi_arqos    (w_tie_zero[3:0]),
    .i_axi_arregion (w_tie_zero[7:4]),
    .i_axi_arvalid  (i_axi_arvalid),
    .o_axi_arready  (o_axi_arready),
    .o_axi_rid      (o_axi_rid),
    .o_axi_rdata    (o_axi_rdata),
    .o_axi_rresp    (o_axi_rresp),
    .o_axi_rlast    (o_axi_rlast),
    .o_axi_rvalid   (o_axi_rvalid),
    .i_axi_rready   (i_axi_rready),
    .o_axi_arid     (o_axi_arid),
    .o_axi_araddr   (o_axi_araddr),
    .o_axi_arlen    (o_axi_arlen),
    .o_axi_arsize   (o_axi_arsize),
    .o_axi_arburst  (o_axi_arburst),
    .o_axi_arlock   (o_axi_arlock),
    .o_axi_arcache  (o_axi_arcache),
    .o_axi_arprot   (o_axi_arprot),
    .o_axi_arqos    (),
    .o_axi_arregion (),
    .o_axi_arvalid  (o_axi_arvalid),
    .i_axi_arready  (i_axi_arready),
    .i_axi_rid      (i_axi_rid),
    .i_axi_rdata    (i_axi_rdata),
    .i_axi_rresp    (i_axi_rresp),
    .i_axi_rlast    (i_axi_rlast),
    .i_axi_rvalid   (i_axi_rvalid),
    .o_axi_rready   (o_axi_rready)
  );

endmodule
