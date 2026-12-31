# Engineer review ledger

Hashes are the first 12 digits of SHA-256. The waveforms were made before the run flag moved into `m_vlsit_dns_run_flag`. On 2026-12-31 they were made again and compared: from the first reset on, every signal that both versions have is equal in TEST-001 to TEST-019, and TEST-020 is identical. The waveform of TEST-013 holds only its first 300 cycles, so it does not show the lane tests that were added on 2026-12-31. Reviewer, date, findings and disposition are for the engineer. No human review has been done.

| Testcase | Source | Source hash | Run (configuration, seed) | Waveform | Waveform hash | Checks | Faults | Reviewer | Date | Findings | Disposition |
|---|---|---|---|---|---|---|---|---|---|---|---|
| TEST-001 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-001.vcd | bd8f49237810 | pass | 01 detected | pending | pending | pending | pending |
| TEST-002 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-002.vcd | f79bffcb316b | pass | 02 detected | pending | pending | pending | pending |
| TEST-003 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-003.vcd | 6a1150a7d4dd | pass | 03 detected | pending | pending | pending | pending |
| TEST-004 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-004.vcd | 8cdc352f8daf | pass | 04 detected | pending | pending | pending | pending |
| TEST-005 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-005.vcd | 3ef0145f1c97 | pass | 05 detected | pending | pending | pending | pending |
| TEST-006 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-006.vcd | 831af4564038 | pass | 06 detected | pending | pending | pending | pending |
| TEST-007 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-007.vcd | e83c57631a45 | pass | 07, 21 detected | pending | pending | pending | pending |
| TEST-008 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-008.vcd | 119b0e14acb3 | pass | 08 detected | pending | pending | pending | pending |
| TEST-009 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-009.vcd | 4471652d2c62 | pass | 09, 22 detected | pending | pending | pending | pending |
| TEST-010 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-010.vcd | 739490e55d7a | pass | 10 detected | pending | pending | pending | pending |
| TEST-011 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-011.vcd | 8443f3e4fa14 | pass | 11 detected | pending | pending | pending | pending |
| TEST-012 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-012.vcd | 4e933c4d5647 | pass | 12 detected | pending | pending | pending | pending |
| TEST-013 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI3-DEF seed 1 | waveforms_tests/TEST-013.vcd | 1f2d7e56cfd6 | pass | 13, 23, 24, 25 detected | pending | pending | pending | pending |
| TEST-014 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-014.vcd | 090984e9ab2a | pass | 14 detected | pending | pending | pending | pending |
| TEST-015 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-015.vcd | 0847957b2df7 | pass | 15 detected | pending | pending | pending | pending |
| TEST-016 | tests/dns_tests.svh | fec2379a5431 | EXT-A64-ID32 seed 1 | waveforms_tests/TEST-016.vcd | b61ab32ee80e | pass | 16 detected | pending | pending | pending | pending |
| TEST-017 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-BYP seed 1 | waveforms_tests/TEST-017.vcd | deb1084ca97e | pass | 17 detected | pending | pending | pending | pending |
| TEST-018 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-018.vcd | cdd87e48d579 | pass | 18 detected | pending | pending | pending | pending |
| TEST-019 | tests/dns_tests.svh | fec2379a5431 | CFG-AXI4-DEF seed 1 | waveforms_tests/TEST-019.vcd | 87b54967f7c1 | pass | 19 detected | pending | pending | pending | pending |
| TEST-020 | tests/tb_dns_split.sv | 5c4e4e00cb68 | split seed 1 | waveforms_tests/TEST-020.vcd | 1722864b861a | pass | 20 detected | pending | pending | pending | pending |
