/*
 * Project      : VLSIT AXI4 Downsizer RTL
 * Author       : Nguyen Quan and Claude Opus 5.6 (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-24
 * Description  : Read path of the AXI downsizer (module specification M03): AR stage with the ID
 *                rule, splitter, word register that packs the narrow beats into wide beats, and
 *                the slices of the AR and R channels. All reads in flight have one ID, so the
 *                data return in order without interleaving (DEC-005). The responses of the narrow
 *                beats of one wide beat are merged in the order DECERR, SLVERR, OKAY, EXOKAY
 *                (DEC-012). The manager side RLAST is not used: the end of a burst comes from the
 *                counters (REQ-FUNC-017, DEC-009). Payload registers have no reset; slots that
 *                were not written read as 0 because of the slot flags.
 */
`timescale 1ns/1ps
module m_vlsit_dns_rd_path #(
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
  // Parameter Description: read transactions in flight.
  // Parameter values: a power of 2 of 2 or more; default is 4.
  // Parameter unit: count
  parameter logic [31:0] PARA_AXI_RD_OUTSTANDING_DEPTH = 4,
  // Parameter Description: register slice of the AR channel; 0 replaces it by wires.
  // Parameter values: 0 or 1; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_AXI_AR_SLICE_EN = 1,
  // Parameter Description: register slice of the R channel; 0 replaces it by wires.
  // Parameter values: 0 or 1; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_AXI_R_SLICE_EN = 1,
  localparam logic [31:0] LPARA_RATIO = PARA_AXI_S_DATA_W / PARA_AXI_M_DATA_W,
  localparam logic [31:0] LPARA_S_SIZE = $clog2(PARA_AXI_S_DATA_W / 8),
  localparam logic [31:0] LPARA_SLOT_W = $clog2(LPARA_RATIO),
  localparam logic [31:0] LPARA_CNT_W = $clog2(PARA_AXI_RD_OUTSTANDING_DEPTH + 1),
  localparam logic [31:0] LPARA_PASS_W = 15,
  localparam logic [31:0] LPARA_SIDE_W = PARA_AXI_ID_W + LPARA_PASS_W,
  localparam logic [31:0] LPARA_ATTR_W = PARA_AXI_ADDR_W + PARA_AXI_LEN_W + PARA_AXI_LOCK_W + 5,
  localparam logic [31:0] LPARA_AR_W = LPARA_ATTR_W + LPARA_SIDE_W,
  localparam logic [31:0] LPARA_R_W = PARA_AXI_ID_W + PARA_AXI_S_DATA_W + 3
) (
  // Clock and reset
  input  wire                          i_clk_axi,
  input  wire                          i_rst_n_axi,

  // Run flag of the top
  input  wire                          i_run,

  // Subordinate side, read address channel
  input  wire  [PARA_AXI_ID_W-1:0]     i_axi_arid,
  input  wire  [PARA_AXI_ADDR_W-1:0]   i_axi_araddr,
  input  wire  [PARA_AXI_LEN_W-1:0]    i_axi_arlen,
  input  wire  [2:0]                   i_axi_arsize,
  input  wire  [1:0]                   i_axi_arburst,
  input  wire  [PARA_AXI_LOCK_W-1:0]   i_axi_arlock,
  input  wire  [3:0]                   i_axi_arcache,
  input  wire  [2:0]                   i_axi_arprot,
  input  wire  [3:0]                   i_axi_arqos,
  input  wire  [3:0]                   i_axi_arregion,
  input  wire                          i_axi_arvalid,
  output logic                         o_axi_arready,

  // Subordinate side, read data channel
  output logic [PARA_AXI_ID_W-1:0]     o_axi_rid,
  output logic [PARA_AXI_S_DATA_W-1:0] o_axi_rdata,
  output logic [1:0]                   o_axi_rresp,
  output logic                         o_axi_rlast,
  output logic                         o_axi_rvalid,
  input  wire                          i_axi_rready,

  // Manager side, read address channel
  output logic [PARA_AXI_ID_W-1:0]     o_axi_arid,
  output logic [PARA_AXI_ADDR_W-1:0]   o_axi_araddr,
  output logic [PARA_AXI_LEN_W-1:0]    o_axi_arlen,
  output logic [2:0]                   o_axi_arsize,
  output logic [1:0]                   o_axi_arburst,
  output logic [PARA_AXI_LOCK_W-1:0]   o_axi_arlock,
  output logic [3:0]                   o_axi_arcache,
  output logic [2:0]                   o_axi_arprot,
  output logic [3:0]                   o_axi_arqos,
  output logic [3:0]                   o_axi_arregion,
  output logic                         o_axi_arvalid,
  input  wire                          i_axi_arready,

  // Manager side, read data channel
  input  wire  [PARA_AXI_ID_W-1:0]     i_axi_rid,
  input  wire  [PARA_AXI_M_DATA_W-1:0] i_axi_rdata,
  input  wire  [1:0]                   i_axi_rresp,
  input  wire                          i_axi_rlast,
  input  wire                          i_axi_rvalid,
  output logic                         o_axi_rready
);

  // AXI response codes (IHI 0022H.c A3.4.5).
  typedef enum logic [1:0] {
    ENUM_AXI_RESP_OKAY   = 2'b00,
    ENUM_AXI_RESP_EXOKAY = 2'b01,
    ENUM_AXI_RESP_SLVERR = 2'b10,
    ENUM_AXI_RESP_DECERR = 2'b11
  } axi_resp_type_def;

  // Internal signal declarations: AR stage and ID rule
  logic                       w_ar_load;
  logic                       w_ar_ok;
  logic                       w_ar_go;
  logic                       w_split_ready;
  logic                       reg_ar_valid;
  logic [PARA_AXI_ID_W-1:0]   reg_ar_id;
  logic [PARA_AXI_ADDR_W-1:0] reg_ar_addr;
  logic [PARA_AXI_LEN_W-1:0]  reg_ar_len;
  logic [2:0]                 reg_ar_size;
  logic [1:0]                 reg_ar_burst;
  logic [PARA_AXI_LOCK_W-1:0] reg_ar_lock;
  logic [LPARA_PASS_W-1:0]    reg_ar_attr;
  logic [LPARA_CNT_W-1:0]     w_rd_cnt_nxt;
  logic [LPARA_CNT_W-1:0]     reg_rd_cnt;
  logic                       reg_rd_busy;
  logic                       reg_rd_full;
  logic [PARA_AXI_ID_W-1:0]   reg_rd_id;

  // Internal signal declarations: bursts to the AR slice
  logic                       w_up_arvalid;
  logic                       w_up_arready;
  logic [PARA_AXI_ADDR_W-1:0] w_bst_addr;
  logic [PARA_AXI_LEN_W-1:0]  w_bst_len;
  logic [2:0]                 w_bst_size;
  logic [1:0]                 w_bst_burst;
  logic [PARA_AXI_LOCK_W-1:0] w_bst_lock;
  logic [LPARA_SIDE_W-1:0]    w_bst_side;

  // Internal signal declarations: word register
  logic                         w_ent_valid;
  logic [LPARA_SLOT_W-1:0]      w_slot_first;
  logic [LPARA_SLOT_W-1:0]      w_slot_last;
  logic                         w_beat_last;
  logic                         w_r_fire;
  logic                         w_word_start;
  logic [LPARA_SLOT_W-1:0]      w_word_slot;
  logic                         w_word_done;
  logic                         w_word_take;
  logic [1:0]                   w_resp_old;
  axi_resp_type_def             w_resp_new;
  logic                         w_resp_hi;
  logic                         w_resp_lo;
  logic                         w_up_rready;
  logic [PARA_AXI_S_DATA_W-1:0] w_up_rdata;
  logic                         reg_word_busy;
  logic                         reg_word_full;
  logic [LPARA_SLOT_W-1:0]      reg_word_slot;
  logic [LPARA_RATIO-1:0]       reg_word_flag;
  logic [PARA_AXI_S_DATA_W-1:0] reg_word_data;
  logic [1:0]                   reg_word_resp;
  logic [PARA_AXI_ID_W-1:0]     reg_word_id;
  logic                         reg_word_last;

  // AR stage handshake: a request enters when the stage is empty or gives its request away.
  assign o_axi_arready = i_run & (~reg_ar_valid | w_ar_go);
  assign w_ar_load     = i_axi_arvalid & o_axi_arready;

  // ID rule (DEC-005): a request goes when no read is in flight, or when the ID is the same and
  // the depth is not reached.
  assign w_ar_ok = reg_ar_valid & ~reg_rd_full & (~reg_rd_busy | (reg_rd_id == reg_ar_id));
  assign w_ar_go = w_ar_ok & w_split_ready;

  // AR stage valid flag: control state, reset to 0.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_ar_valid
    if (!i_rst_n_axi)
      reg_ar_valid <= 1'b0;
    else
      reg_ar_valid <= w_ar_load | (reg_ar_valid & ~w_ar_go);
  end

  // AR stage payload: resetless, used only while reg_ar_valid is 1.
  always_ff @(posedge i_clk_axi) begin : p_ff_ar_data
    if (w_ar_load) begin
      reg_ar_id    <= i_axi_arid;
      reg_ar_addr  <= i_axi_araddr;
      reg_ar_len   <= i_axi_arlen;
      reg_ar_size  <= i_axi_arsize;
      reg_ar_burst <= i_axi_arburst;
      reg_ar_lock  <= i_axi_arlock;
      reg_ar_attr  <= {i_axi_arcache, i_axi_arprot, i_axi_arqos, i_axi_arregion};
    end
  end

  // Read count: rises when a request goes, falls when the last narrow beat of a request is stored.
  assign w_rd_cnt_nxt = $bits(w_rd_cnt_nxt)'(reg_rd_cnt + $bits(reg_rd_cnt)'(w_ar_go) -
                                             $bits(reg_rd_cnt)'(w_word_done & w_beat_last));

  // Read count and its flags: control state, reset to 0.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_rd_cnt
    if (!i_rst_n_axi) begin
      reg_rd_cnt  <= '0;
      reg_rd_busy <= 1'b0;
      reg_rd_full <= 1'b0;
    end else begin
      reg_rd_cnt  <= w_rd_cnt_nxt;
      reg_rd_busy <= (w_rd_cnt_nxt != '0);
      reg_rd_full <= (w_rd_cnt_nxt == $bits(w_rd_cnt_nxt)'(PARA_AXI_RD_OUTSTANDING_DEPTH));
    end
  end

  // ID of the reads in flight: resetless, used only while reg_rd_busy is 1.
  always_ff @(posedge i_clk_axi) begin : p_ff_rd_id
    if (w_ar_go)
      reg_rd_id <= reg_ar_id;
  end

  // Word register, handshake: a narrow beat is taken while the word is not full, or while the full
  // word leaves. The expected attributes are always present for a legal beat.
  assign w_word_take  = reg_word_full & w_up_rready;
  assign o_axi_rready = i_run & (~reg_word_full | w_up_rready);
  assign w_r_fire     = i_axi_rvalid & o_axi_rready & w_ent_valid;

  // Word register, slot: a new word starts at the first slot of the wide beat, and is complete
  // with the last slot.
  assign w_word_start = ~reg_word_busy | reg_word_full;
  assign w_word_slot  = w_word_start ? w_slot_first : reg_word_slot;
  assign w_word_done  = w_r_fire & (w_word_slot == w_slot_last);

  // Response merge (DEC-012): bit 1 marks an error. With an error, bit 0 is 1 when one of the
  // codes is DECERR; without an error, bit 0 is 1 when both codes are EXOKAY, the start value.
  assign w_resp_old = w_word_start ? ENUM_AXI_RESP_EXOKAY : reg_word_resp;
  assign w_resp_new = axi_resp_type_def'(i_axi_rresp);
  assign w_resp_hi  = w_resp_old[1] | i_axi_rresp[1];
  assign w_resp_lo  = w_resp_hi ? ((w_resp_old == ENUM_AXI_RESP_DECERR) |
                                   (w_resp_new == ENUM_AXI_RESP_DECERR))
                                : (w_resp_old[0] & i_axi_rresp[0]);

  // Word flags: busy while a word is held, full when it is complete. Control state, reset to 0.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_word_flag
    if (!i_rst_n_axi) begin
      reg_word_busy <= 1'b0;
      reg_word_full <= 1'b0;
    end else begin
      reg_word_busy <= w_r_fire | (reg_word_busy & ~w_word_take);
      reg_word_full <= w_word_done | (reg_word_full & ~w_word_take);
    end
  end

  // Word attributes: resetless, used only while reg_word_busy is 1.
  always_ff @(posedge i_clk_axi) begin : p_ff_word_attr
    if (w_r_fire) begin
      reg_word_slot <= $bits(reg_word_slot)'(w_word_slot + 1'b1);
      reg_word_resp <= {w_resp_hi, w_resp_lo};
      reg_word_id   <= i_axi_rid;
      reg_word_last <= w_beat_last;
    end
  end

  // Word data: one register for each slot, with a flag that tells whether the slot was written in
  // this word. A slot without a beat drives 0 (REQ-FUNC-016).
  for (genvar gen_idx = 0; gen_idx < LPARA_RATIO; gen_idx++) begin : gen_slot
    // Write select of this slot
    logic w_slot_hit;

    // Slot decode and output masking.
    assign w_slot_hit = (w_word_slot == $bits(w_word_slot)'(gen_idx));
    assign w_up_rdata[gen_idx*PARA_AXI_M_DATA_W +: PARA_AXI_M_DATA_W] =
      reg_word_data[gen_idx*PARA_AXI_M_DATA_W +: PARA_AXI_M_DATA_W] &
      {PARA_AXI_M_DATA_W{reg_word_flag[gen_idx]}};

    // Slot flag: set with the beat of the slot, cleared by the first beat of a new word. Reset to
    // 0.
    always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_slot_flag
      if (!i_rst_n_axi)
        reg_word_flag[gen_idx] <= 1'b0;
      else if (w_r_fire)
        reg_word_flag[gen_idx] <= w_slot_hit | (reg_word_flag[gen_idx] & ~w_word_start);
    end

    // Slot data: resetless, used only while the slot flag is 1.
    always_ff @(posedge i_clk_axi) begin : p_ff_slot_data
      if (w_r_fire && w_slot_hit)
        reg_word_data[gen_idx*PARA_AXI_M_DATA_W +: PARA_AXI_M_DATA_W] <= i_axi_rdata;
    end
  end

  // Splitter: makes the narrow bursts of each request.
  m_vlsit_dns_burst_split #(
    .PARA_AXI_M_DATA_W (PARA_AXI_M_DATA_W),
    .PARA_AXI_ADDR_W   (PARA_AXI_ADDR_W),
    .PARA_AXI_LEN_W    (PARA_AXI_LEN_W),
    .PARA_AXI_LOCK_W   (PARA_AXI_LOCK_W),
    .PARA_SIDE_W       (LPARA_SIDE_W)
  ) u_split (
    .i_clk_axi   (i_clk_axi),
    .i_rst_n_axi (i_rst_n_axi),
    .i_req_valid (w_ar_ok),
    .o_req_ready (w_split_ready),
    .i_req_addr  (reg_ar_addr),
    .i_req_len   (reg_ar_len),
    .i_req_size  (reg_ar_size),
    .i_req_burst (reg_ar_burst),
    .i_req_lock  (reg_ar_lock),
    .i_req_side  ({reg_ar_id, reg_ar_attr}),
    .o_bst_valid (w_up_arvalid),
    .i_bst_ready (w_up_arready),
    .o_bst_addr  (w_bst_addr),
    .o_bst_len   (w_bst_len),
    .o_bst_size  (w_bst_size),
    .o_bst_burst (w_bst_burst),
    .o_bst_lock  (w_bst_lock),
    .o_bst_side  (w_bst_side),
    .o_bst_last  ()
  );

  // Beat address: gives the slots of each wide beat, in the order of the requests.
  m_vlsit_dns_beat_addr #(
    .PARA_AXI_S_DATA_W (PARA_AXI_S_DATA_W),
    .PARA_AXI_M_DATA_W (PARA_AXI_M_DATA_W),
    .PARA_AXI_LEN_W    (PARA_AXI_LEN_W),
    .PARA_DEPTH        (PARA_AXI_RD_OUTSTANDING_DEPTH)
  ) u_beat (
    .i_clk_axi    (i_clk_axi),
    .i_rst_n_axi  (i_rst_n_axi),
    .i_push       (w_ar_go),
    .i_push_addr  (reg_ar_addr[LPARA_S_SIZE-1:0]),
    .i_push_len   (reg_ar_len),
    .i_push_size  (reg_ar_size),
    .i_push_burst (reg_ar_burst),
    .o_ent_valid  (w_ent_valid),
    .o_ent_more   (),
    .i_beat_nxt   (w_word_done),
    .o_slot_first (w_slot_first),
    .o_slot_last  (w_slot_last),
    .o_beat_last  (w_beat_last)
  );

  // Register slices of the AR and R channels.
  m_vlsit_dns_slice #(
    .PARA_DATA_W   (LPARA_AR_W),
    .PARA_SLICE_EN (PARA_AXI_AR_SLICE_EN)
  ) u_ar_slice (
    .i_clk_axi   (i_clk_axi),
    .i_rst_n_axi (i_rst_n_axi),
    .i_run       (i_run),
    .i_up_valid  (w_up_arvalid),
    .o_up_ready  (w_up_arready),
    .i_up_data   ({w_bst_side, w_bst_addr, w_bst_len, w_bst_size, w_bst_burst, w_bst_lock}),
    .o_dn_valid  (o_axi_arvalid),
    .i_dn_ready  (i_axi_arready),
    .o_dn_data   ({o_axi_arid, o_axi_arcache, o_axi_arprot, o_axi_arqos, o_axi_arregion, o_axi_araddr, o_axi_arlen, o_axi_arsize, o_axi_arburst, o_axi_arlock})
  );

  m_vlsit_dns_slice #(
    .PARA_DATA_W   (LPARA_R_W),
    .PARA_SLICE_EN (PARA_AXI_R_SLICE_EN)
  ) u_r_slice (
    .i_clk_axi   (i_clk_axi),
    .i_rst_n_axi (i_rst_n_axi),
    .i_run       (i_run),
    .i_up_valid  (reg_word_full),
    .o_up_ready  (w_up_rready),
    .i_up_data   ({reg_word_id, w_up_rdata, reg_word_resp, reg_word_last}),
    .o_dn_valid  (o_axi_rvalid),
    .i_dn_ready  (i_axi_rready),
    .o_dn_data   ({o_axi_rid, o_axi_rdata, o_axi_rresp, o_axi_rlast})
  );

endmodule
