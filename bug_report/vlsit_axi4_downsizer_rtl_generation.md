# AXI4 Downsizer - Bug Report - rtl_generation

| Item | Value |
|---|---|
| Document | `bug_report/vlsit_axi4_downsizer_rtl_generation.md` |
| IP | AXI4 Downsizer |
| Top module and RTL baseline | m_vlsit_axi4_downsizer and m_vlsit_axi3_downsizer; first RTL, commit 8d7d210 |
| Version | 1 |
| Date | 2026-12-24 |
| Author | Claude Opus 5.6 (AI agent) |
| Evidence documents | `verification/sim/results/`, `verification/dv_spec.md`, specification 0.2 |

**How to read this report.** It holds the bugs found by the step `rtl_generation`. Each bug has one table and appears in no other step report. The overall report in the `spec/` folder lists the bugs of all steps with their history. The author fills the analysis rows, writes `Pending` in `Engineer Confirmation` and leaves `Engineer`, `Date` and `Resolution` empty; only the engineer who decides fills them.

Allowed `Engineer Confirmation` values: `Pending` (author), `Fix RTL`, `Fix SDC`, `Fix setup`, `Update document`, `Waive`, `Need more info`.

Allowed `Classification` values: `RTL defect`, `Specification defect`, `Specification ambiguity`, `Constraint defect`, `Testbench defect`, `Tool or flow issue`, `Not a defect`.

Allowed `Status` values: `Open`, `Fixed - awaiting regression`, `Closed`.

## 1. Index

| Bug ID | Title | Severity | Classification | Proposed action | Engineer Confirmation | Status |
|---|---|---|---|---|---|---|
| BUG-001 | Repeat counter wraps below 0 after a WRAP of two segments | Critical | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-002 | AXI4 write data can leave before their AWVALID when AWREADY is low | High | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-003 | AXI3 WREADY accepts one beat without a pending write | Medium | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-004 | AXI3 write path stops when a subordinate wants the complete burst before AWREADY | Medium | Specification ambiguity | Fix RTL | Fix RTL | Closed |

## 2. Summary

| Item | Count |
|---|---|
| Bugs | 4 |
| Critical | 1 |
| High | 1 |
| Medium | 2 |
| Low | 0 |
| Pending confirmation | 0 |
| Engineer confirmed | 4 |
| Closed | 4 |

## 3. Bugs

### BUG-001 Repeat counter wraps below 0 after a WRAP of two segments

| Field | Value |
|---|---|
| ID | BUG-001 |
| Title | Repeat counter wraps below 0 after a WRAP of two segments |
| Source ID | none |
| Found on | 2026-12-24 |
| Level | block |
| Found by | C01, C02 (address, length and number of bursts) |
| Testcase | TEST-007, CFG-AXI4-DEF |
| Seed | 1, 2, 3 |
| Log | `verification/sim/results/mutants.txt` fault 21 (the first failing log was not kept) |
| Reproduction | `python tests/run_mutants.py` puts the old condition back as fault 21 |
| Symptom | The second segment of a long WRAP was not the last one. The splitter sent more bursts than the request has |
| Expected | One or two INCR segments and then the next request (REQ-FUNC-006) |
| Root-cause analysis | The reload of the chunk loop also counted down the repeat counter when it was already 0. After the first segment the counter became all ones, so `w_rep_last` was 0 at the end of the second segment. Now the counter stops at 0: `rtl/common/m_vlsit_dns_burst_split.sv:325` |
| Evidence | `verification/sim/results/mutants.txt` fault 21: TEST-007 passes without the fault and fails with it for three seeds |
| Classification | RTL defect |
| Confidence | FACT |
| Severity | Critical: wrong writes and reads for every WRAP above 16 narrow beats that does not start at its container |
| Proposed action | Fix RTL: applied before delivery. TEST-007 fails before and passes after |
| Conclusion | The counter must not count below 0. The fix is one condition and does not change the timing of other bursts |
| Engineer Confirmation | Fix RTL |
| Engineer | User (decision in chat) |
| Date | 2026-12-25 |
| Resolution | Fix confirmed. It is in the RTL that passed the regression of 2026-12-25 (`verification/sim/results/regression.txt`, 54 of 54 runs). Fail before, pass after: `verification/sim/results/mutants.txt` fault 21. Commit 8d7d210 |
| Status | Closed |

### BUG-002 AXI4 write data can leave before their AWVALID when AWREADY is low

| Field | Value |
|---|---|
| ID | BUG-002 |
| Title | AXI4 write data can leave before their AWVALID when AWREADY is low |
| Source ID | none |
| Found on | 2026-12-24 |
| Level | block |
| Found by | C05 (SVA-005) |
| Testcase | TEST-009, CFG-AXI4-DEF |
| Seed | 1, 2, 3 |
| Log | `verification/sim/results/mutants.txt` fault 09 (the first failing log was not kept) |
| Reproduction | `python tests/run_mutants.py` puts the old rule back as fault 09 |
| Symptom | With AWREADY low, WVALID of a burst rose while its address was still in the skid register of the AW slice |
| Expected | WVALID never comes before the AWVALID of the same burst (REQ-FUNC-015) |
| Root-cause analysis | The length of a burst was queued when the lane offered it. With a blocked slice, the burst went to the skid register, which is not visible at the output, but its beats could already start. Now a burst is offered only while the slice can take it, and the newest length waits while it is hidden: `rtl/common/m_vlsit_dns_wr_path.sv:362`, `rtl/common/m_vlsit_dns_wr_lane.sv:192` |
| Evidence | `verification/sim/results/mutants.txt` fault 09: TEST-009 C05 fails with the fault for three seeds |
| Classification | RTL defect |
| Confidence | FACT |
| Severity | High: a subordinate that expects the address first can lose or misplace data |
| Proposed action | Fix RTL: applied before delivery. The specification has the rule as DEC-015. TEST-009 fails before and passes after |
| Conclusion | The slice depth was not part of the push rule. The cycle model had the same gap and was corrected in the same way |
| Engineer Confirmation | Fix RTL |
| Engineer | User (decision in chat) |
| Date | 2026-12-25 |
| Resolution | Fix confirmed. It is in the RTL that passed the regression of 2026-12-25 (`verification/sim/results/regression.txt`, 54 of 54 runs). Fail before, pass after: `verification/sim/results/mutants.txt` fault 09. Commit 8d7d210 |
| Status | Closed |

### BUG-003 AXI3 WREADY accepts one beat without a pending write

| Field | Value |
|---|---|
| ID | BUG-003 |
| Title | AXI3 WREADY accepts one beat without a pending write |
| Source ID | none |
| Found on | 2026-12-24 |
| Level | block |
| Found by | C13 (SVA-004) |
| Testcase | TEST-014, CFG-AXI3-DEF; now also directed in TEST-009 |
| Seed | 2 |
| Log | `verification/sim/results/mutants.txt` fault 22 (the first failing log was not kept) |
| Reproduction | `python tests/run_mutants.py` puts the old rule back as fault 22 |
| Symptom | WREADY was 1 for a beat although no accepted AW had a beat left |
| Expected | WREADY is 0 while no accepted write needs a beat (REQ-FUNC-014) |
| Root-cause analysis | The W input stage of the AXI3 top looked at the pending beats of the lanes, but the beat that left the stage in the same cycle still counted as pending. Now the lane also reports if another beat follows: `rtl/common/m_vlsit_dns_wr_path.sv:288` and `:290`, `rtl/common/m_vlsit_dns_beat_addr.sv:92` |
| Evidence | `verification/sim/results/mutants.txt` fault 22: TEST-009 C13 fails with the fault for three seeds |
| Classification | RTL defect |
| Confidence | FACT |
| Severity | Medium: the early beat waits in the input stage and is not lost, but the documented rule is broken |
| Proposed action | Fix RTL: applied before delivery. The specification has the rule as DEC-016. A case with late AW was added to TEST-009, because TEST-014 alone found the fault only by chance |
| Conclusion | The pending rule missed the beat in motion. WF-016 shows WREADY low in one more cycle |
| Engineer Confirmation | Fix RTL |
| Engineer | User (decision in chat) |
| Date | 2026-12-25 |
| Resolution | Fix confirmed. It is in the RTL that passed the regression of 2026-12-25 (`verification/sim/results/regression.txt`, 54 of 54 runs). Fail before, pass after: `verification/sim/results/mutants.txt` fault 22. Commit 8d7d210 |
| Status | Closed |

### BUG-004 AXI3 write path stops when a subordinate wants the complete burst before AWREADY

| Field | Value |
|---|---|
| ID | BUG-004 |
| Title | AXI3 write path stops when a subordinate wants the complete burst before AWREADY |
| Source ID | none |
| Found on | 2026-12-24 |
| Level | block |
| Found by | C19 (no progress for 5000 cycles) |
| Testcase | TEST-018, AXI3 configurations, with the subordinate mode `aw_after_w = 1` |
| Seed | several, not kept |
| Log | not kept; the random tests now use the mode `aw_after_w = 2` |
| Reproduction | TEST-013 on the unmodified RTL with CFG-AXI3-DEF and CFG-AXI3-IL4, seeds 1 to 3: `python tests/run_sim.py one CFG-AXI3-DEF --test 13 --seed 1`. The test sets `aw_after_w = 1` |
| Symptom | The M-side AW of burst A waits for AWREADY. The W stage holds a beat of ID B, whose burst cannot be offered yet. No channel moves |
| Expected | REQ-FUNC-015 and REQ-FUNC-022 are kept, and the transfer finishes |
| Root-cause analysis | `rtl/common/m_vlsit_dns_wr_path.sv` before the fix: a burst was opened as soon as its first beat was in the W stage, while its other beats were still on the S side. The M side has one AW channel. When AWREADY for burst A needs all data of A, an interleaved beat of B sits in the W stage in front of the data of A, and B cannot show its AW because A occupies the channel |
| Evidence | `bug_fix/BUG-004/runs.json`: before_CFG-AXI3-DEF_t13_s1 to s3 and before_CFG-AXI3-IL4_t13_s1 to s3 FAIL (HANG); the after_ runs with the same configurations and seeds PASS; 75 of 75 runs after the fix PASS. Full regression 54 of 54, fault 23 detected with 2 of 3 seeds (`verification/sim/results`) |
| Classification | Specification ambiguity |
| Confidence | FACT |
| Severity | Medium: only the AXI3 top with interleaved write data and such a subordinate. The AXI4 top is not affected |
| Proposed action | Fix RTL: a buffer of 16 M-side beats for each lane when the interleave depth is above 1. A burst opens when all its beats are inside the IP (DEC-018, specification 0.3) |
| Conclusion | IHI 0022 A3.3.1 lets a subordinate wait for WVALID before AWREADY. With the fix, the data of an open burst never wait for the S side, so also a wait for the complete burst cannot stop the write path. Cost in the default AXI3 configuration: 1,179 more flops and the time to collect one burst |
| Engineer Confirmation | Fix RTL |
| Engineer | User (decision in chat) |
| Date | 2026-12-25 |
| Resolution | 2026-12-25, first decision: "Giữ nguyên RTL" (DEP-003). Changed the same day: "Approve the fix", option A of `bug_fix/BUG-004/fix_plan.md`. RTL, tests and specification 0.3 are changed. Commit aabe621 on branch fix/bug-004. Runs before_CFG-AXI3-DEF_t13_s1 FAIL, after_CFG-AXI3-DEF_t13_s1 PASS |
| Status | Closed |

## 4. Closing rules

- `Fix RTL`: the bug closes when the Resolution names the commit and the run IDs of the test failing before and passing after the fix.
- `Fix SDC`, `Fix setup`: the bug closes when the Resolution names the commit and the run or report that is clean after the change.
- `Update document`: the bug closes when the Resolution names the document and its new revision.
- `Waive`: the bug closes when the Resolution names the waiver ID with its reason, risk and the condition that would reopen it.
- `Need more info`: the bug stays open; the Resolution states the question and to whom it was asked.
