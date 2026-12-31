// Internal checks of the AXI downsizer, attached with bind (verification code).
// SVA-003: slot range. COV-002: FSM states and transitions, queue states. Queue limits: no push when full, no pop when
// empty. Results are printed at the end of the simulation; "BIND FAIL" makes the run fail.
`timescale 1ns/1ps

module dns_fifo_chk #(parameter int DEPTH = 4) (
  input wire clk, input wire rst_n, input wire wr, input wire full, input wire rd, input wire empty
);
  int c_push, c_pop, c_full, c_empty, c_both, bad;
  int n, n_max;                 // entries now and the most entries of the run
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) n = 0;
    else begin
      n = n + int'(wr && !full) - int'(rd && !empty);
      if (n > n_max) n_max = n;
    end
  end
  always @(posedge clk) if (rst_n) begin
    if (wr) c_push++;
    if (rd) c_pop++;
    if (wr && rd) c_both++;
    if (full) c_full++;
    if (empty) c_empty++;
    if ((wr && full) || (rd && empty)) begin
      bad++;
      if (bad <= 3) $display("BIND FAIL @%0t %m: push when full or pop when empty", $time);
    end
  end
  final $display("COV-002 fifo %m push=%0d pop=%0d both=%0d full=%0d empty=%0d max=%0d of %0d", c_push, c_pop, c_both, c_full,
                 c_empty, n_max, DEPTH);
endmodule

module dns_beat_chk #(parameter int SW = 2) (
  input wire clk, input wire rst_n, input wire valid, input wire nxt, input wire [SW-1:0] first, input wire [SW-1:0] last
);
  int hit, bad;
  always @(posedge clk) if (rst_n) begin
    if (valid && nxt) begin
      hit++;
      if (!(first <= last)) begin bad++; $display("BIND FAIL @%0t %m: SVA-003 first slot above last slot", $time); end
    end
    if (nxt && !valid) begin bad++; $display("BIND FAIL @%0t %m: beat taken without an entry", $time); end
  end
  final $display("SVA-003 %m hits=%0d fails=%0d", hit, bad);
endmodule

module dns_fsm_chk (input wire clk, input wire rst_n, input wire [1:0] st, input wire [1:0] nx);
  int tr [16];
  always @(posedge clk) if (rst_n) begin
    tr[{st, nx}]++;
    if (st === 2'b11 || $isunknown(st)) $display("BIND FAIL @%0t %m: illegal FSM state", $time);
  end
  final $display("COV-002 fsm %m I>I=%0d I>0=%0d 0>0=%0d 0>I=%0d 0>1=%0d 1>1=%0d 1>I=%0d 1>0=%0d",
                 tr[0], tr[1], tr[5], tr[4], tr[6], tr[10], tr[8], tr[9]);
endmodule

bind m_vlsit_sfifo_1clk dns_fifo_chk #(.DEPTH (PARA_SFIFO_DEPTH)) u_chk (
  .clk (i_clk_fifo), .rst_n (i_rst_n_fifo), .wr (i_wr_en), .full (o_full), .rd (i_rd_en), .empty (o_empty));
bind m_vlsit_dns_beat_addr dns_beat_chk #(.SW (LPARA_SLOT_W)) u_chk (
  .clk (i_clk_axi), .rst_n (i_rst_n_axi), .valid (o_ent_valid), .nxt (i_beat_nxt), .first (o_slot_first), .last (o_slot_last));
bind m_vlsit_dns_burst_split dns_fsm_chk u_chk (
  .clk (i_clk_axi), .rst_n (i_rst_n_axi), .st (reg_fsm_split_current_state), .nx (w_fsm_split_nxt_state));
