/*
 * Project      : VLSIT AXI4 Downsizer RTL
 * Author       : Nguyen Quan and Claude Opus 5.6 (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-24
 * Description  : Burst splitter of the AXI downsizer (module specification M04). It turns one
 *                request into the bursts of the narrow side, one burst for each cycle. A request
 *                whose size is above the narrow bus is converted (INCR, WRAP and FIXED,
 *                specification section 10.2, OP-001); any other request passes unchanged as one
 *                burst. The length of a segment is the span XOR the start offset, which equals
 *                their difference because the offset only has bits that are 1 in the span. Every
 *                number of beats is held minus 1. A segment stays inside 4KB, so only the address
 *                bits 11 to 0 change. Payload registers have no reset and are used only while the
 *                decode flag is 1 or the FSM is not idle. Decisions: DEC-003, DEC-006, DEC-007.
 */
`timescale 1ns/1ps
module m_vlsit_dns_burst_split #(
  // Parameter Description: data width of the narrow manager side. Smaller than PARA_AXI_S_DATA_W.
  // Parameter values: a power of 2 from 8 to 1024; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_M_DATA_W = 32,
  // Parameter Description: address width of both sides.
  // Parameter values: 12 to 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_ADDR_W = 32,
  // Parameter Description: width of the burst length field. Sets the longest burst.
  // Parameter values: 8 for AXI4 and 4 for AXI3; default is 8.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_LEN_W = 8,
  // Parameter Description: width of the lock field.
  // Parameter values: 1 for AXI4 and 2 for AXI3; default is 1.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_LOCK_W = 1,
  // Parameter Description: width of the attributes that pass without interpretation.
  // Parameter values: 1 or more; default is 19.
  // Parameter unit: bit
  parameter logic [31:0] PARA_SIDE_W = 19,
  localparam logic [31:0] LPARA_M_SIZE = $clog2(PARA_AXI_M_DATA_W / 8),
  localparam logic [31:0] LPARA_WORD_W = 12 - LPARA_M_SIZE,
  localparam logic [31:0] LPARA_REM_W =
    (LPARA_WORD_W > PARA_AXI_LEN_W) ? LPARA_WORD_W : PARA_AXI_LEN_W,
  localparam logic [31:0] LPARA_MAX_BEAT = 32'd1 << PARA_AXI_LEN_W,
  localparam logic [31:0] LPARA_WRAP_MAX_W = 4
) (
  // Clock and reset
  input  wire                        i_clk_axi,
  input  wire                        i_rst_n_axi,

  // Request
  input  wire                        i_req_valid,
  output logic                       o_req_ready,
  input  wire  [PARA_AXI_ADDR_W-1:0] i_req_addr,
  input  wire  [PARA_AXI_LEN_W-1:0]  i_req_len,
  input  wire  [2:0]                 i_req_size,
  input  wire  [1:0]                 i_req_burst,
  input  wire  [PARA_AXI_LOCK_W-1:0] i_req_lock,
  input  wire  [PARA_SIDE_W-1:0]     i_req_side,

  // Burst of the narrow side
  output logic                       o_bst_valid,
  input  wire                        i_bst_ready,
  output logic [PARA_AXI_ADDR_W-1:0] o_bst_addr,
  output logic [PARA_AXI_LEN_W-1:0]  o_bst_len,
  output logic [2:0]                 o_bst_size,
  output logic [1:0]                 o_bst_burst,
  output logic [PARA_AXI_LOCK_W-1:0] o_bst_lock,
  output logic [PARA_SIDE_W-1:0]     o_bst_side,
  output logic                       o_bst_last
);

  // AXI burst types (IHI 0022H.c A3.4.1). The value 2'b11 is reserved and handled as INCR.
  typedef enum logic [1:0] {
    ENUM_AXI_BURST_FIXED = 2'b00,
    ENUM_AXI_BURST_INCR  = 2'b01,
    ENUM_AXI_BURST_WRAP  = 2'b10
  } axi_burst_type_def;

  // AXI lock codes used by the lock rule. The AXI3 locked code 2'b10 passes unchanged.
  typedef enum logic [PARA_AXI_LOCK_W-1:0] {
    ENUM_AXI_LOCK_NORMAL = 'd0,
    ENUM_AXI_LOCK_EXCL   = 'd1
  } axi_lock_type_def;

  // FSM states: IDLE has no burst, SEG0 issues the first segment (also a pass-through, a short
  // WRAP and the repeats of a FIXED request), SEG1 issues the second segment of a long WRAP. The
  // unused encoding 2'b11 recovers to ENUM_ST_IDLE.
  typedef enum logic [1:0] {
    ENUM_ST_IDLE = 2'b00,
    ENUM_ST_SEG0 = 2'b01,
    ENUM_ST_SEG1 = 2'b10
  } split_state_type_def;

  // Internal signal declarations: decode stage
  logic                       w_conv;
  logic [2:0]                 w_shift;
  logic [LPARA_REM_W-1:0]     w_ones;
  logic [LPARA_REM_W-1:0]     w_span_full;
  logic [LPARA_REM_W-1:0]     w_word;
  axi_burst_type_def          w_burst_type;
  axi_lock_type_def           w_lock_type;
  logic                       w_is_fixed;
  logic                       w_is_wrap;
  logic                       w_above_16;
  logic                       w_long_wrap;
  logic [LPARA_REM_W-1:0]     w_span;
  logic [LPARA_REM_W-1:0]     w_off;
  logic [PARA_AXI_LOCK_W-1:0] w_lock;
  logic                       w_dec_load;
  logic                       reg_dec_valid;
  logic [PARA_AXI_ADDR_W-1:0] reg_dec_addr;
  logic [LPARA_REM_W-1:0]     reg_dec_span;
  logic [LPARA_REM_W-1:0]     reg_dec_off;
  logic                       reg_dec_long_wrap;
  logic [PARA_AXI_LEN_W-1:0]  reg_dec_rep;
  logic [2:0]                 reg_dec_size;
  logic [1:0]                 reg_dec_burst;
  logic [PARA_AXI_LOCK_W-1:0] reg_dec_lock;
  logic [PARA_SIDE_W-1:0]     reg_dec_side;

  // Internal signal declarations: segment load, FSM and chunk loop
  split_state_type_def        reg_fsm_split_current_state;
  split_state_type_def        w_fsm_split_nxt_state;
  logic                       w_load;
  logic                       w_loop_free;
  logic                       w_fire;
  logic                       w_chunk_last;
  logic                       w_rep_last;
  logic                       w_two_seg;
  logic                       w_seg_done;
  logic                       w_reload;
  logic [LPARA_REM_W-1:0]     w_load_rem;
  logic [LPARA_REM_W-1:0]     w_wrap_rem;
  logic [11:0]                w_wrap_addr;
  logic [11:0]                w_step_addr;
  logic [LPARA_REM_W-1:0]     w_step_rem;
  logic [PARA_AXI_ADDR_W-1:0] w_addr_nxt;
  logic [LPARA_REM_W-1:0]     w_rem_nxt;
  logic [PARA_AXI_ADDR_W-1:0] reg_addr;
  logic [LPARA_REM_W-1:0]     reg_rem;
  logic [11:0]                reg_base_addr;
  logic [LPARA_REM_W-1:0]     reg_base_rem;
  logic                       reg_two_seg;
  logic [PARA_AXI_LEN_W-1:0]  reg_rep_cnt;
  logic [2:0]                 reg_size;
  logic [1:0]                 reg_burst;
  logic [PARA_AXI_LOCK_W-1:0] reg_lock;
  logic [PARA_SIDE_W-1:0]     reg_side;

  // Decode, conversion terms: the shift is the size above the narrow bus. The span is the number
  // of narrow beats of the aligned request, minus 1.
  assign w_conv      = (i_req_size > $bits(i_req_size)'(LPARA_M_SIZE));
  assign w_shift     = $bits(w_shift)'(i_req_size - $bits(i_req_size)'(LPARA_M_SIZE));
  assign w_ones      = ~(({LPARA_REM_W{1'b1}}) << w_shift);
  assign w_span_full = ($bits(w_span_full)'(i_req_len) << w_shift) | w_ones;
  assign w_word      = $bits(w_word)'(i_req_addr[11:LPARA_M_SIZE]);

  // Decode, burst type and lock type of the request.
  assign w_burst_type = axi_burst_type_def'(i_req_burst);
  assign w_lock_type  = axi_lock_type_def'(i_req_lock);
  assign w_is_fixed   = (w_burst_type == ENUM_AXI_BURST_FIXED);
  assign w_is_wrap    = (w_burst_type == ENUM_AXI_BURST_WRAP);

  // Decode, 16-beat limit: WRAP and exclusive bursts have at most 16 beats.
  assign w_above_16  = (w_span_full[LPARA_REM_W-1:LPARA_WRAP_MAX_W] != '0);
  assign w_long_wrap = w_conv & w_is_wrap & w_above_16;

  // Decode, segment terms: the first segment has span XOR offset beats, minus 1. A pass-through
  // uses its length as span and a short WRAP the full span, both with offset 0. A FIXED request
  // has the span of one beat.
  always_comb begin : p_com_segment
    w_span = w_span_full;
    w_off  = w_word & w_ones;
    casez ({w_conv, w_is_fixed, w_is_wrap})
      3'b0??:  w_span = $bits(w_span)'(i_req_len);
      3'b11?:  w_span = w_ones;
      default: w_span = w_span_full;
    endcase
    casez ({w_conv, w_is_wrap, w_above_16})
      3'b0??:  w_off = '0;
      3'b110:  w_off = '0;
      3'b111:  w_off = w_word & w_span_full;
      default: w_off = w_word & w_ones;
    endcase
  end

  // Decode, lock rule (DEC-007): an exclusive access that becomes more than one burst or more than
  // 16 beats loses its lock. An AXI3 locked access keeps its value. For a FIXED request of several
  // beats the lock is lost because every beat becomes a burst.
  always_comb begin : p_com_lock
    w_lock = i_req_lock;
    if (w_conv && (w_lock_type == ENUM_AXI_LOCK_EXCL)) begin
      if (w_above_16 || (w_is_fixed && (i_req_len != '0)))
        w_lock = ENUM_AXI_LOCK_NORMAL;
    end
  end

  // Decode stage handshake: a request is taken when the stage is empty or moves to the loop.
  assign o_req_ready = ~reg_dec_valid | w_loop_free;
  assign w_dec_load  = i_req_valid & o_req_ready;

  // Decode valid flag: control state, reset to 0.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_dec_valid
    if (!i_rst_n_axi)
      reg_dec_valid <= 1'b0;
    else if (o_req_ready)
      reg_dec_valid <= i_req_valid;
  end

  // Decode payload: resetless, used only while reg_dec_valid is 1.
  always_ff @(posedge i_clk_axi) begin : p_ff_dec_data
    if (w_dec_load) begin
      reg_dec_addr      <= i_req_addr;
      reg_dec_span      <= w_span;
      reg_dec_off       <= w_off;
      reg_dec_long_wrap <= w_long_wrap;
      reg_dec_rep       <= (w_conv && w_is_fixed) ? i_req_len : '0;
      reg_dec_size      <= w_conv ? $bits(reg_dec_size)'(LPARA_M_SIZE) : i_req_size;
      reg_dec_burst     <= (w_conv && (!w_is_wrap || w_above_16)) ? ENUM_AXI_BURST_INCR : i_req_burst;
      reg_dec_lock      <= w_lock;
      reg_dec_side      <= i_req_side;
    end
  end

  // Segment load: length of the first segment, and start and length of the second WRAP segment.
  // The second segment starts at the container and ends before the start address.
  assign w_load_rem  = reg_dec_span ^ reg_dec_off;
  assign w_wrap_rem  = $bits(w_wrap_rem)'(reg_dec_off - 1'b1);
  assign w_wrap_addr = (reg_dec_addr[11:0] ^ (12'(reg_dec_off) << LPARA_M_SIZE)) &
                       (12'hfff << LPARA_M_SIZE);

  // Chunk loop control: the last burst of a segment has no beat above the longest burst. The loop
  // is free when it is idle or gives its last burst away.
  assign w_fire       = o_bst_valid & i_bst_ready;
  assign w_chunk_last = ((reg_rem >> PARA_AXI_LEN_W) == '0);
  assign w_rep_last   = (reg_rep_cnt == '0);
  assign w_two_seg    = reg_two_seg & (reg_fsm_split_current_state == ENUM_ST_SEG0);
  assign w_seg_done   = w_fire & w_chunk_last & w_rep_last;
  assign w_reload     = w_fire & w_chunk_last;
  assign w_loop_free  = ~o_bst_valid | (w_seg_done & ~w_two_seg);
  assign w_load       = reg_dec_valid & w_loop_free;

  // Splitter FSM, current state: reset to idle.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_fsm_split
    if (!i_rst_n_axi)
      reg_fsm_split_current_state <= ENUM_ST_IDLE;
    else
      reg_fsm_split_current_state <= w_fsm_split_nxt_state;
  end

  // Splitter FSM, next state: a finished segment is followed by the second WRAP segment, by the
  // next request, or by idle.
  always_comb begin : p_com_fsm_nxt
    w_fsm_split_nxt_state = reg_fsm_split_current_state;
    case (reg_fsm_split_current_state)
      ENUM_ST_IDLE: begin
        if (w_load)
          w_fsm_split_nxt_state = ENUM_ST_SEG0;
      end
      ENUM_ST_SEG0: begin
        casez ({w_seg_done, w_two_seg, w_load})
          3'b0??:  w_fsm_split_nxt_state = ENUM_ST_SEG0;
          3'b11?:  w_fsm_split_nxt_state = ENUM_ST_SEG1;
          3'b101:  w_fsm_split_nxt_state = ENUM_ST_SEG0;
          default: w_fsm_split_nxt_state = ENUM_ST_IDLE;
        endcase
      end
      ENUM_ST_SEG1: begin
        casez ({w_seg_done, w_load})
          2'b0?:   w_fsm_split_nxt_state = ENUM_ST_SEG1;
          2'b11:   w_fsm_split_nxt_state = ENUM_ST_SEG0;
          default: w_fsm_split_nxt_state = ENUM_ST_IDLE;
        endcase
      end
      default: w_fsm_split_nxt_state = ENUM_ST_IDLE;
    endcase
  end

  // Splitter FSM, output: a burst is offered in both segment states.
  assign o_bst_valid = (reg_fsm_split_current_state == ENUM_ST_SEG0) |
                       (reg_fsm_split_current_state == ENUM_ST_SEG1);

  // Chunk loop, step: the longest burst was taken. Its size is a power of 2, so only the upper
  // bits of the length and of the word address change. The next burst starts at a narrow bus
  // boundary.
  assign w_step_rem  = $bits(w_step_rem)'(reg_rem - $bits(reg_rem)'(LPARA_MAX_BEAT));
  assign w_step_addr = 12'(reg_addr[11:0] + 12'(LPARA_MAX_BEAT << LPARA_M_SIZE)) &
                       (12'hfff << LPARA_M_SIZE);

  // Chunk loop, next address and length: load a new request, reload the base registers after a
  // segment (FIXED repeat or second WRAP segment), or step inside the segment.
  always_comb begin : p_com_loop_nxt
    w_addr_nxt = reg_addr;
    w_rem_nxt  = reg_rem;
    casez ({w_load, w_reload})
      2'b1?: begin
        w_addr_nxt = reg_dec_addr;
        w_rem_nxt  = w_load_rem;
      end
      2'b01: begin
        w_addr_nxt[11:0] = reg_base_addr;
        w_rem_nxt        = reg_base_rem;
      end
      default: begin
        w_addr_nxt[11:0] = w_step_addr;
        w_rem_nxt        = w_step_rem;
      end
    endcase
  end

  // Chunk loop registers: resetless, used only while the FSM is not idle.
  always_ff @(posedge i_clk_axi) begin : p_ff_loop
    if (w_load || w_fire) begin
      reg_addr <= w_addr_nxt;
      reg_rem  <= w_rem_nxt;
    end
  end

  // Repeat counter: beats of a FIXED request that are still to be repeated, 0 for other requests.
  // It stops at 0, because the second WRAP segment also reloads the loop. Resetless, used only
  // while the FSM is not idle.
  always_ff @(posedge i_clk_axi) begin : p_ff_rep_cnt
    if (w_load)
      reg_rep_cnt <= reg_dec_rep;
    else if (w_reload && !w_rep_last)
      reg_rep_cnt <= $bits(reg_rep_cnt)'(reg_rep_cnt - 1'b1);
  end

  // Request registers of the loop: attributes and the base of the reload. The base is the second
  // segment of a long WRAP, else the first segment. Resetless, used only while the FSM is not
  // idle.
  always_ff @(posedge i_clk_axi) begin : p_ff_loop_attr
    if (w_load) begin
      reg_base_addr <= reg_dec_long_wrap ? w_wrap_addr : reg_dec_addr[11:0];
      reg_base_rem  <= reg_dec_long_wrap ? w_wrap_rem : w_load_rem;
      reg_two_seg   <= reg_dec_long_wrap & (reg_dec_off != '0);
      reg_size      <= reg_dec_size;
      reg_burst     <= reg_dec_burst;
      reg_lock      <= reg_dec_lock;
      reg_side      <= reg_dec_side;
    end
  end

  // Burst output: the last burst of a segment has the rest of the beats, the others are full.
  assign o_bst_addr  = reg_addr;
  assign o_bst_len   = w_chunk_last ? reg_rem[PARA_AXI_LEN_W-1:0] : '1;
  assign o_bst_size  = reg_size;
  assign o_bst_burst = reg_burst;
  assign o_bst_lock  = reg_lock;
  assign o_bst_side  = reg_side;
  assign o_bst_last  = w_chunk_last & w_rep_last & ~w_two_seg;

endmodule
