/*
 * Project      : VLSIT AXI4 Downsizer RTL
 * Author       : Nguyen Quan and Claude Opus 5.6 (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-24
 * Description  : Write path of the AXI downsizer (module specification M01): AW stage, W stages,
 *                AW select, B routing, the write lanes and the slices of the AW, W and B
 *                channels. AXI4 (PARA_AXI3_EN = 0) has one lane, and a request with another ID
 *                waits (DEC-005). AXI3 (PARA_AXI3_EN = 1) has one lane for each interleaved
 *                stream, a second W stage that finds the lane of the WID. With two or more lanes,
 *                each lane stores its narrow beats, and a burst opens only when all its beats are
 *                stored; the bursts are then sent one after the other, so a subordinate that
 *                waits for the complete burst before AWREADY cannot stop the write path (DEC-018,
 *                BUG-004). With one lane, a burst opens for the beat in the W stage (DEC-008).
 *                The subordinate side WLAST is not used: the end of a burst comes from the
 *                counters (REQ-FUNC-017, DEC-009). Payload registers have no reset and are used
 *                only while their valid flag is 1.
 */
`timescale 1ns/1ps
module m_vlsit_dns_wr_path #(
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
  // Parameter Description: selects the AXI3 write path with interleaving (1) or AXI4 (0).
  // Parameter values: 0 or 1; default is 0. With 0, PARA_LANE_NUM must be 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_AXI3_EN = 0,
  // Parameter Description: number of write lanes, one for each write ID in flight.
  // Parameter values: 1 for AXI4, 1 to 8 for AXI3; default is 1.
  // Parameter unit: count
  parameter logic [31:0] PARA_LANE_NUM = 1,
  // Parameter Description: write transactions in flight, for each write ID lane.
  // Parameter values: a power of 2 of 2 or more; default is 4.
  // Parameter unit: count
  parameter logic [31:0] PARA_AXI_WR_OUTSTANDING_DEPTH = 4,
  // Parameter Description: narrow write bursts of one lane that wait for a response.
  // Parameter values: a power of 2 of 2 or more; default is 8.
  // Parameter unit: count
  parameter logic [31:0] PARA_AXI_WR_BURST_DEPTH = 8,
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
  localparam logic [31:0] LPARA_RATIO = PARA_AXI_S_DATA_W / PARA_AXI_M_DATA_W,
  localparam logic [31:0] LPARA_SLOT_W = $clog2(LPARA_RATIO),
  localparam logic [31:0] LPARA_S_STRB_W = PARA_AXI_S_DATA_W / 8,
  localparam logic [31:0] LPARA_RESP_W = 2,
  localparam logic [31:0] LPARA_M_STRB_W = PARA_AXI_M_DATA_W / 8,
  localparam logic [31:0] LPARA_PASS_W = 15,
  localparam logic [31:0] LPARA_SIDE_W = PARA_AXI_ID_W + LPARA_PASS_W,
  localparam logic [31:0] LPARA_ATTR_W = PARA_AXI_ADDR_W + PARA_AXI_LEN_W + PARA_AXI_LOCK_W + 5,
  localparam logic [31:0] LPARA_AW_W = LPARA_ATTR_W + LPARA_SIDE_W,
  localparam logic [31:0] LPARA_W_W = PARA_AXI_ID_W + PARA_AXI_M_DATA_W + LPARA_M_STRB_W + 1,
  localparam logic [31:0] LPARA_BUF_DEPTH = 32'd1 << PARA_AXI_LEN_W,
  localparam logic [31:0] LPARA_BUF_W = PARA_AXI_M_DATA_W + LPARA_M_STRB_W,
  localparam logic [31:0] LPARA_LEN_LSB = PARA_AXI_LOCK_W + 5,
  localparam logic [31:0] LPARA_B_W = PARA_AXI_ID_W + LPARA_RESP_W
) (
  // Clock and reset
  input  wire                            i_clk_axi,
  input  wire                            i_rst_n_axi,

  // Run flag of the top
  input  wire                            i_run,

  // Subordinate side, write address channel
  input  wire  [PARA_AXI_ID_W-1:0]       i_axi_awid,
  input  wire  [PARA_AXI_ADDR_W-1:0]     i_axi_awaddr,
  input  wire  [PARA_AXI_LEN_W-1:0]      i_axi_awlen,
  input  wire  [2:0]                     i_axi_awsize,
  input  wire  [1:0]                     i_axi_awburst,
  input  wire  [PARA_AXI_LOCK_W-1:0]     i_axi_awlock,
  input  wire  [3:0]                     i_axi_awcache,
  input  wire  [2:0]                     i_axi_awprot,
  input  wire  [3:0]                     i_axi_awqos,
  input  wire  [3:0]                     i_axi_awregion,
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

  // Manager side, write address channel
  output logic [PARA_AXI_ID_W-1:0]       o_axi_awid,
  output logic [PARA_AXI_ADDR_W-1:0]     o_axi_awaddr,
  output logic [PARA_AXI_LEN_W-1:0]      o_axi_awlen,
  output logic [2:0]                     o_axi_awsize,
  output logic [1:0]                     o_axi_awburst,
  output logic [PARA_AXI_LOCK_W-1:0]     o_axi_awlock,
  output logic [3:0]                     o_axi_awcache,
  output logic [2:0]                     o_axi_awprot,
  output logic [3:0]                     o_axi_awqos,
  output logic [3:0]                     o_axi_awregion,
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
  output logic                           o_axi_bready
);

  // Internal signal declarations: AW stage
  logic                       w_aw_load;
  logic                       w_aw_go;
  logic [PARA_LANE_NUM-1:0]   w_aw_lane;
  logic                       reg_aw_valid;
  logic [PARA_AXI_ID_W-1:0]   reg_aw_id;
  logic [PARA_AXI_ADDR_W-1:0] reg_aw_addr;
  logic [PARA_AXI_LEN_W-1:0]  reg_aw_len;
  logic [2:0]                 reg_aw_size;
  logic [1:0]                 reg_aw_burst;
  logic [PARA_AXI_LOCK_W-1:0] reg_aw_lock;
  logic [LPARA_PASS_W-1:0]    reg_aw_attr;

  // Internal signal declarations: lanes
  logic [PARA_LANE_NUM-1:0]   w_lane_ready;
  logic [PARA_LANE_NUM-1:0]   w_lane_busy;
  logic [PARA_AXI_ID_W-1:0]   w_lane_id [PARA_LANE_NUM-1:0];
  logic [PARA_LANE_NUM-1:0]   w_lane_ent;
  logic [PARA_LANE_NUM-1:0]   w_lane_more;
  logic [LPARA_SLOT_W-1:0]    w_lane_first [PARA_LANE_NUM-1:0];
  logic [LPARA_SLOT_W-1:0]    w_lane_last [PARA_LANE_NUM-1:0];
  logic [PARA_LANE_NUM-1:0]   w_lane_beat_ok;
  logic [PARA_LANE_NUM-1:0]   w_lane_beat_last;
  logic [PARA_LANE_NUM-1:0]   w_lane_open;
  logic                       w_aw_hidden;
  logic [PARA_LANE_NUM-1:0]   w_lane_pend;
  logic [PARA_LANE_NUM-1:0]   w_lane_fire;
  logic [PARA_LANE_NUM-1:0]   w_lane_bst_valid;
  logic [LPARA_AW_W-1:0]      w_lane_bst [PARA_LANE_NUM-1:0];
  logic [PARA_LANE_NUM-1:0]   w_lane_resp;
  logic [PARA_LANE_NUM-1:0]   w_lane_resp_last;
  logic [1:0]                 w_lane_resp_code [PARA_LANE_NUM-1:0];

  // Internal signal declarations: W stage
  logic                           w_ws_load;
  logic [PARA_LANE_NUM-1:0]       w_ws_lane;
  logic [PARA_AXI_S_DATA_W-1:0]   w_ws_data;
  logic [LPARA_S_STRB_W-1:0] w_ws_strb;
  logic [LPARA_SLOT_W-1:0]        w_ws_first;
  logic [LPARA_SLOT_W-1:0]        w_ws_last;
  logic                           w_ws_done;
  logic                           w_ws_free;
  logic                           reg_ws_valid;
  logic [PARA_AXI_S_DATA_W-1:0]   reg_ws_data;
  logic [LPARA_S_STRB_W-1:0] reg_ws_strb;
  logic [LPARA_RATIO-1:0]         reg_ws_slot;
  logic [LPARA_SLOT_W-1:0]        reg_ws_slot_idx;
  logic [LPARA_SLOT_W-1:0]        reg_ws_slot_last;
  logic [PARA_AXI_M_DATA_W-1:0]   w_ser_data;
  logic [LPARA_M_STRB_W-1:0]      w_ser_strb;
  logic                           w_ser_fire;

  // Internal signal declarations: slice inputs
  logic                         w_up_awvalid;
  logic                         w_up_awready;
  logic [LPARA_AW_W-1:0]        w_up_aw;
  logic                         w_up_wvalid;
  logic                         w_up_wready;
  logic [PARA_AXI_M_DATA_W-1:0] w_up_wdata;
  logic [LPARA_M_STRB_W-1:0]    w_up_wstrb;
  logic [PARA_AXI_ID_W-1:0]     w_up_wid;
  logic                         w_up_wlast;
  logic                         w_up_wfire;
  logic                         w_up_bvalid;
  logic [1:0]                   w_up_bresp;
  logic                         w_b_fire;
  logic [PARA_LANE_NUM-1:0]     w_b_lane;

  // AW stage handshake: a request enters when the stage is empty or gives its request to a lane.
  assign o_axi_awready = i_run & (~reg_aw_valid | w_aw_go);
  assign w_aw_load     = i_axi_awvalid & o_axi_awready;
  assign w_aw_go       = |(w_aw_lane & w_lane_ready);

  // AW stage valid flag: control state, reset to 0.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_aw_valid
    if (!i_rst_n_axi)
      reg_aw_valid <= 1'b0;
    else
      reg_aw_valid <= w_aw_load | (reg_aw_valid & ~w_aw_go);
  end

  // AW stage payload: resetless, used only while reg_aw_valid is 1.
  always_ff @(posedge i_clk_axi) begin : p_ff_aw_data
    if (w_aw_load) begin
      reg_aw_id    <= i_axi_awid;
      reg_aw_addr  <= i_axi_awaddr;
      reg_aw_len   <= i_axi_awlen;
      reg_aw_size  <= i_axi_awsize;
      reg_aw_burst <= i_axi_awburst;
      reg_aw_lock  <= i_axi_awlock;
      reg_aw_attr  <= {i_axi_awcache, i_axi_awprot, i_axi_awqos, i_axi_awregion};
    end
  end

  if (PARA_AXI3_EN != 0) begin : gen_axi3
    // Internal signal declarations of the AXI3 write path
    logic                           reg_aw_cmp_valid;
    logic [PARA_LANE_NUM-1:0]       reg_aw_hit;
    logic [PARA_LANE_NUM-1:0]       w_aw_hit;
    logic [PARA_LANE_NUM-1:0]       w_aw_idle;
    logic                           w_wa_load;
    logic                           w_wa_move;
    logic                           w_wa_pend;
    logic [PARA_LANE_NUM-1:0]       w_wa_lane;
    logic                           reg_wa_valid;
    logic [PARA_AXI_ID_W-1:0]       reg_wa_id;
    logic [PARA_AXI_S_DATA_W-1:0]   reg_wa_data;
    logic [LPARA_S_STRB_W-1:0] reg_wa_strb;
    logic                           w_aw_empty;
    logic                           reg_open_valid;

    // Lane compare: one bit for each lane that holds the AWID or the WID. At most one bit is 1,
    // because two busy lanes never have the same ID.
    for (genvar gen_idx = 0; gen_idx < PARA_LANE_NUM; gen_idx++) begin : gen_cmp
      // Compare of this lane: stored AWID, WID of the waiting beat, and BID.
      assign w_aw_hit[gen_idx]  = w_lane_busy[gen_idx] & (w_lane_id[gen_idx] == reg_aw_id);
      assign w_wa_lane[gen_idx] = w_lane_ent[gen_idx] & (w_lane_id[gen_idx] == reg_wa_id);
      assign w_b_lane[gen_idx]  = w_lane_busy[gen_idx] & (w_lane_id[gen_idx] == i_axi_bid);
    end

    // Lane choice of the AW stage: the lane with the same ID, else the first free lane. The
    // compare result is stored first. It stays correct while the request waits: a lane that
    // becomes free meanwhile cannot be taken by another request.
    assign w_aw_idle = ~w_lane_busy & ($bits(w_aw_idle)'(w_lane_busy + 1'b1));
    assign w_aw_lane = {PARA_LANE_NUM{reg_aw_valid & reg_aw_cmp_valid}} &
                       ((reg_aw_hit != '0) ? reg_aw_hit : w_aw_idle);

    // Compare valid flag: 1 from the second cycle of a request in the AW stage. Reset to 0.
    always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_aw_cmp_valid
      if (!i_rst_n_axi)
        reg_aw_cmp_valid <= 1'b0;
      else
        reg_aw_cmp_valid <= reg_aw_valid & ~w_aw_go;
    end

    // Compare result: taken in the first cycle of the request. Resetless, used only while
    // reg_aw_cmp_valid is 1.
    always_ff @(posedge i_clk_axi) begin : p_ff_aw_hit
      if (!reg_aw_cmp_valid)
        reg_aw_hit <= w_aw_hit;
    end

    // W input stage: holds one beat until its lane is found and the W stage is free. A beat is
    // accepted only while a lane has wide beats to take (REQ-FUNC-014). The beat that moves out in
    // this cycle still counts as pending in its lane, so this lane must have another beat.
    assign w_wa_pend    = |((w_lane_ent & ~w_wa_lane) | w_lane_more);
    assign w_wa_move    = reg_wa_valid & (|w_wa_lane) & w_ws_free;
    assign o_axi_wready = i_run & (reg_wa_valid ? (w_wa_move & w_wa_pend) : (|w_lane_ent));
    assign w_wa_load    = i_axi_wvalid & o_axi_wready;

    // W input stage valid flag: control state, reset to 0.
    always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_wa_valid
      if (!i_rst_n_axi)
        reg_wa_valid <= 1'b0;
      else
        reg_wa_valid <= w_wa_load | (reg_wa_valid & ~w_wa_move);
    end

    // W input stage payload: resetless, used only while reg_wa_valid is 1.
    always_ff @(posedge i_clk_axi) begin : p_ff_wa_data
      if (w_wa_load) begin
        reg_wa_id   <= i_axi_wid;
        reg_wa_data <= i_axi_wdata;
        reg_wa_strb <= i_axi_wstrb;
      end
    end

    // Input of the W stage: the beat of the W input stage.
    assign w_ws_load = w_wa_move;
    assign w_ws_lane = w_wa_lane;
    assign w_ws_data = reg_wa_data;
    assign w_ws_strb = reg_wa_strb;

    // Empty AW output: with the slice, its output register is empty; without it, there is no
    // storage.
    if (PARA_AXI_AW_SLICE_EN != 0) begin : gen_aw_empty
      // The output register of the slice tells whether a burst is waiting.
      assign w_aw_empty = ~o_axi_awvalid;
    end else begin : gen_aw_wire
      // Wires hold nothing.
      assign w_aw_empty = 1'b1;
    end

    if (PARA_LANE_NUM > 1) begin : gen_store
      // Internal signal declarations of the lane buffers. One buffer holds the longest burst.
      logic [PARA_LANE_NUM-1:0] reg_ws_lane;
      logic [PARA_LANE_NUM-1:0] w_buf_full;
      logic [PARA_LANE_NUM-1:0] w_buf_empty;
      logic [LPARA_BUF_W-1:0]   w_buf_data [PARA_LANE_NUM-1:0];
      logic [PARA_LANE_NUM-1:0] w_buf_push;
      logic [PARA_LANE_NUM-1:0] w_ws_nxt;
      logic [PARA_LANE_NUM-1:0] reg_bst_full;
      logic [PARA_LANE_NUM-1:0] w_bst_high;
      logic [PARA_LANE_NUM-1:0] w_bst_from;
      logic [PARA_LANE_NUM-1:0] w_bst_pick;
      logic [PARA_LANE_NUM-1:0] reg_rr_mask;

      // Lane of the W stage (one-hot): resetless, used only while reg_ws_valid is 1.
      always_ff @(posedge i_clk_axi) begin : p_ff_ws_lane
        if (w_ws_load)
          reg_ws_lane <= w_ws_lane;
      end

      // Lane buffers: the W stage writes each narrow beat into the buffer of its lane, also while
      // no burst of the lane is open. So a beat never blocks the beats of another ID behind it.
      for (genvar gen_idx = 0; gen_idx < PARA_LANE_NUM; gen_idx++) begin : gen_buf
        // Stored beats, stored beats after this cycle, and length of the burst that waits
        logic [PARA_AXI_LEN_W:0]   w_buf_cnt;
        logic [PARA_AXI_LEN_W:0]   w_buf_cnt_nxt;
        logic [PARA_AXI_LEN_W-1:0] w_bst_len;

        // Push of this lane, and the count for the next cycle.
        assign w_buf_push[gen_idx] = w_ser_fire & reg_ws_lane[gen_idx];
        assign w_buf_cnt_nxt = $bits(w_buf_cnt_nxt)'(w_buf_cnt + $bits(w_buf_cnt)'(w_buf_push[gen_idx]) -
                                                     $bits(w_buf_cnt)'(w_lane_fire[gen_idx]));

        // AWLEN field of the burst that the lane wants to send.
        assign w_bst_len = w_lane_bst[gen_idx][LPARA_LEN_LSB +: PARA_AXI_LEN_W];

        // W stage in the next cycle: 1 when it will hold a beat of this lane.
        assign w_ws_nxt[gen_idx] = (reg_wa_valid & w_wa_lane[gen_idx] & w_ws_free) |
                                   (reg_ws_valid & ~w_ws_done & reg_ws_lane[gen_idx]);

        // Complete burst flag: 1 when a burst waits and all its beats are in the buffer, or only
        // the last one is still in the W stage. That beat needs nothing but room in this buffer,
        // so the burst never waits for the S side. The flag is a register to keep the path to the
        // AW channel short. While a burst of this lane is being sent, its remaining beats are
        // also counted, but then no lane can open a burst. Reset to 0.
        always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_bst_full
          if (!i_rst_n_axi)
            reg_bst_full[gen_idx] <= 1'b0;
          else
            reg_bst_full[gen_idx] <= w_lane_pend[gen_idx] &
                                     ((w_buf_cnt_nxt > {1'b0, w_bst_len}) |
                                      ((w_buf_cnt_nxt == {1'b0, w_bst_len}) & w_ws_nxt[gen_idx]));
        end

        m_vlsit_sfifo_1clk #(
          .PARA_SFIFO_DEPTH  (LPARA_BUF_DEPTH),
          .PARA_SFIFO_DATA_W (LPARA_BUF_W)
        ) u_buf_fifo (
          .i_clk_fifo   (i_clk_axi),
          .i_rst_n_fifo (i_rst_n_axi),
          .i_wr_en      (w_buf_push[gen_idx]),
          .i_wr_data    ({w_ser_data, w_ser_strb}),
          .o_full       (w_buf_full[gen_idx]),
          .i_rd_en      (w_lane_fire[gen_idx]),
          .o_rd_data    (w_buf_data[gen_idx]),
          .o_empty      (w_buf_empty[gen_idx]),
          .o_count      (w_buf_cnt)
        );
      end

      // AW select, round robin: the first lane with a complete burst above the lane that was
      // served last, else the first one from lane 0 (one-hot, lowest bit of the candidates).
      assign w_bst_high = reg_bst_full & reg_rr_mask;
      assign w_bst_from = (w_bst_high != '0) ? w_bst_high : reg_bst_full;
      assign w_bst_pick = w_bst_from & $bits(w_bst_pick)'(~w_bst_from + 1'b1);

      // AW select, permission: the AW channel is free and no burst is being sent on the W channel.
      assign w_lane_open = w_bst_pick &
                           {PARA_LANE_NUM{w_aw_empty & ~reg_open_valid & ~(|w_lane_beat_ok)}};

      // Round-robin mask: 1 for the lanes above the lane that opened the last burst. Reset to 0.
      always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_rr_mask
        if (!i_rst_n_axi)
          reg_rr_mask <= '0;
        else if (w_lane_open != '0)
          reg_rr_mask <= ~(w_lane_open | $bits(reg_rr_mask)'(w_lane_open - 1'b1));
      end

      // W stage: a slot leaves when the buffer of its lane has room. The W slice gets the beats of
      // the only open burst.
      assign w_ser_fire  = reg_ws_valid & ~(|(reg_ws_lane & w_buf_full));
      assign w_up_wvalid = |(w_lane_beat_ok & ~w_buf_empty);
      assign w_lane_fire = w_lane_beat_ok & {PARA_LANE_NUM{w_up_wfire}};
      assign w_up_wlast  = |(w_lane_beat_ok & w_lane_beat_last);

      // W payload select: AND-OR with the one-hot lane of the open burst.
      always_comb begin : p_com_buf_mux
        w_up_wdata = '0;
        w_up_wstrb = '0;
        w_up_wid   = '0;
        for (int idx = 0; idx < PARA_LANE_NUM; idx++) begin
          w_up_wdata = w_up_wdata | (w_buf_data[idx][LPARA_M_STRB_W +: PARA_AXI_M_DATA_W] &
                                     {PARA_AXI_M_DATA_W{w_lane_beat_ok[idx]}});
          w_up_wstrb = w_up_wstrb | (w_buf_data[idx][0 +: LPARA_M_STRB_W] &
                                     {LPARA_M_STRB_W{w_lane_beat_ok[idx]}});
          w_up_wid   = w_up_wid | (w_lane_id[idx] & {PARA_AXI_ID_W{w_lane_beat_ok[idx]}});
        end
      end
    end else begin : gen_direct
      // One lane: no beat of another ID can be between the beats of a burst, so nothing is stored.
      // A burst opens when its first beat is in the W stage and the AW channel is free.
      assign w_lane_open[0] = w_lane_pend[0] & reg_ws_valid & w_aw_empty & ~reg_open_valid &
                              ~w_lane_beat_ok[0];

      // W stage: a slot leaves directly to the W slice when the lane has an open burst.
      assign w_up_wvalid    = reg_ws_valid & w_lane_beat_ok[0];
      assign w_ser_fire     = w_up_wfire;
      assign w_lane_fire[0] = w_up_wfire;
      assign w_up_wdata     = w_ser_data;
      assign w_up_wstrb     = w_ser_strb;
      assign w_up_wid       = w_lane_id[0];
      assign w_up_wlast     = w_lane_beat_last[0];
    end

    // A burst opens only into an empty AW output, so it is visible in the next cycle.
    assign w_aw_hidden = 1'b0;

    // Open flag: 1 while an offered burst waits for the AW channel. Reset to 0.
    always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_open_valid
      if (!i_rst_n_axi)
        reg_open_valid <= 1'b0;
      else
        reg_open_valid <= w_up_awvalid & ~w_up_awready;
    end
  end else begin : gen_axi4
    // Internal signal declarations of the AXI4 write path
    logic [PARA_AXI_ID_W-1:0] reg_ws_id;

    // AW stage, ID rule (DEC-005): the request goes to the only lane when no write is in flight or
    // the ID is the same. The lane itself checks the depth.
    assign w_aw_lane[0] = reg_aw_valid & (~w_lane_busy[0] | (w_lane_id[0] == reg_aw_id));

    // W channel: a beat goes directly into the W stage. It is accepted only while the lane has
    // wide beats to take (REQ-FUNC-014). The WID input is tied by the AXI4 top.
    assign o_axi_wready = i_run & w_lane_ent[0] & w_ws_free;
    assign w_ws_load    = i_axi_wvalid & o_axi_wready;
    assign w_ws_lane[0] = 1'b1;
    assign w_ws_data    = i_axi_wdata;
    assign w_ws_strb    = i_axi_wstrb;

    // AW select, permission: with the slice, a burst opens when the slice takes it. While the slice
    // is not ready, the newest burst waits in its skid register and is not visible on the M side
    // (REQ-FUNC-015). Without the slice, every offered burst is visible at once.
    if (PARA_AXI_AW_SLICE_EN != 0) begin : gen_aw_open
      // The ready output of the slice is a register.
      assign w_lane_open[0] = w_lane_pend[0] & w_up_awready;
      assign w_aw_hidden    = ~w_up_awready;
    end else begin : gen_aw_wire
      // Wires hide nothing.
      assign w_lane_open[0] = w_lane_pend[0];
      assign w_aw_hidden    = 1'b0;
    end

    // The only lane gets every response.
    assign w_b_lane[0]    = 1'b1;

    // W stage: a slot leaves directly to the W slice when the lane has an open burst.
    assign w_up_wvalid    = reg_ws_valid & w_lane_beat_ok[0];
    assign w_ser_fire     = w_up_wfire;
    assign w_lane_fire[0] = w_up_wfire;
    assign w_up_wdata     = w_ser_data;
    assign w_up_wstrb     = w_ser_strb;
    assign w_up_wid       = reg_ws_id;
    assign w_up_wlast     = w_lane_beat_last[0];

    // WID of the W stage: resetless, used only while reg_ws_valid is 1.
    always_ff @(posedge i_clk_axi) begin : p_ff_ws_id
      if (w_ws_load)
        reg_ws_id <= i_axi_wid;
    end
  end

  // W stage, slots of the new beat: taken from the lane of the beat (one-hot select).
  always_comb begin : p_com_ws_slot
    w_ws_first = '0;
    w_ws_last  = '0;
    for (int idx = 0; idx < PARA_LANE_NUM; idx++) begin
      w_ws_first = w_ws_first | (w_lane_first[idx] & {LPARA_SLOT_W{w_ws_lane[idx]}});
      w_ws_last  = w_ws_last | (w_lane_last[idx] & {LPARA_SLOT_W{w_ws_lane[idx]}});
    end
  end

  // W stage, serialisation: one slot leaves with each serializer transfer. The stage is free when
  // it is empty or its last slot leaves.
  assign w_up_wfire  = w_up_wvalid & w_up_wready;
  assign w_ws_done   = w_ser_fire & (reg_ws_slot_idx == reg_ws_slot_last);
  assign w_ws_free   = ~reg_ws_valid | w_ws_done;

  // W stage valid flag: control state, reset to 0.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_ws_valid
    if (!i_rst_n_axi)
      reg_ws_valid <= 1'b0;
    else
      reg_ws_valid <= w_ws_load | (reg_ws_valid & ~w_ws_done);
  end

  // W stage payload: resetless, used only while reg_ws_valid is 1.
  always_ff @(posedge i_clk_axi) begin : p_ff_ws_data
    if (w_ws_load) begin
      reg_ws_data      <= w_ws_data;
      reg_ws_strb      <= w_ws_strb;
      reg_ws_slot_last <= w_ws_last;
    end
  end

  // Current slot: one-hot for the data select and binary for the last-slot compare. Loaded with
  // the first slot, then moved up by one for each narrow beat. Resetless like the payload.
  always_ff @(posedge i_clk_axi) begin : p_ff_ws_slot
    if (w_ws_load) begin
      reg_ws_slot     <= {{(LPARA_RATIO-1){1'b0}}, 1'b1} << w_ws_first;
      reg_ws_slot_idx <= w_ws_first;
    end else if (w_ser_fire) begin
      reg_ws_slot     <= reg_ws_slot << 1;
      reg_ws_slot_idx <= $bits(reg_ws_slot_idx)'(reg_ws_slot_idx + 1'b1);
    end
  end

  // Slot select: data and strobes of the current slot (AND-OR with the one-hot slot).
  always_comb begin : p_com_slot_mux
    w_ser_data = '0;
    w_ser_strb = '0;
    for (int idx = 0; idx < LPARA_RATIO; idx++) begin
      w_ser_data = w_ser_data | (reg_ws_data[idx*PARA_AXI_M_DATA_W +: PARA_AXI_M_DATA_W] &
                                 {PARA_AXI_M_DATA_W{reg_ws_slot[idx]}});
      w_ser_strb = w_ser_strb | (reg_ws_strb[idx*LPARA_M_STRB_W +: LPARA_M_STRB_W] &
                                 {LPARA_M_STRB_W{reg_ws_slot[idx]}});
    end
  end

  // AW select: at most one lane offers a burst, so the payload is an AND-OR of all lanes.
  assign w_up_awvalid = |w_lane_bst_valid;

  // AW payload select: AND-OR with the one-hot valid flags of the lanes.
  always_comb begin : p_com_aw_sel
    w_up_aw = '0;
    for (int idx = 0; idx < PARA_LANE_NUM; idx++)
      w_up_aw = w_up_aw | (w_lane_bst[idx] & {LPARA_AW_W{w_lane_bst_valid[idx]}});
  end

  // B routing: the response goes to the lane of its ID. Only the last response of a transaction
  // goes on to the subordinate side, with the merged code of the lane.
  assign w_b_fire    = i_axi_bvalid & o_axi_bready;
  assign w_lane_resp = {PARA_LANE_NUM{w_b_fire}} & w_b_lane;
  assign w_up_bvalid = i_axi_bvalid & (|(w_b_lane & w_lane_resp_last));

  // B code select: AND-OR with the one-hot lane of the response.
  always_comb begin : p_com_b_code
    w_up_bresp = '0;
    for (int idx = 0; idx < PARA_LANE_NUM; idx++)
      w_up_bresp = w_up_bresp | (w_lane_resp_code[idx] & {LPARA_RESP_W{w_b_lane[idx]}});
  end

  // Write lanes: one for each write ID in flight.
  for (genvar gen_idx = 0; gen_idx < PARA_LANE_NUM; gen_idx++) begin : gen_lane
    // Fields of the burst of this lane
    logic [PARA_AXI_ADDR_W-1:0] w_bst_addr;
    logic [PARA_AXI_LEN_W-1:0]  w_bst_len;
    logic [2:0]                 w_bst_size;
    logic [1:0]                 w_bst_burst;
    logic [PARA_AXI_LOCK_W-1:0] w_bst_lock;
    logic [LPARA_SIDE_W-1:0]    w_bst_side;

    // Payload of the AW slice: the converted attributes and the unchanged ones.
    assign w_lane_bst[gen_idx] = {w_bst_side, w_bst_addr, w_bst_len, w_bst_size, w_bst_burst,
                                  w_bst_lock};

    // Lane: splitter, slots, beat counter and response merge of one ID.
    m_vlsit_dns_wr_lane #(
      .PARA_AXI_S_DATA_W             (PARA_AXI_S_DATA_W),
      .PARA_AXI_M_DATA_W             (PARA_AXI_M_DATA_W),
      .PARA_AXI_ADDR_W               (PARA_AXI_ADDR_W),
      .PARA_AXI_ID_W                 (PARA_AXI_ID_W),
      .PARA_AXI_LEN_W                (PARA_AXI_LEN_W),
      .PARA_AXI_LOCK_W               (PARA_AXI_LOCK_W),
      .PARA_AXI_WR_OUTSTANDING_DEPTH (PARA_AXI_WR_OUTSTANDING_DEPTH),
      .PARA_AXI_WR_BURST_DEPTH       (PARA_AXI_WR_BURST_DEPTH),
      .PARA_SIDE_W                   (LPARA_SIDE_W)
    ) u_lane (
      .i_clk_axi    (i_clk_axi),
      .i_rst_n_axi  (i_rst_n_axi),
      .i_req_valid  (w_aw_lane[gen_idx]),
      .o_req_ready  (w_lane_ready[gen_idx]),
      .i_req_id     (reg_aw_id),
      .i_req_addr   (reg_aw_addr),
      .i_req_len    (reg_aw_len),
      .i_req_size   (reg_aw_size),
      .i_req_burst  (reg_aw_burst),
      .i_req_lock   (reg_aw_lock),
      .i_req_side   ({reg_aw_id, reg_aw_attr}),
      .o_lane_busy  (w_lane_busy[gen_idx]),
      .o_lane_id    (w_lane_id[gen_idx]),
      .o_ent_valid  (w_lane_ent[gen_idx]),
      .o_ent_more   (w_lane_more[gen_idx]),
      .o_slot_first (w_lane_first[gen_idx]),
      .o_slot_last  (w_lane_last[gen_idx]),
      .i_beat_nxt   (w_ws_load & w_ws_lane[gen_idx]),
      .o_beat_ok    (w_lane_beat_ok[gen_idx]),
      .o_beat_last  (w_lane_beat_last[gen_idx]),
      .i_beat_fire  (w_lane_fire[gen_idx]),
      .i_bst_open   (w_lane_open[gen_idx]),
      .i_bst_hidden (w_aw_hidden),
      .o_bst_pend   (w_lane_pend[gen_idx]),
      .o_bst_valid  (w_lane_bst_valid[gen_idx]),
      .i_bst_ready  (w_up_awready),
      .o_bst_addr   (w_bst_addr),
      .o_bst_len    (w_bst_len),
      .o_bst_size   (w_bst_size),
      .o_bst_burst  (w_bst_burst),
      .o_bst_lock   (w_bst_lock),
      .o_bst_side   (w_bst_side),
      .i_resp_valid (w_lane_resp[gen_idx]),
      .i_resp_code  (i_axi_bresp),
      .o_resp_last  (w_lane_resp_last[gen_idx]),
      .o_resp_code  (w_lane_resp_code[gen_idx])
    );
  end

  // Register slices of the AW, W and B channels.
  m_vlsit_dns_slice #(
    .PARA_DATA_W   (LPARA_AW_W),
    .PARA_SLICE_EN (PARA_AXI_AW_SLICE_EN)
  ) u_aw_slice (
    .i_clk_axi   (i_clk_axi),
    .i_rst_n_axi (i_rst_n_axi),
    .i_run       (i_run),
    .i_up_valid  (w_up_awvalid),
    .o_up_ready  (w_up_awready),
    .i_up_data   (w_up_aw),
    .o_dn_valid  (o_axi_awvalid),
    .i_dn_ready  (i_axi_awready),
    .o_dn_data   ({o_axi_awid, o_axi_awcache, o_axi_awprot, o_axi_awqos, o_axi_awregion, o_axi_awaddr, o_axi_awlen, o_axi_awsize, o_axi_awburst, o_axi_awlock})
  );

  m_vlsit_dns_slice #(
    .PARA_DATA_W   (LPARA_W_W),
    .PARA_SLICE_EN (PARA_AXI_W_SLICE_EN)
  ) u_w_slice (
    .i_clk_axi   (i_clk_axi),
    .i_rst_n_axi (i_rst_n_axi),
    .i_run       (i_run),
    .i_up_valid  (w_up_wvalid),
    .o_up_ready  (w_up_wready),
    .i_up_data   ({w_up_wid, w_up_wdata, w_up_wstrb, w_up_wlast}),
    .o_dn_valid  (o_axi_wvalid),
    .i_dn_ready  (i_axi_wready),
    .o_dn_data   ({o_axi_wid, o_axi_wdata, o_axi_wstrb, o_axi_wlast})
  );

  m_vlsit_dns_slice #(
    .PARA_DATA_W   (LPARA_B_W),
    .PARA_SLICE_EN (PARA_AXI_B_SLICE_EN)
  ) u_b_slice (
    .i_clk_axi   (i_clk_axi),
    .i_rst_n_axi (i_rst_n_axi),
    .i_run       (i_run),
    .i_up_valid  (w_up_bvalid),
    .o_up_ready  (o_axi_bready),
    .i_up_data   ({i_axi_bid, w_up_bresp}),
    .o_dn_valid  (o_axi_bvalid),
    .i_dn_ready  (i_axi_bready),
    .o_dn_data   ({o_axi_bid, o_axi_bresp})
  );

endmodule
