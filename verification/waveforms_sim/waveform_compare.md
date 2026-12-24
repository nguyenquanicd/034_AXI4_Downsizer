# Waveform comparison

Written by `tests/compare_waves.py` from the dumps of `run_sim.py replay`. The replay also compares all outputs of the RTL with the cycle model in every cycle (`sim/results/replay.txt`).

| Waveform ID | Specification figure | Simulated waveform | Result | Note |
|---|---|---|---|---|
| WF-001 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf001_write_incr.svg | waveforms_sim/dns_wf001_write_incr.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-002 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf002_write_unaligned.svg | waveforms_sim/dns_wf002_write_unaligned.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-003 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf003_write_split256.svg | waveforms_sim/dns_wf003_write_split256.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-004 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf004_write_wrap.svg | waveforms_sim/dns_wf004_write_wrap.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-005 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf005_write_fixed.svg | waveforms_sim/dns_wf005_write_fixed.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-006 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf006_write_pass.svg | waveforms_sim/dns_wf006_write_pass.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-007 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf007_write_backpress.svg | waveforms_sim/dns_wf007_write_backpress.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-008 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf008_read_incr.svg | waveforms_sim/dns_wf008_read_incr.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-009 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf009_read_wrap_split.svg | waveforms_sim/dns_wf009_read_wrap_split.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-010 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf010_read_pass.svg | waveforms_sim/dns_wf010_read_pass.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-011 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf011_bresp_merge.svg | waveforms_sim/dns_wf011_bresp_merge.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-012 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf012_rresp_merge.svg | waveforms_sim/dns_wf012_rresp_merge.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-013 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf013_exclusive.svg | waveforms_sim/dns_wf013_exclusive.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-014 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf014_id_wait_full.svg | waveforms_sim/dns_wf014_id_wait_full.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-015 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf015_reset.svg | waveforms_sim/dns_wf015_reset.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-016 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf016_axi3_interleave.svg | waveforms_sim/dns_wf016_axi3_interleave.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-017 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf017_write_no_slice.svg | waveforms_sim/dns_wf017_write_no_slice.svg | MATCH | Every signal of the figure is equal in every cycle |
| WF-018 | ../../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures/dns_wf018_read_no_slice.svg | waveforms_sim/dns_wf018_read_no_slice.svg | MATCH | Every signal of the figure is equal in every cycle |
