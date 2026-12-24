/*
 * Project      : VLSIT AXI4 Downsizer RTL
 * Author       : Nguyen Quan and Claude Opus 5.6 (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-24
 * Description  : Beat address of the AXI downsizer (module specification M05). A queue holds the
 *                attributes of the accepted requests. For each wide beat of the oldest request
 *                the outputs give the first and the last slot, a slot being one narrow word of
 *                the wide bus, and the last-beat flag. The transfer address follows IHI 0022H.c
 *                A3.4.2 for INCR, WRAP and FIXED. Wrap-around uses a mask, since the container
 *                size is a power of 2. The parent never pushes into a full queue, because it
 *                counts the transactions.
 */
`timescale 1ns/1ps
module m_vlsit_dns_beat_addr #(
  // Parameter Description: data width of the wide subordinate side. Larger than PARA_AXI_M_DATA_W.
  // Parameter values: a power of 2 from 8 to 1024; default is 128.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_S_DATA_W = 128,
  // Parameter Description: data width of the narrow manager side. Smaller than PARA_AXI_S_DATA_W.
  // Parameter values: a power of 2 from 8 to 1024; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_M_DATA_W = 32,
  // Parameter Description: width of the burst length field. Sets the longest burst.
  // Parameter values: 8 for AXI4 and 4 for AXI3; default is 8.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_LEN_W = 8,
  // Parameter Description: entries of the attribute queue.
  // Parameter values: a power of 2 of 2 or more; default is 4.
  // Parameter unit: count
  parameter logic [31:0] PARA_DEPTH = 4,
  localparam logic [31:0] LPARA_S_SIZE = $clog2(PARA_AXI_S_DATA_W / 8),
  localparam logic [31:0] LPARA_M_SIZE = $clog2(PARA_AXI_M_DATA_W / 8),
  localparam logic [31:0] LPARA_SLOT_W = LPARA_S_SIZE - LPARA_M_SIZE,
  localparam logic [31:0] LPARA_ENT_W = LPARA_S_SIZE + PARA_AXI_LEN_W + 5,
  localparam logic [31:0] LPARA_ENT_CNT_W = $clog2(PARA_DEPTH + 1)
) (
  // Clock and reset
  input  wire                       i_clk_axi,
  input  wire                       i_rst_n_axi,

  // Accepted request
  input  wire                       i_push,
  input  wire  [LPARA_S_SIZE-1:0]   i_push_addr,
  input  wire  [PARA_AXI_LEN_W-1:0] i_push_len,
  input  wire  [2:0]                i_push_size,
  input  wire  [1:0]                i_push_burst,

  // Slots of the current wide beat
  output logic                      o_ent_valid,
  output logic                      o_ent_more,
  input  wire                       i_beat_nxt,
  output logic [LPARA_SLOT_W-1:0]   o_slot_first,
  output logic [LPARA_SLOT_W-1:0]   o_slot_last,
  output logic                      o_beat_last
);

  // AXI burst types (IHI 0022H.c A3.4.1). The value 2'b11 is reserved and handled as INCR.
  typedef enum logic [1:0] {
    ENUM_AXI_BURST_FIXED = 2'b00,
    ENUM_AXI_BURST_INCR  = 2'b01,
    ENUM_AXI_BURST_WRAP  = 2'b10
  } axi_burst_type_def;

  // Internal signal declarations
  logic [LPARA_ENT_W-1:0]    w_ent_data;
  logic                      w_ent_empty;
  logic [LPARA_ENT_CNT_W-1:0] w_ent_cnt;
  logic                      w_ent_pop;
  logic [LPARA_S_SIZE-1:0]   w_ent_addr;
  logic [PARA_AXI_LEN_W-1:0] w_ent_len;
  logic [2:0]                w_ent_size;
  logic [1:0]                w_ent_burst;
  axi_burst_type_def         w_burst_type;
  logic [LPARA_S_SIZE-1:0]   w_size_mask;
  logic [LPARA_S_SIZE-1:0]   w_wrap_mask;
  logic [LPARA_S_SIZE-1:0]   w_beat_addr;
  logic [LPARA_S_SIZE-1:0]   w_beat_end;
  logic [LPARA_S_SIZE-1:0]   w_addr_inc;
  logic [LPARA_S_SIZE-1:0]   w_addr_nxt;
  logic [LPARA_S_SIZE-1:0]   reg_beat_addr;
  logic [PARA_AXI_LEN_W-1:0] reg_beat_cnt;

  // Attribute queue head: the oldest request, valid while the queue is not empty.
  assign {w_ent_burst, w_ent_size, w_ent_len, w_ent_addr} = w_ent_data;
  assign w_burst_type = axi_burst_type_def'(w_ent_burst);
  assign o_ent_valid  = ~w_ent_empty;
  assign w_ent_pop    = i_beat_nxt & o_beat_last;

  // More flag: another wide beat follows the current one, in this request or in a later one.
  assign o_ent_more = ~w_ent_empty & (~o_beat_last | (w_ent_cnt > LPARA_ENT_CNT_W'(1)));

  // Beat address: the start address for beat 0, the register for the other beats.
  assign w_beat_addr = (reg_beat_cnt == '0) ? w_ent_addr : reg_beat_addr;

  // Slot range: the slots of the first byte and of the last byte of the beat.
  assign w_size_mask  = ~(({LPARA_S_SIZE{1'b1}}) << w_ent_size);
  assign w_beat_end   = w_beat_addr | w_size_mask;
  assign o_slot_first = w_beat_addr[LPARA_S_SIZE-1:LPARA_M_SIZE];
  assign o_slot_last  = w_beat_end[LPARA_S_SIZE-1:LPARA_M_SIZE];
  assign o_beat_last  = (reg_beat_cnt == w_ent_len);

  // Next beat address: the byte after the beat. Only the bits inside the wide bus are kept, so the
  // carry out is dropped. In a WRAP burst the bits above the container mask do not change.
  assign w_wrap_mask = ($bits(w_wrap_mask)'(w_ent_len) << w_ent_size) | w_size_mask;
  assign w_addr_inc  = $bits(w_addr_inc)'(w_beat_end + 1'b1);

  // Next address selection by the burst type; a reserved type is treated as INCR.
  always_comb begin : p_com_addr_nxt
    w_addr_nxt = w_addr_inc;
    case (w_burst_type)
      ENUM_AXI_BURST_FIXED: w_addr_nxt = w_beat_addr;
      ENUM_AXI_BURST_WRAP:  w_addr_nxt = (w_beat_addr & ~w_wrap_mask) | (w_addr_inc & w_wrap_mask);
      default:              w_addr_nxt = w_addr_inc;
    endcase
  end

  // Address register: resetless, used only while the beat counter is not 0.
  always_ff @(posedge i_clk_axi) begin : p_ff_beat_addr
    if (i_beat_nxt)
      reg_beat_addr <= w_addr_nxt;
  end

  // Beat counter: returns to 0 after the last beat, when the entry leaves the queue.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_beat_cnt
    if (!i_rst_n_axi)
      reg_beat_cnt <= '0;
    else if (i_beat_nxt)
      reg_beat_cnt <= o_beat_last ? '0 : $bits(reg_beat_cnt)'(reg_beat_cnt + 1'b1);
  end

  // Attribute queue. Full is not needed: the parent counts the transactions.
  m_vlsit_sfifo_1clk #(
    .PARA_SFIFO_DEPTH  (PARA_DEPTH),
    .PARA_SFIFO_DATA_W (LPARA_ENT_W)
  ) u_attr_fifo (
    .i_clk_fifo   (i_clk_axi),
    .i_rst_n_fifo (i_rst_n_axi),
    .i_wr_en      (i_push),
    .i_wr_data    ({i_push_burst, i_push_size, i_push_len, i_push_addr}),
    .o_full       (),
    .i_rd_en      (w_ent_pop),
    .o_rd_data    (w_ent_data),
    .o_empty      (w_ent_empty),
    .o_count      (w_ent_cnt)
  );

endmodule
