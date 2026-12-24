/*
 * Project      : VLSIT AXI4 Downsizer RTL
 * Author       : Nguyen Quan and Claude Opus 5.6 (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-24
 * Description  : Optional register slice of one AXI channel for the AXI downsizer (module
 *                specification M06). Enabled: an output register and a skid register, so that a
 *                beat leaves one cycle after it arrives, one beat for each cycle can pass, and
 *                every output is a register. Disabled: the two sides are connected by wires, and
 *                the ready output also needs the run flag. The payload registers have no reset;
 *                they are used only while their valid flag is 1 (SEQ-04). i_run is not used when
 *                the slice is enabled, and the clock and reset are not used when it is disabled.
 */
`timescale 1ns/1ps
module m_vlsit_dns_slice #(
  // Parameter Description: width of the payload.
  // Parameter values: 1 or more; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_DATA_W = 32,
  // Parameter Description: selects the register slice (1) or wires (0).
  // Parameter values: 0 or 1; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_SLICE_EN = 1
) (
  // Clock and reset
  input  wire                    i_clk_axi,
  input  wire                    i_rst_n_axi,

  // Run flag of the top
  input  wire                    i_run,

  // Input beat
  input  wire                    i_up_valid,
  output logic                   o_up_ready,
  input  wire  [PARA_DATA_W-1:0] i_up_data,

  // Output beat
  output logic                   o_dn_valid,
  input  wire                    i_dn_ready,
  output logic [PARA_DATA_W-1:0] o_dn_data
);

  if (PARA_SLICE_EN != 0) begin : gen_slice
    // Internal signal declarations
    logic                   reg_up_ready;
    logic                   reg_dn_valid;
    logic [PARA_DATA_W-1:0] reg_dn_data;
    logic                   reg_skid_valid;
    logic [PARA_DATA_W-1:0] reg_skid_data;
    logic                   w_up_fire;
    logic                   w_dn_free;
    logic                   w_skid_valid_nxt;

    // Output mapping: every output is a register.
    assign o_up_ready = reg_up_ready;
    assign o_dn_valid = reg_dn_valid;
    assign o_dn_data  = reg_dn_data;

    // Input control: a beat arrives on the handshake. It goes to the skid register when the output
    // register is blocked. The skid register empties as soon as the output register can load.
    assign w_up_fire        = i_up_valid & reg_up_ready;
    assign w_dn_free        = ~reg_dn_valid | i_dn_ready;
    assign w_skid_valid_nxt = ~w_dn_free & (reg_skid_valid | w_up_fire);

    // Flags: control state, reset to 0. Ready is 1 exactly while the skid register is empty, and 0
    // from the reset to the first clock edge.
    always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_flag
      if (!i_rst_n_axi) begin
        reg_up_ready   <= 1'b0;
        reg_dn_valid   <= 1'b0;
        reg_skid_valid <= 1'b0;
      end else begin
        reg_up_ready   <= ~w_skid_valid_nxt;
        reg_skid_valid <= w_skid_valid_nxt;
        if (w_dn_free)
          reg_dn_valid <= reg_skid_valid | w_up_fire;
      end
    end

    // Output payload: the skid register is older than the input and goes first. Resetless, used
    // only while reg_dn_valid is 1.
    always_ff @(posedge i_clk_axi) begin : p_ff_dn_data
      if (w_dn_free)
        reg_dn_data <= reg_skid_valid ? reg_skid_data : i_up_data;
    end

    // Skid payload: follows the input while ready is 1. Resetless, used only while reg_skid_valid
    // is 1.
    always_ff @(posedge i_clk_axi) begin : p_ff_skid_data
      if (reg_up_ready)
        reg_skid_data <= i_up_data;
    end
  end else begin : gen_wire
    // Slice disabled: wires. The run flag keeps ready at 0 until the first clock edge after reset.
    assign o_up_ready = i_dn_ready & i_run;
    assign o_dn_valid = i_up_valid;
    assign o_dn_data  = i_up_data;
  end

endmodule
