# m_vlsit_axi_downsizer.sdc - constraints owned by the AXI downsizer (specification section 17.1)
# Applies to m_vlsit_axi4_downsizer and m_vlsit_axi3_downsizer (same clock port, one clock domain).
# Usage: set T_CLK_AXI <period in ns> before sourcing this file. The target of FREQ-001 is 1.0 ns.
# The IP needs no timing exception (REQ-PD-001): no false path, multicycle path, minimum or maximum delay,
# clock group, case analysis or disabled arc is allowed on a path of the IP.
# Set DNS_IO_BUDGET to 1 to apply the interface budgets of section 17.1.2 for a synthesis of the IP alone, and also
# DNS_AXI3 to 1 for m_vlsit_axi3_downsizer.
# In the SoC, the interface delays, the clock uncertainty and the transitions are owned by the SoC.

if {![info exists T_CLK_AXI]} {
  error "set T_CLK_AXI (clock period in ns) before sourcing m_vlsit_axi_downsizer.sdc"
}
if {$T_CLK_AXI <= 0} {
  error "T_CLK_AXI must be positive"
}

create_clock -name CLK_AXI -period $T_CLK_AXI [get_ports i_clk_axi]

if {[info exists DNS_IO_BUDGET] && $DNS_IO_BUDGET} {
  # Inputs: 60 percent of the period is used outside the IP.
  set_input_delay  -clock CLK_AXI -max [expr {0.60 * $T_CLK_AXI}] [get_ports {i_axi_* i_rst_n_axi}]
  set_input_delay  -clock CLK_AXI -min 0.0 [get_ports {i_axi_* i_rst_n_axi}]
  # Outputs: 60 percent outside, except the three S-side ready outputs with 20 percent.
  set_output_delay -clock CLK_AXI -max [expr {0.60 * $T_CLK_AXI}] [get_ports o_axi_*]
  set_output_delay -clock CLK_AXI -min 0.0 [get_ports o_axi_*]
  set_output_delay -clock CLK_AXI -max [expr {0.20 * $T_CLK_AXI}] \
    [get_ports {o_axi_awready o_axi_arready o_axi_wready}]
  # AXI3 top: the B routing starts at the inputs BID and BRESP (DP-009), 10 percent outside.
  if {[info exists DNS_AXI3] && $DNS_AXI3} {
    set_input_delay -clock CLK_AXI -max [expr {0.10 * $T_CLK_AXI}] [get_ports {i_axi_bid* i_axi_bresp*}]
  }
}
