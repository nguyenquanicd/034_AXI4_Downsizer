// Properties of the queues of an AXI3 write lane. They show which bins of COV-002 cannot be reached.
// Used by run_formal.py only. The simulation does not read this file.
//   P1: the length queue holds at most LEN_MAX entries. With LEN_MAX = 1 it is never full, because the smallest depth is 2.
//   P2: the length queue is never pushed and popped in the same cycle.
//   P3: the attribute queue holds at most ATTR_MAX entries.
// The only assumption is the reset in the first cycle. All inputs are free.
module dns_queue_chk #(parameter int CW = 4, parameter int AW = 3) (
  input wire clk, input wire rst_n, input wire len_push, input wire len_pop, input wire [CW-1:0] len_cnt, input wire [AW-1:0] attr_cnt
);
  logic first = 1'b1;
  always_ff @(posedge clk) first <= 1'b0;
  always_comb if (first) assume (!rst_n);
  always_ff @(posedge clk) if (rst_n && !first) begin
`ifdef LEN_MAX
    a_p1_len_max     : assert (len_cnt <= `LEN_MAX);
    a_p2_len_no_both : assert (!(len_push && len_pop));
`endif
`ifdef ATTR_MAX
    a_p3_attr_max    : assert (attr_cnt <= `ATTR_MAX);
`endif
  end
endmodule

bind m_vlsit_dns_wr_lane dns_queue_chk #(.CW (LPARA_LEN_CNT_W), .AW ($clog2(PARA_AXI_WR_OUTSTANDING_DEPTH + 1))) u_qchk (
  .clk (i_clk_axi), .rst_n (i_rst_n_axi), .len_push (w_len_push), .len_pop (i_beat_fire & ~reg_beat_busy), .len_cnt (w_len_cnt),
  .attr_cnt (u_beat.w_ent_cnt));
