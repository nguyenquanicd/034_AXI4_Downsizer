# Synthesizable RTL of the AXI downsizer. Paths are relative to this file.
# Select the top at the tool invocation: m_vlsit_axi4_downsizer or m_vlsit_axi3_downsizer.
# Shared cells of 000_Common that are also needed: rtl_lib/m_vlsit_tie.sv and, with the macro
# VLSIT_SYNTHESIS, rtl_cells/VLSIT_CELL_TIEH.sv and rtl_cells/VLSIT_CELL_TIEL.sv.
common/m_vlsit_sfifo_1clk.sv
common/m_vlsit_dns_run_flag.sv
common/m_vlsit_dns_slice.sv
common/m_vlsit_dns_beat_addr.sv
common/m_vlsit_dns_burst_split.sv
common/m_vlsit_dns_wr_lane.sv
common/m_vlsit_dns_wr_path.sv
common/m_vlsit_dns_rd_path.sv
axi4/m_vlsit_axi4_downsizer.sv
axi3/m_vlsit_axi3_downsizer.sv
