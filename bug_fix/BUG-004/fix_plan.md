# Fix plan - BUG-004

Status: waiting for approval. No project RTL has been changed. All prototype results come from a scratch copy.

| Item | Value |
|---|---|
| Root cause | `rtl/common/m_vlsit_dns_wr_path.sv:329`: a lane opens a burst when its first beat is in the W stage, before the rest of the burst has arrived. The burst then holds the only M-side AW channel. If AWREADY needs the complete burst and the next S-side beat has another ID, that beat stays in the W stage (`:385`) because its own burst cannot open (`w_aw_empty`, `:321`). The missing beats of the first burst are behind it |
| Why control logic is not enough | The missing beats are behind the blocking beat on the S-side W channel. The IP must store the blocking beat to reach them |
| Reproduction | TEST-013 with a new case: 2 to IL_DEPTH interleaved IDs, AWREADY only after the complete burst. It stops in 6 of 6 runs (CFG-AXI3-DEF and CFG-AXI3-IL4, seeds 1 to 3), `runs.json` |

## Change

1. With PARA_AXI_WR_INTERLEAVE_DEPTH above 1, each lane gets a buffer of 16 narrow beats (data and strobes). It reuses `m_vlsit_sfifo_1clk`. 16 beats is the longest AXI3 burst.
2. The W stage writes its narrow beats into the buffer of their lane. It no longer waits for an open burst.
3. A lane may open a burst only when the complete burst is in its buffer, including a beat that enters in the same cycle.
4. One burst is sent at a time. A round-robin choice selects the lane when several are ready.
5. `m_vlsit_dns_wr_lane` gets one output that tells that a burst is waiting and that its queues have room.
6. The AXI4 top, and the AXI3 top with interleave depth 1, keep the present path.

Why it cannot stop: a burst on the M side already has all its data in the IP, so it always finishes. A full buffer always holds one complete burst, so it can always be emptied.

## Requirement clauses

| Clause | Verdict |
|---|---|
| REQ-FUNC-015 AWVALID not after the first W beat | Kept |
| REQ-FUNC-015 WVALID does not wait for AWREADY | Kept |
| REQ-FUNC-022 beat goes to the lane of its WID, WID on the M side | Kept |
| REQ-FUNC-022 AW only when the W stage holds the first beat | Changes: AW only when the buffer holds the complete burst |
| REQ-FUNC-022 first data beats follow the address order | Kept; check C06 passes |
| REQ-FUNC-014, 021, 023 | Kept |
| REQ-PERF-002 at most one lost cycle for each burst | Kept; check C24 passes with the prototype |
| REQ-PERF-003 latency table | Changes for AXI3 writes with interleave depth above 1 |

## Similar-bug sweep

| Place | Result |
|---|---|
| AXI4 write path, `m_vlsit_dns_wr_path.sv:361` | Not a defect: one lane, and W data follow the AW order |
| AXI3 with interleave depth 1 | Not expected to stop: no beat of another ID can be in between. The plan adds EXT-AXI3-IL1 to the test to confirm it |
| Read path | Not a defect: one ID at a time, and no data before the address |

## Measured with the prototype

| Item | Present RTL | Prototype |
|---|---|---|
| New TEST-013 case | Stops, 6 of 6 | Does not stop, 9 of 9 (three configurations) |
| TEST-009 and TEST-018 (random, also with AWREADY after the complete burst) | not run with this wait | 18 of 18 pass |
| Flops, AXI3 default | 1920 | 3097 |
| Logic depth, limit 9 | 8 | 9 |
| First W beat to AWVALID, burst of 8 beats | 3 cycles | 10 cycles |

TEST-013 and TEST-015 still report failures on the prototype, from two checks only:

- C23 compares with the present latency table.
- C26 counts the IDs in flight at the M-side address, which now appears later.

Both checks must follow the new specification. No data, order or protocol check failed.

## Side effects

| Effect | Risk | Mitigation |
|---|---|---|
| 1177 more flops in the default AXI3 configuration. The buffers need lanes x 16 x (M + M/8) flops: 73,728 for 8 lanes and M = 512 | Area | Use interleave depth 1 when the manager does not interleave |
| Latency of a write burst grows with its length, about beats + 2 cycles to AWVALID | Slower single writes | None; it follows from storing the burst |
| The M side no longer sends interleaved write data | None known | Removes the condition DEP-002 on the subordinate |
| Logic depth 9, no margin to the limit | Timing | Measure again on the final RTL, also for 8 lanes |

## Behavior choice for the engineer

- **A (recommended):** the buffer is always present when the interleave depth is above 1. The deadlock cannot be configured back in.
- **B:** a new parameter can remove the buffer to save flops and latency. DEP-003 stays valid for that setting, and each AXI3 configuration needs a second verification.

## Verification

At most five testcases: TEST-009, TEST-013, TEST-015, TEST-017 and TEST-018, on CFG-AXI3-DEF, CFG-AXI3-IL4, CFG-AXI3-BYP, CFG-MAX-AXI3 and EXT-AXI3-IL1, seeds 1 to 3. The new TEST-013 case fails on the present RTL. Lint and parameter elaboration run for both tops.

The write path of the AXI3 top changes, so the full regression, the replay against the cycle model and the fault detection should run again as a separate step before release.

## Files to change

- RTL: `m_vlsit_dns_wr_path.sv`, `m_vlsit_dns_wr_lane.sv`
- Testbench: `dns_tests.svh` (new case, C26), `tb_dns.sv` (C23, AWREADY mode in random tests), `run_mutants.py` (a fault for this bug)
- Model: `dns_cycle_model.py`, replay vectors, WF-016 and the module waveforms of M01
- Specification 0.3: REQ-FUNC-022, latency table, area and depth tables, DEP-002, DEP-003, new decision, M01, M02, block diagrams
- `README.md`, `verification/dv_spec.md`, bug report (decision changes from `Update document` to `Fix RTL`, status back to `Open` until the fix is committed)
