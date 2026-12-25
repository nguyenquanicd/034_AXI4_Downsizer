/*
 * Project      : VLSIT AXI4 Downsizer RTL
 * Author       : Nguyen Quan and Claude Opus 5.6 (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-25
 * Description  : Run flag of the AXI downsizer (module specification M07). One register that is 0
 *                in reset and 1 from the first clock edge after the release. The write path and
 *                the read path use it to keep every ready output at 0 until then (REQ-IF-004).
 */
`timescale 1ns/1ps
module m_vlsit_dns_run_flag (
  // Clock and reset
  input  wire  i_clk_axi,
  input  wire  i_rst_n_axi,

  // Run flag
  output logic o_run
);

  // Internal signal declarations
  logic reg_run;

  // Output mapping: the output is a register.
  assign o_run = reg_run;

  // Run flag, set once and cleared only by the reset by design: 0 in reset, 1 from the first clock
  // edge after the release.
  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_run
    if (!i_rst_n_axi)
      reg_run <= 1'b0;
    else
      reg_run <= 1'b1;
  end

endmodule
