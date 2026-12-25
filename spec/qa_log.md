# Question and answer log

All answers were given by the user in the chat on 2026-12-24. (R) marks the recommended option.

| Round | Question | Answer | Recorded as |
|---|---|---|---|
| 1 | Framework: naming, clock, reset, widths, register slices | As `014_AXI4_Upsizer`, but with optional slices | DEC-001, DEC-002, DEC-004 |
| 1 | Profiles | AXI4, and AXI3 with write data interleaving | DEC-008 |
| 1 | Transactions with different IDs | Wait when the ID changes (R) | DEC-005 |
| 1 | Frequency and logic depth | 1 GHz, fewer than 10 levels | DEC-003 |
| 2 | WRAP and FIXED | Full support (R) | DEC-006 |
| 2 | Exclusive access | Keep the lock when the result is one burst (R) | DEC-007 |
| 2 | Applications of section 1.4 | Both proposed sets, A and B | ASM-003 |
| 2 | Waveform plan | The 16 proposed waveforms and two with slices disabled | DEC-014 |
| 3 | Specification 0.1 | Approved on 2026-12-24 with the request to write the RTL | DEC-015 to DEC-017 were added while the RTL was written and confirmed on 2026-12-25 |
| 4 | AXI3 subordinate that waits for the complete burst before AWREADY (BUG-004) | First answer: keep the RTL and accept the integration limit, 2026-12-25 | DEP-003 |
| 5 | Fix BUG-004 | Fix plan option A approved on 2026-12-25: a buffer of one burst for each lane, always present when the interleave depth is above 1 | DEC-018, which replaces DEP-002 and DEP-003 |
| 6 | Run flag in the tops (rules HIE-02 and R-089) | Plan approved on 2026-12-25: move it into one new child module, m_vlsit_dns_run_flag (R) | DEC-019, REQ-RTL-001 |

Decisions made by the author without a question: DEC-009 to DEC-013, and the lane exception to DEC-005 that is part of DEC-008. They are open to change.
