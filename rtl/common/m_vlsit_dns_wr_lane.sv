/*
 * Project      : VLSIT AXI4 Downsizer RTL
 * Author       : Nguyen Quan and Claude Opus 5.6 (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-24
 * Description  : Write lane of the AXI downsizer (module specification M02): the state of the
 *                write transactions of one ID. It counts the transactions, splits them into
 *                narrow bursts, stores the length of each burst when the burst is first offered,
 *                counts the narrow beats, and merges the responses of all bursts of a
 *                transaction. The merge order is DECERR, SLVERR, OKAY, EXOKAY (DEC-012). The
 *                parent offers a request only when the lane is free or has the same ID.
 */
`timescale 1ns/1ps
module m_vlsit_dns_wr_lane #(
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
  // Parameter Description: width of the burst length field. Sets the longest burst.
  // Parameter values: 8 for AXI4 and 4 for AXI3; default is 8.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_LEN_W = 8,
  // Parameter Description: width of the lock field.
  // Parameter values: 1 for AXI4 and 2 for AXI3; default is 1.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_LOCK_W = 1,
  // Parameter Description: write transactions in flight, for each write ID lane.
  // Parameter values: a power of 2 of 2 or more; default is 4.
  // Parameter unit: count
  parameter logic [31:0] PARA_AXI_WR_OUTSTANDING_DEPTH = 4,
  // Parameter Description: narrow write bursts of one lane that wait for a response.
  // Parameter values: a power of 2 of 2 or more; default is 8.
  // Parameter unit: count
  parameter logic [31:0] PARA_AXI_WR_BURST_DEPTH = 8,
  // Parameter Description: width of the attributes that pass without interpretation.
  // Parameter values: 1 or more; default is 19.
  // Parameter unit: bit
  parameter logic [31:0] PARA_SIDE_W = 19,
  localparam logic [31:0] LPARA_S_SIZE = $clog2(PARA_AXI_S_DATA_W / 8),
  localparam logic [31:0] LPARA_SLOT_W = $clog2(PARA_AXI_S_DATA_W / PARA_AXI_M_DATA_W),
  localparam logic [31:0] LPARA_CNT_W = $clog2(PARA_AXI_WR_OUTSTANDING_DEPTH + 1),
  localparam logic [31:0] LPARA_LEN_CNT_W = $clog2(PARA_AXI_WR_BURST_DEPTH + 1)
) (
  // Clock and reset
  input  wire                        i_clk_axi,
  input  wire                        i_rst_n_axi,

  // Request
  input  wire                        i_req_valid,
  output logic                       o_req_ready,
  input  wire  [PARA_AXI_ID_W-1:0]   i_req_id,
  input  wire  [PARA_AXI_ADDR_W-1:0] i_req_addr,
  input  wire  [PARA_AXI_LEN_W-1:0]  i_req_len,
  input  wire  [2:0]                 i_req_size,
  input  wire  [1:0]                 i_req_burst,
  input  wire  [PARA_AXI_LOCK_W-1:0] i_req_lock,
  input  wire  [PARA_SIDE_W-1:0]     i_req_side,

  // Lane state
  output logic                       o_lane_busy,
  output logic [PARA_AXI_ID_W-1:0]   o_lane_id,

  // Slots of the next wide beat
  output logic                       o_ent_valid,
  output logic                       o_ent_more,
  output logic [LPARA_SLOT_W-1:0]    o_slot_first,
  output logic [LPARA_SLOT_W-1:0]    o_slot_last,
  input  wire                        i_beat_nxt,

  // Narrow beats
  output logic                       o_beat_ok,
  output logic                       o_beat_last,
  input  wire                        i_beat_fire,

  // Burst of the narrow side
  input  wire                        i_bst_open,
  input  wire                        i_bst_hidden,
  output logic                       o_bst_pend,
  output logic                       o_bst_valid,
  input  wire                        i_bst_ready,
  output logic [PARA_AXI_ADDR_W-1:0] o_bst_addr,
  output logic [PARA_AXI_LEN_W-1:0]  o_bst_len,
  output logic [2:0]                 o_bst_size,
  output logic [1:0]                 o_bst_burst,
  output logic [PARA_AXI_LOCK_W-1:0] o_bst_lock,
  output logic [PARA_SIDE_W-1:0]     o_bst_side,

  // Response
  input  wire                        i_resp_valid,
  input  wire  [1:0]                 i_resp_code,
  output logic                       o_resp_last,
  output logic [1:0]                 o_resp_code
);

  // AXI response codes (IHI 0022H.c A3.4.5).
  typedef enum logic [1:0] {
    ENUM_AXI_RESP_OKAY   = 2'b00,
    ENUM_AXI_RESP_EXOKAY = 2'b01,
    ENUM_AXI_RESP_SLVERR = 2'b10,
    ENUM_AXI_RESP_DECERR = 2'b11
  } axi_resp_type_def;

  // Internal signal declarations
  logic                      w_req_fire;
  logic                      w_split_ready;
  logic                      w_split_valid;
  logic                      w_split_last;
  logic                      w_txn_done;
  logic [LPARA_CNT_W-1:0]    w_txn_cnt_nxt;
  logic [LPARA_CNT_W-1:0]    reg_txn_cnt;
  logic                      reg_txn_busy;
  logic                      reg_txn_full;
  logic [PARA_AXI_ID_W-1:0]  reg_lane_id;
  logic                      w_len_push;
  logic                      w_len_full;
  logic                      w_len_empty;
  logic [LPARA_LEN_CNT_W-1:0] w_len_cnt;
  logic                      w_len_vis;
  logic [PARA_AXI_LEN_W-1:0] w_len_head;
  logic                      w_resp_full;
  logic                      w_resp_empty;
  logic                      w_resp_head;
  logic                      reg_pushed;
  logic                      reg_beat_busy;
  logic [PARA_AXI_LEN_W-1:0] reg_beat_rem;
  logic [PARA_AXI_LEN_W-1:0] w_beat_rem;
  axi_resp_type_def          w_resp_new;
  logic                      w_resp_hi;
  logic                      w_resp_lo;
  logic [1:0]                reg_resp_merged;

  // Lane control: a request is taken while the count is below the depth and the splitter is ready.
  // The count rises with a request and falls with the last response of a transaction.
  assign o_req_ready   = ~reg_txn_full & w_split_ready;
  assign w_req_fire    = i_req_valid & o_req_ready;
  assign w_txn_done    = i_resp_valid & o_resp_last;
  assign w_txn_cnt_nxt = $bits(w_txn_cnt_nxt)'(reg_txn_cnt + $bits(reg_txn_cnt)'(w_req_fire) -
                                               $bits(reg_txn_cnt)'(w_txn_done));

  // Lane state for the parent: busy flag and ID.
  assign o_lane_busy   = reg_txn_busy;
  assign o_lane_id     = reg_lane_id;

  // Transaction count and its flags: control state, reset to 0.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_txn_cnt
    if (!i_rst_n_axi) begin
      reg_txn_cnt  <= '0;
      reg_txn_busy <= 1'b0;
      reg_txn_full <= 1'b0;
    end else begin
      reg_txn_cnt  <= w_txn_cnt_nxt;
      reg_txn_busy <= (w_txn_cnt_nxt != '0);
      reg_txn_full <= (w_txn_cnt_nxt == $bits(w_txn_cnt_nxt)'(PARA_AXI_WR_OUTSTANDING_DEPTH));
    end
  end

  // Lane ID: resetless, used only while reg_txn_busy is 1.
  always_ff @(posedge i_clk_axi) begin : p_ff_lane_id
    if (w_req_fire)
      reg_lane_id <= i_req_id;
  end

  // Push control: the length and the last flag of a burst are stored once, in the cycle in which
  // the burst is first offered. A burst is pending while it is not offered and both queues have
  // room. The offer needs the permission of the parent. It is not withdrawn afterwards, because the
  // pushed flag holds it.
  assign o_bst_pend  = w_split_valid & ~reg_pushed & ~w_len_full & ~w_resp_full;
  assign w_len_push  = o_bst_pend & i_bst_open;
  assign o_bst_valid = w_len_push | (w_split_valid & reg_pushed);

  // Pushed flag: 1 while the offered burst is stored and not yet taken. Reset to 0.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_pushed
    if (!i_rst_n_axi)
      reg_pushed <= 1'b0;
    else
      reg_pushed <= o_bst_valid & ~i_bst_ready;
  end

  // Beat counter: beats of the current burst after this one. The head of the length queue is used
  // for the first beat of a burst and leaves the queue with that beat. The newest burst may still
  // wait behind another one in the AW slice. Its data waits until its AWVALID is visible.
  assign w_len_vis   = ~w_len_empty & ~(i_bst_hidden & (w_len_cnt == $bits(w_len_cnt)'(1)));
  assign o_beat_ok   = reg_beat_busy | w_len_vis;
  assign w_beat_rem  = reg_beat_busy ? reg_beat_rem : w_len_head;
  assign o_beat_last = (w_beat_rem == '0);

  // Burst flag: 1 between the first and the last beat of a burst. Reset to 0.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_beat_busy
    if (!i_rst_n_axi)
      reg_beat_busy <= 1'b0;
    else if (i_beat_fire)
      reg_beat_busy <= ~o_beat_last;
  end

  // Remaining beats: resetless, used only while reg_beat_busy is 1.
  always_ff @(posedge i_clk_axi) begin : p_ff_beat_rem
    if (i_beat_fire)
      reg_beat_rem <= $bits(reg_beat_rem)'(w_beat_rem - 1'b1);
  end

  // Response merge (DEC-012): bit 1 marks an error. With an error, bit 0 is 1 when one of the
  // codes is DECERR; without an error, bit 0 is 1 when both codes are EXOKAY.
  assign w_resp_new  = axi_resp_type_def'(i_resp_code);
  assign w_resp_hi   = reg_resp_merged[1] | i_resp_code[1];
  assign w_resp_lo   = w_resp_hi ? ((reg_resp_merged == ENUM_AXI_RESP_DECERR) |
                                    (w_resp_new == ENUM_AXI_RESP_DECERR))
                                 : (reg_resp_merged[0] & i_resp_code[0]);

  // Response output: last flag of the oldest burst and the merged code.
  assign o_resp_last = w_resp_head & ~w_resp_empty;
  assign o_resp_code = {w_resp_hi, w_resp_lo};

  // Merged response: starts from EXOKAY, the neutral value, for every transaction.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_resp_merged
    if (!i_rst_n_axi)
      reg_resp_merged <= ENUM_AXI_RESP_EXOKAY;
    else if (i_resp_valid)
      reg_resp_merged <= o_resp_last ? ENUM_AXI_RESP_EXOKAY : o_resp_code;
  end

  // Splitter: makes the narrow bursts of each request.
  m_vlsit_dns_burst_split #(
    .PARA_AXI_M_DATA_W (PARA_AXI_M_DATA_W),
    .PARA_AXI_ADDR_W   (PARA_AXI_ADDR_W),
    .PARA_AXI_LEN_W    (PARA_AXI_LEN_W),
    .PARA_AXI_LOCK_W   (PARA_AXI_LOCK_W),
    .PARA_SIDE_W       (PARA_SIDE_W)
  ) u_split (
    .i_clk_axi   (i_clk_axi),
    .i_rst_n_axi (i_rst_n_axi),
    .i_req_valid (w_req_fire),
    .o_req_ready (w_split_ready),
    .i_req_addr  (i_req_addr),
    .i_req_len   (i_req_len),
    .i_req_size  (i_req_size),
    .i_req_burst (i_req_burst),
    .i_req_lock  (i_req_lock),
    .i_req_side  (i_req_side),
    .o_bst_valid (w_split_valid),
    .i_bst_ready (i_bst_ready & o_bst_valid),
    .o_bst_addr  (o_bst_addr),
    .o_bst_len   (o_bst_len),
    .o_bst_size  (o_bst_size),
    .o_bst_burst (o_bst_burst),
    .o_bst_lock  (o_bst_lock),
    .o_bst_side  (o_bst_side),
    .o_bst_last  (w_split_last)
  );

  // Beat address: gives the slots of each wide beat, in the order of the requests.
  m_vlsit_dns_beat_addr #(
    .PARA_AXI_S_DATA_W (PARA_AXI_S_DATA_W),
    .PARA_AXI_M_DATA_W (PARA_AXI_M_DATA_W),
    .PARA_AXI_LEN_W    (PARA_AXI_LEN_W),
    .PARA_DEPTH        (PARA_AXI_WR_OUTSTANDING_DEPTH)
  ) u_beat (
    .i_clk_axi    (i_clk_axi),
    .i_rst_n_axi  (i_rst_n_axi),
    .i_push       (w_req_fire),
    .i_push_addr  (i_req_addr[LPARA_S_SIZE-1:0]),
    .i_push_len   (i_req_len),
    .i_push_size  (i_req_size),
    .i_push_burst (i_req_burst),
    .o_ent_valid  (o_ent_valid),
    .o_ent_more   (o_ent_more),
    .i_beat_nxt   (i_beat_nxt),
    .o_slot_first (o_slot_first),
    .o_slot_last  (o_slot_last),
    .o_beat_last  ()
  );

  // Length queue: beats, minus 1, of the bursts whose data have not started.
  m_vlsit_sfifo_1clk #(
    .PARA_SFIFO_DEPTH  (PARA_AXI_WR_BURST_DEPTH),
    .PARA_SFIFO_DATA_W (PARA_AXI_LEN_W)
  ) u_len_fifo (
    .i_clk_fifo   (i_clk_axi),
    .i_rst_n_fifo (i_rst_n_axi),
    .i_wr_en      (w_len_push),
    .i_wr_data    (o_bst_len),
    .o_full       (w_len_full),
    .i_rd_en      (i_beat_fire & ~reg_beat_busy),
    .o_rd_data    (w_len_head),
    .o_empty      (w_len_empty),
    .o_count      (w_len_cnt)
  );

  // Response queue: marks the last burst of a transaction for each burst without a response.
  m_vlsit_sfifo_1clk #(
    .PARA_SFIFO_DEPTH  (PARA_AXI_WR_BURST_DEPTH),
    .PARA_SFIFO_DATA_W (1)
  ) u_resp_fifo (
    .i_clk_fifo   (i_clk_axi),
    .i_rst_n_fifo (i_rst_n_axi),
    .i_wr_en      (w_len_push),
    .i_wr_data    (w_split_last),
    .o_full       (w_resp_full),
    .i_rd_en      (i_resp_valid),
    .o_rd_data    (w_resp_head),
    .o_empty      (w_resp_empty),
    .o_count      ()
  );

endmodule
