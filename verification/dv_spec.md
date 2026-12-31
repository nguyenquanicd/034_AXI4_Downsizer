# AXI4 Downsizer - Design Verification Specification

| Item | Value |
|---|---|
| Document | dv_spec.md |
| IP | AXI4 Downsizer, tops m_vlsit_axi4_downsizer and m_vlsit_axi3_downsizer, folder 034_AXI4_Downsizer |
| Version | 0.5 |
| Issue | as-built (after a regression) |
| Date | 2026-12-31 |
| Status | Draft for engineering review. No part of this document is a sign-off. |
| Author | Claude Opus 5.6 (AI agent) |
| Companion documents | sim/results/*.txt, waveforms_sim/waveform_compare.md, review_ledger.md, ../bug_report/vlsit_axi4_downsizer_rtl_generation.md |
| Diagram source | docs/figures/dv_env.drawio, docs/figures/dv_structure.drawio |

**How to read this document.** Every number comes from a file in `sim/results/` or from the specification version 0.4. Paths are relative to `verification/` unless they start with `rtl/` or `spec/`. Sections 1 to 8 describe the environment and the method, sections 9 to 11 give the tests and results, sections 12 and 13 list the gaps. The environment was written together with the RTL, so there was no separate design issue of this document.

## 1. Introduction

### 1.1 Purpose

This document lets an engineer who has not seen the code judge if a passing test means a correct downsizer.

### 1.2 Scope

In scope: the files of `rtl/filelist.f`, both tops, the 18 configurations of section 4.4, simulation, protocol checks, fault detection and the comparison with the cycle model.

Out of scope: the formal plan of specification 15.4 (only the limits of the AXI3 write queues were checked, gap G2), gate-level simulation (no netlist, G3), power and X-propagation (two-state simulator, G1), clock-domain crossing (one clock).

### 1.3 References

| Key | Document |
|---|---|
| AXI | IHI 0022 Issue H.c, sections A3, A5, A7 |
| HDS | spec/VLSIT_AXI4_DOWNSIZER_HDS/VLSIT_AXI4_DOWNSIZER_HDS.md version 0.4, sections 4, 10, 12, 15 and 19 |
| PLAN | Test plan in section 15.2 of the HDS |

### 1.4 Abbreviations

| Term | Meaning |
|---|---|
| DUT | Design under test: one instance of a top module |
| S side, M side | Wide and narrow side of the downsizer |
| R | Ratio of the widths, S / M |
| BFM | Bus functional model |
| FSM | Finite-state machine |

### 1.5 DUT boundary (R-298)

| Item | Value | Source |
|---|---|---|
| Top module and parameters | m_vlsit_axi4_downsizer (PROFILE 4) or m_vlsit_axi3_downsizer (PROFILE 3), parameters of section 4.4 | `env/tb_dns.sv` |
| Inside the DUT | All modules of the file list and m_vlsit_tie | `rtl/filelist.f` |
| Modelled by the environment | AXI manager on the S side, AXI subordinate with memory on the M side | `env/tb_dns.sv` |
| Clocks and resets at the boundary | i_clk_axi, 100 MHz in simulation; i_rst_n_axi, active low, released synchronously | `env/tb_dns.sv` |

### 1.6 Superseded documents (R-297)

| Earlier document | What it held | Replaced by section |
|---|---|---|
| None | No earlier document exists | Not applicable |

## 2. Verification strategy

### 2.1 Goals

1. Every byte of a transfer reaches the right address, and no other byte changes.
2. Every M-side burst has the length, type and attributes that the specification gives.
3. Both sides follow the AXI protocol under every combination of stalls.
4. Latency and throughput equal sections 10.3 and 13 of the specification.
5. Each test finds at least one fault that it is written for.

### 2.2 Levels

| Level | Scope | Location | Simulator or tool | Oracle |
|---|---|---|---|---|
| 0 Model | Cycle model against the AXI address rules | models/check_model.py | Python 3 | Byte addresses of IHI 0022 A3.4 |
| 1 Unit | Splitter | tests/tb_dns_split.sv | Verilator | dns_ref_pkg |
| 2 Block | Both tops | env/tb_dns.sv | Verilator | dns_ref_pkg, scoreboard, assertions |
| 2 Block | Both tops, every cycle | tests/tb_dns_replay.sv | Verilator | Cycle model |
| Formal | Limits of the AXI3 write queues | tests/run_formal.py | SymbiYosys | Properties of tests/dns_queue_chk.sv |
| Qualification | 25 faults in the RTL | tests/run_mutants.py | Verilator | The test must fail |

### 2.3 Principles

- **Independent oracles.** `dns_ref_pkg` works with byte addresses, the RTL with a closed form. The author is the same; see section 8.7.
- **The tools judge, not the author.** `run_sim.py` reads the logs and gives the verdict.
- **Fail before, pass after.** BUG-001 to BUG-003 are faults 21, 09 and 22 of `sim/results/mutants.txt`.
- **Evidence is kept.** Result tables and waveforms are in the project. The logs are in the work folder and are not in Git.
- **Time and resource budget.** One build takes about 1 minute and one run some seconds.

### 2.4 Method allocation

| Feature group (specification) | Unit level | Block / system level | Reference model | Monitor or assertion checks | Status of the method |
|---|---|---|---|---|---|
| Burst conversion | TEST-020 | TEST-001 to TEST-008 | dns_ref_pkg | C01, C02, AXI-16 to AXI-25 | Measured |
| Write data and strobes | none planned | TEST-001 to TEST-005, TEST-009 | dns_ref_pkg | C03 to C05, C13 | Measured |
| Read data | none planned | TEST-003, TEST-004, TEST-006 to TEST-008 | dns_ref_pkg | C07 to C10 | Measured |
| Responses | none planned | TEST-012 | dns_ref_pkg | C09, C11, C12 | Measured |
| Exclusive access | TEST-020 | TEST-010 | dns_ref_pkg | AXI-34, AXI-35 | Measured |
| AXI3 interleaving | none planned | TEST-013, TEST-018 | dns_ref_pkg | C06, C25, C26 | Measured |
| Latency and throughput | none planned | TEST-015, TEST-017, replay | cycle model | C23, C24 | Measured |
| Handshake proof | none planned | none planned | none | SVA-002, SVA-003, SVA-010 | Not implemented (formal) |

### 2.5 Goals that drive the environment

| Goal | Value | Source |
|---|---|---|
| DUT interfaces and protocols | AXI4 or AXI3, subordinate and manager | HDS section 6 |
| Reference model | SystemVerilog package and Python cycle model, both new | HDS section 15.1 |
| Vertical reuse | The checkers can be bound in a larger design | `tests/dns_axi_chk.sv` |
| Horizontal reuse | The protocol checker comes from 014_AXI4_Upsizer | `tests/dns_axi_chk.sv` |
| Configurations to cover | 18 | `tests/run_sim.py` |
| Expected number of testcases | 20 | HDS section 15.2 |
| Tools and licenses available | Verilator of the OSS CAD Suite, g++, Python 3 | `tests/run_sim.py` |
| Schedule and team skill | Not stated by the user | unknown |

### 2.6 Traceability (R-305)

The table is built from section 19 of the specification and from the headers of the tests. The last column comes from:

```powershell
python tests/run_sim.py regress --seeds 1,2,3 --out sim/results/regression.txt
```

| Requirement | Testcases | Checks (assertion IDs, scoreboard, check calls) | Coverage bins | Latest result |
|---|---|---|---|---|
| REQ-FUNC-001 | TEST-018 | C18, C03, C07 | none planned | pass |
| REQ-FUNC-002 | TEST-001, TEST-005 | C01, C02, S01 to S10 | none planned | pass |
| REQ-FUNC-003 | TEST-005, TEST-008 | C01, C02, S01 to S10 | none planned | pass |
| REQ-FUNC-004 | TEST-001, TEST-002, TEST-006 | C01, C02, S01 to S10 | COV-001 | pass |
| REQ-FUNC-005 | TEST-003 | C01, C02, S01 to S10 | COV-001 | pass |
| REQ-FUNC-006 | TEST-007 | C01, C02, S01 to S10 | COV-001 | pass |
| REQ-FUNC-007 | TEST-004 | C01, C02, S01 to S10 | COV-001 | pass |
| REQ-FUNC-008 | TEST-006, TEST-013 | C01, C02, S01 to S10 | COV-001 | pass |
| REQ-FUNC-009 | TEST-018 | C01, C02, S01 to S10 | none planned | pass |
| REQ-FUNC-010 | TEST-018 | C01, C02, S01 to S10 | none planned | pass |
| REQ-FUNC-011 | TEST-010 | C01, C02, S01 to S10 | none planned | pass |
| REQ-FUNC-012 | TEST-002, TEST-005, TEST-008 | dns_beat_chk | COV-001 | pass |
| REQ-FUNC-013 | TEST-001, TEST-002 | C04, C13, AXI-26 | none planned | pass |
| REQ-FUNC-014 | TEST-009 | C04, C13, AXI-26 | none planned | pass |
| REQ-FUNC-015 | TEST-009 | C05 | none planned | pass |
| REQ-FUNC-016 | TEST-006, TEST-012 | C09, C10, AXI-27 | none planned | pass |
| REQ-FUNC-017 | TEST-018 | C01 to C18, C19 | none planned | pass |
| REQ-FUNC-018 | TEST-012 | C11, C12, AXI-29 | none planned | pass |
| REQ-FUNC-019 | TEST-011 | C14 to C17, C25 | COV-002 | pass |
| REQ-FUNC-020 | TEST-011 | C14 to C17, C25 | none planned | pass |
| REQ-FUNC-021 | TEST-013 | C14 to C17, C25 | COV-004 | pass |
| REQ-FUNC-022 | TEST-013 | C06 | COV-004 | pass |
| REQ-FUNC-023 | TEST-013 | C03, C06, C25, C26, C01, C04, C05, C11, C18, C19 | none planned | pass |
| REQ-FUNC-024 | TEST-013, TEST-018 | C03, C06, C25, C26, C01, C04, C05, C11, C18, C19 | none planned | pass |
| REQ-IF-001 | TEST-018 | AXI-01 to AXI-10 | none planned | pass |
| REQ-IF-002 | TEST-009 | AXI-01 to AXI-10 | none planned | pass |
| REQ-IF-003 | TEST-019 | C22, C01 to C05, C07 to C13, C18, C19 | none planned | pass |
| REQ-IF-004 | TEST-014 | C20, AXI-11 to AXI-15, AXI-30, AXI-33 | none planned | pass |
| REQ-IF-005 | TEST-017 | C23, C24, C01 to C05, C07 to C13, C18, C19 | none planned | pass |
| REQ-CLK-001 | none, see 12.2 | Inspection (Inspection) | none planned | see 11 |
| REQ-RESET-001 | TEST-014 | C20, AXI-11 to AXI-15, AXI-30, AXI-33 | none planned | pass |
| REQ-RESET-002 | TEST-014 | C20, C21, C01 to C05, C07 to C13, C18, C19 | none planned | pass |
| REQ-PARAM-001 | TEST-016 | C01 to C05, C07 to C13, C18, C19 | none planned | pass |
| REQ-PARAM-002 | TEST-016 | C01 to C05, C07 to C13, C18, C19 | none planned | pass |
| REQ-PARAM-003 | TEST-011, TEST-016 | C14 to C17, C26, C01, C02, C11, C12, C19 | none planned | pass |
| REQ-PARAM-004 | TEST-016 | C01 to C05, C07 to C13, C18, C19 | none planned | pass |
| REQ-PARAM-005 | TEST-013, TEST-016 | C03, C06, C25, C26, C01, C04, C05, C11, C18, C19 | none planned | pass |
| REQ-PARAM-006 | none, see 12.2 | Inspection (Inspection) | none planned | see 11 |
| REQ-ERR-001 | TEST-012 | C09, C10, AXI-27, C11, C12, AXI-29 | COV-003 | pass |
| REQ-ERR-002 | TEST-012 | C09, C11, C12, C07, C10, C01 to C04, C19 | none planned | pass |
| REQ-ERR-003 | TEST-012 | C09, C11, C12, C07, C10, C01 to C04, C19 | none planned | pass |
| REQ-ERR-004 | none, see 12.2 | Inspection (Inspection) | none planned | see 11 |
| REQ-PERF-001 | TEST-015 | C23, C24, C01 to C05, C07, C11, C18, C19 | none planned | pass |
| REQ-PERF-002 | TEST-015 | C23, C24, C01 to C05, C07, C11, C18, C19 | none planned | pass |
| REQ-PERF-003 | TEST-015, TEST-017 | C23, C24, C01 to C05, C07, C11, C18, C19 | none planned | pass |
| REQ-PPA-001 | none, see 12.2 | Analysis (section 13.2) (Synthesis and static timing analysis) | none planned | see 11 |
| REQ-RTL-001 | none, see 12.2 | Inspection (Inspection) | none planned | see 11 |
| REQ-RTL-002 | none, see 12.2 | Analysis with rule checker and lint (Rule checker, lint) | none planned | see 11 |
| REQ-RTL-003 | none, see 12.2 | C20, AXI-11 to AXI-15, AXI-30, AXI-33 | none planned | pass |
| REQ-RTL-004 | TEST-020 | S01 to S10 | none planned | pass |
| REQ-VER-001 | TEST-018 | C01 to C18, C19 | none planned | pass |
| REQ-VER-002 | TEST-018 | C01 to C18, C19 | none planned | pass |
| REQ-PD-001 | none, see 12.2 | Inspection (Constraint inspection) | none planned | see 11 |

Requirements without a test: REQ-CLK-001, REQ-PARAM-006, REQ-ERR-004, REQ-PPA-001, REQ-RTL-001, REQ-RTL-002, REQ-PD-001. They are closed by inspection, lint or structural analysis as section 19 of the specification says.

## 3. Environment options and the user's choice (R-249)

### 3.1 Option summaries

#### Option A: SystemVerilog testbench with models and a scoreboard

```text
tests -> manager model -> DUT -> subordinate model ; monitors and assertions on both sides
```

- Methodology: queues of expected items, random stalls, checks counted by number.
- Reused: the protocol checker and the runner idea of 014_AXI4_Upsizer.
- New testcase: a task of about 10 lines.

#### Option B: UVM environment

```text
sequences -> AXI agents -> DUT ; scoreboard and coverage as UVM components
```

- Methodology: UVM agents, sequences, covergroups.
- Reused: nothing available in the repository.
- New testcase: a sequence and a test class.

### 3.2 Comparison

| Criterion | Option A | Option B |
|---|---|---|
| Reuse across tests | Environment unchanged | Environment unchanged |
| Vertical reuse | Checkers only | Passive agents |
| Horizontal reuse | Shared with 014 | Needs new agents |
| Effort to write one new testcase | About 10 lines | About 40 lines |
| Effort to build the environment | Low | High |
| Simulation speed | High | Lower |
| Constrained-random and coverage support | Random knobs and counters | Full |
| Reference model integration | Package | Package |
| Debug and waveform visibility | VCD | VCD and transactions |
| Tools and licenses needed | Free tools | Commercial simulator |
| Team learning curve | Low | Higher |
| Main risk | No covergroups | Tool not available |
| Fit for this DUT | Good | Too large for a bridge without registers |

### 3.3 Recommendation

Option A, because the tools are available and the same method is used in 014_AXI4_Upsizer.

### 3.4 User's choice

| Decision | Value |
|---|---|
| Chosen option | A, taken from the framework of 014_AXI4_Upsizer. The user was not asked about the testbench separately |
| User's reason or own idea (verbatim) | "Kế thừa, slice tùy chọn" (answer about the IP framework) |
| Date and person | 2026-12-24, user, for the framework. Confirmation of the testbench is pending |

## 4. Environment architecture

### 4.1 Block diagrams (R-292, R-296)

![Figure 1 - Environment](docs/figures/dv_env.svg)

*Figure 1 - Environment: the models drv_s and drv_m drive the DUT; the checkers and the scoreboard only observe. Legend: a solid outline is an active block, a dashed outline with the word function is a passive block; an arrow is the direction of data; dns_bind_chk reads signals inside the DUT.*

![Figure 2 - Testbench structure](docs/figures/dv_structure.svg)

*Figure 2 - Testbench structure: run_sim builds three testbench tops; tests plug in at dns_tests. Same legend as Figure 1.*

One test uses one DUT instance, one clock and one reset. The frequency has no meaning for the function.

### 4.2 Layers

| Layer | Contents | Changes when a new test is added? |
|---|---|---|
| Test | tests/dns_tests.svh | Yes |
| Scenario library | add, add2, add_rnd, knobs, batch_begin, batch_end, timing, random_batch in env/tb_dns.sv | Only for a new scenario |
| Environment | Models, monitors, scoreboard, checkers | No |
| Interface and DUT wrapper | Generate block with the two tops in env/tb_dns.sv | No |

### 4.3 File map

| File | Lines | Role |
|---|---|---|
| env/dns_ref_pkg.sv | 104 | Reference package: expected bursts, slots and responses |
| env/tb_dns.sv | 1005 | Testbench top with models, scoreboard and coverage counters |
| tests/dns_tests.svh | 331 | TEST-001 to TEST-019 |
| tests/dns_axi_chk.sv | 266 | 35 AXI protocol assertions, one instance for each side |
| tests/dns_bind_chk.sv | 62 | Bound checks of queues, slot range and FSM |
| tests/tb_dns_split.sv | 161 | TEST-020, splitter alone |
| tests/tb_dns_replay.sv | 193 | Cycle-exact comparison with the model |
| tests/run_sim.py | 237 | Build and run |
| tests/run_cov.py | 195 | Code and functional coverage, all runs merged |
| tests/run_formal.py | 69 | Limits of the AXI3 write queues |
| tests/dns_queue_chk.sv | 26 | Properties for run_formal.py |
| tests/run_mutants.py | 126 | Fault detection, 25 faults |
| tests/run_checks.py | 291 | Lint, logic depth, equivalence with an earlier revision |
| tests/depth_cells.genlib | 28 | Cells of at most four inputs, for the logic depth |
| tests/depth_noreset.v | 4 | Flop map for the logic depth |
| tests/compare_waves.py | 127 | Compares the dumps of the replay with the figures |
| tests/trace.vlt | 5 | Signals left out of the waveforms |
| models/dns_cycle_model.py | 411 | Cycle model of the IP |
| models/check_model.py | 319 | Checks of the model |
| models/check_mutants.py | 52 | Faults in the model |
| models/gen_replay.py | 142 | Vectors for the replay |
| models/gen_waveforms.py | 341 | Figures of the TOP specification |
| models/gen_module_waveforms.py | 297 | Figures of the module specifications |

Targets: `run_sim.py regress`, `one`, `split`, `waves`, `replay`; `run_cov.py`; `run_formal.py`; `run_mutants.py`; `run_checks.py lint`, `depth`, `equiv`.

### 4.4 Configuration

The nine CFG rows are section 4 of the specification. The EXT rows are the parameter extremes of TEST-016 and one slice off for TEST-017. Values not named are the defaults S 128, M 32, address 32, ID 4.

| Field, macro or define | Type and range | Default | Where it is set | Effect |
|---|---|---|---|---|
| CONFIGS | 18 names: CFG-AXI4-DEF, CFG-AXI4-BYP, CFG-AXI3-DEF, CFG-AXI3-IL4, CFG-AXI3-BYP, CFG-MIN-RATIO, CFG-MAX-RATIO, CFG-MAX-AXI3, CFG-DEPTH-2, EXT-A12-ID1, EXT-A64-ID32, EXT-S16-M8, EXT-AXI3-IL1, EXT-AW-OFF, EXT-W-OFF, EXT-B-OFF, EXT-AR-OFF, EXT-R-OFF | CFG-AXI4-DEF | `tests/run_sim.py` | Parameters of the build |
| +SEED | 1 or more | 1 | command line | All random values |
| +TEST | 0 to 19 | 0 = all | command line | Selects one test |
| VLSIT_SIM_WORK | path | sim/work | environment variable | Folder of builds and logs |

### 4.5 Directory layout

```text
verification/
  env/              reference package, testbench top
  tests/            tests, checkers, other tops, runners
  models/           Python cycle model and generators
  docs/figures/     figures of this document
  sim/results/      result tables
  waveforms_sim/    one VCD for each figure of the specification
  waveforms_tests/  one VCD for each testcase
```

### 4.6 Interfaces and signals (R-298)

| Interface | Signals (name[width]) | Direction (from the DUT) | Clock | Reset | Protocol and revision | Driven by | Observed by |
|---|---|---|---|---|---|---|---|
| S side | i_axi_aw*, i_axi_w*, i_axi_ar*, i_axi_bready, i_axi_rready; o_axi_awready, o_axi_wready, o_axi_arready, o_axi_b*, o_axi_r*; data [S-1:0] | in; out | i_clk_axi | i_rst_n_axi, active low | AXI4 or AXI3, IHI 0022 H.c | drv_s | dns_axi_chk, monitors |
| M side | o_axi_aw*, o_axi_w*, o_axi_ar*, o_axi_bready, o_axi_rready; i_axi_awready, i_axi_wready, i_axi_arready, i_axi_b*, i_axi_r*; data [M-1:0] | out; in | i_clk_axi | i_rst_n_axi, active low | AXI4 or AXI3, IHI 0022 H.c | drv_m | dns_axi_chk, monitors |
| Bind | queue push, pop, full, empty; slot range; FSM state | internal | i_clk_axi | i_rst_n_axi, active low | none | DUT | dns_bind_chk |

### 4.7 Build flow (R-299)

All paths are relative to the repository root.

| Configuration | Filelist(s) | Simulator | Command (from a clean checkout) | Output folder |
|---|---|---|---|---|
| All 18 | 034_AXI4_Downsizer/rtl/filelist.f and three cells of 000_Common | Verilator 5.055 | python tests/run_sim.py regress | verification/sim/work |
| Splitter | same | Verilator 5.055 | python tests/run_sim.py split | verification/sim/work |
| Replay | same | Verilator 5.055 | python tests/run_sim.py replay | verification/sim/work |

Prerequisites: Python 3; the OSS CAD Suite with OSS_CAD_SUITE set to its folder; g++ and make, on Windows through VLSIT_MSYS.

## 5. Component description

### 5.1 tb_dns: testbench top

`env/tb_dns.sv`

**Purpose.** Clock, reset, manager model `drv_s`, subordinate model `drv_m`, monitors, scoreboard and verdict.

**Ports or interface.** Parameters PROFILE, S_W, M_W, ADDR_W, ID_W, WR_DEPTH, RD_DEPTH, BD, IL_DEPTH, five slice enables, NTX. Plusargs in section 7.2.

**Behaviour.** The test builds a batch of requests. The models drive them with random stalls. The monitors `mon_addr`, `mon_w`, `mon_b` and `mon_r` compare each handshake with the expected items. At the end of a batch every queue must be empty and the memories must be equal.

**Internal diagram.** See Figure 1. The models and the monitors are the blocks drv_s, drv_m and mon_*.

**Limitations.** The subordinate model keeps the order of one ID. It does not reorder the responses of different write IDs in every legal way. The simulator has two states, so an unknown value cannot be seen.

### 5.2 dns_tests: test layer

`tests/dns_tests.svh`

**Purpose.** Holds TEST-001 to TEST-019, one task for each.

**Ports or interface.** Tasks `test_001` to `test_019`; `run_test` selects one.

**Behaviour.** Each test sets the knobs, adds requests and ends the batch. A test that does not apply to a configuration reports N/A.

**Internal diagram.** Not needed: one process without internal queues.

**Limitations.** TEST-013 runs only in AXI3 builds. It includes a subordinate that gives AWREADY only after the complete burst (BUG-004), all lanes at the burst depth, requests without data, long WRAP writes back to back, and random writes with all IDs equally often, TEST-017 only with a slice off, TEST-019 only with all slices on.

### 5.3 dns_ref_pkg: reference model

`env/dns_ref_pkg.sv`

**Purpose.** Computes the expected bursts of a request from sections 10.2 and 10.3 of the specification and the address rules of IHI 0022 A3.4.

**Ports or interface.** Function `exp_bursts` and helper functions.

**Behaviour.** It walks over the byte addresses of each beat. The RTL uses a closed form, so both do not share a method.

**Internal diagram.** Not needed: one process without internal queues.

**Limitations.** It gives order and content, not cycles. Cycles are checked by C23, C24 and the replay.

### 5.4 dns_axi_chk: protocol checker

`tests/dns_axi_chk.sv`

**Purpose.** 35 AXI rules on one interface.

**Ports or interface.** All AXI signals of one side, parameters DW, IDW, AXI3, NAME.

**Behaviour.** Each rule counts its hits and its failures at the clock edge. The last flags come from the models, because REQ-FUNC-017 drives a wrong WLAST and RLAST on purpose.

**Internal diagram.** Not needed: one process without internal queues.

**Limitations.** The rules about unknown values (AXI-11 to AXI-15, AXI-33) cannot fail in a two-state simulator.

### 5.5 dns_bind_chk: internal checker

`tests/dns_bind_chk.sv`

**Purpose.** Checks the queues, the slot range and the FSM of the splitter.

**Ports or interface.** Bound to m_vlsit_sfifo_1clk, m_vlsit_dns_beat_addr and m_vlsit_dns_burst_split.

**Behaviour.** It counts pushes, pops, full and empty cycles and FSM transitions, and reports a push into a full queue or a pop from an empty one.

**Internal diagram.** Not needed: one process without internal queues.

**Limitations.** It reads internal signals, so a renamed signal needs a change here.

### 5.6 tb_dns_split: splitter testbench

`tests/tb_dns_split.sv`

**Purpose.** TEST-020: every size, burst type, length and start position of the splitter.

**Ports or interface.** Request and burst ports of m_vlsit_dns_burst_split.

**Behaviour.** Random stalls at the output; checks S01 to S10 against dns_ref_pkg.

**Internal diagram.** Not needed: one process without internal queues.

**Limitations.** Only the splitter; two configurations.

### 5.7 tb_dns_replay: replay testbench

`tests/tb_dns_replay.sv`

**Purpose.** Compares all outputs of the RTL with the cycle model in every cycle.

**Ports or interface.** Vector files of `models/gen_replay.py`.

**Behaviour.** It drives the inputs of a vector file and compares the outputs before each clock edge. The 18 figures of the specification are 18 of the 42 files. `tests/compare_waves.py` then compares the dumps with the figures.

**Internal diagram.** Not needed: one process without internal queues.

**Limitations.** It shows that RTL and model agree. An error in both is not visible.

### 5.8 dns_cycle_model: cycle model

`models/dns_cycle_model.py`

**Purpose.** Python model of the pipeline.

**Ports or interface.** Function `eval` for the outputs of a cycle and `clock` for the next state.

**Behaviour.** It was written before the RTL. Two rules were corrected together with the RTL (BUG-002, BUG-003).

**Internal diagram.** Not needed: one process without internal queues.

**Limitations.** Same author as the RTL.

### 5.9 run_sim: runner

`tests/run_sim.py`

**Purpose.** Builds, runs and judges.

**Ports or interface.** Commands regress, one, split, waves, replay.

**Behaviour.** One Verilator build for each configuration, then one process for each seed.

**Internal diagram.** Not needed: one process without internal queues.

**Limitations.** Verilator only.

### 5.10 run_mutants: fault runner

`tests/run_mutants.py`

**Purpose.** Shows that each test finds a fault.

**Ports or interface.** Option `--out`.

**Behaviour.** It copies the RTL, adds 25 faults that a plusarg selects, and runs the test of each fault with three seeds without and with the fault.

**Internal diagram.** Not needed: one process without internal queues.

**Limitations.** One or two faults for each test; this is not a full mutation analysis.

## 6. Methodology and reuse design

### 6.1 Methodology

- Stimulus layering: request, batch of requests, test.
- Mix: TEST-001 to TEST-015, TEST-019 and TEST-020 are directed; TEST-016 to TEST-018 are random. Error responses come from the subordinate model.
- Reference model coupling: package function calls, and vector files for the replay.
- Formal share: none so far.
- Reset in the middle of traffic: TEST-014.
- End of test: all queues empty; a batch without progress for 5000 cycles fails C19.
- Error injection: knobs of the models. No `force` on the DUT.

### 6.2 Reuse design (R-287)

| Mechanism | How it is used here |
|---|---|
| Parameterized interfaces and agents | Widths and profile are parameters of tb_dns and dns_axi_chk |
| Configuration object or macros | CONFIGS in run_sim.py |
| Scenario API or sequence library | add, add2, add_rnd, knobs, batch_begin, batch_end |
| Overrides, callbacks or injectors | Knobs for stalls, errors, wrong last flags, input glitches |
| Passive mode for vertical reuse | The checkers have inputs only |
| Generators for repetitive files | models/gen_replay.py |

Reuse target: a new test changes only `tests/dns_tests.svh`, about 10 lines.

| Test | Environment change needed | Reason | Moved into |
|---|---|---|---|
| none | none | none | none |

### 6.3 Coverage strategy (R-303)

| Metric | Kind | Target | Measured by | Merged over |
|---|---|---|---|---|
| Line, branch | code | No target was given by the user | Verilator `--coverage-line`, `run_cov.py` | All configurations, seeds and instances |
| Toggle, expression | code | No target was given by the user | Not measured | Not applicable |
| COV-001 to COV-004 | functional, counters | Every reachable bin hit | Counters printed at the end of a run, `run_cov.py` | Seeds 1 to 3, for each of three configurations |
| Assertion hits | assertion | Every assertion of a configuration hit | dns_axi_chk; a missing hit fails the run | Each run |
| Requirement coverage | requirements | Every requirement has a check or an inspection | Section 2.6 | All |

- Merge: `run_cov.py` adds the Verilator data and the counters of the logs and writes `sim/results/coverage.txt`. Its exit code is 0 only when every run passed and no reachable functional bin is empty.
- Exclusions: no code point is excluded. The functional bins that the design cannot reach are in section 11.1; the engineer has not approved them yet.
- Fast closure: directed cases for the corners first, then random batches; TEST-020 covers the splitter completely for two configurations.

### 6.4 Regression and branches (R-304)

| Tier | Tests | Seeds per test | Time budget | When it runs |
|---|---|---|---|---|
| Smoke | `run_sim.py one CFG-AXI4-DEF` | 1 | 2 minutes | Every change |
| Coverage | `run_cov.py --seeds 1,2,3`; runs the tests of regress and split | 3 | Longer than regress | Before a release |
| Formal | `run_formal.py` | 0, no random input | Some minutes | Change of the write lanes |
| Full | regress, split, replay, run_mutants | 3 | About 20 minutes | Before a release |
| Static | `run_checks.py lint` and `depth` | 0, no random input | About 10 minutes, nearly all for the largest depth configuration | Every RTL change |
| Refactoring | `run_checks.py equiv` | 0, no random input | About 5 minutes | RTL change that must keep the cycle behaviour |

| Branch | Applies? | Command | Seeds | Defects it can expose |
|---|---|---|---|---|
| RTL | yes | `run_sim.py regress` | 1, 2, 3 | Functional defects |
| Netlist | no: no library is selected (OPEN-002) | none | none | Synthesis and simulation mismatch |
| Metastability | no: one clock, no crossing | none | none | None in this design |
| X-propagation | no: two-state simulator | none | none | Missing reset, see G1 |

## 7. How to write a test

### 7.1 File template

```systemverilog
  // TEST-021, priority medium: one line about the function. Target defect: what would be wrong.
  //   Trace: requirement IDs. Sequence: the transactions in words.
  //   Checks: C01 and the others that must be active.
  // Purpose : what is checked and why it matters
  // Checks  : C01, C03, C11, C18, C19
  // Oracle  : specification section 10.2 and dns_ref_pkg
  // Defect  : wrong length after a split
  // Replay  : python tests/run_sim.py one CFG-AXI4-DEF --test 21 --seed 1
  task automatic test_021();
    batch_begin(); knobs(100);
    add2(0, 16, 3, LS, INCR, 0);
    batch_end();
  endtask
```

### 7.2 Build-time configuration

| Macro, define or plusarg | Where | Effect |
|---|---|---|
| -G parameters | CONFIGS in tests/run_sim.py | Configuration of the DUT |
| +SEED, +TEST, +NTX | command line | Seed, test, size of a random batch |
| +VCD, +VCDCYC | command line, build with trace | Waveform file and its length in cycles |

### 7.3 Environment API

| Call | Purpose |
|---|---|
| chk(id, ok, message) | Counts check C id and prints a failure |
| add(wr, id, offset, len, size, burst, lock) | One request |
| add2(id, offset, len, size, burst, lock) | The same write and read |
| add_rnd(wr, id) | One random legal request |
| knobs(p), knobs_rnd() | Percent of cycles in which a side is ready or valid |
| batch_begin(), batch_end() | Clear the models; run, wait and check that nothing is left |
| do_reset(check) | Reset with checks C20 and C21 |

### 7.4 Rules for a test

1. Expected values come from the specification or from IHI 0022, never from a waveform of the DUT.
2. Every test has at least five active checks. A printed value is not a check.
3. A test uses only legal requests; wrong last flags are the only planned violation (REQ-FUNC-017).
4. A test does not write into the DUT.
5. Every new test gets a fault in `tests/run_mutants.py`.

### 7.5 Worked example

TEST-009, case 8: each write beat is offered before its late address.

```systemverilog
  batch_begin(); knobs(100); strb_mode = 1;
  w_early = 1; p_awv = 15;
  for (int n = 0; n < 8; n++) add2(0, rr(1024), rr(4), rr(LS + 1), INCR, 0);
  batch_end();
```

### 7.6 Running a test

```powershell
python tests/run_sim.py one CFG-AXI4-DEF --test 9 --seed 1 --vcd test9.vcd --vcdcyc 400
```

```powershell
python tests/run_sim.py regress --seeds 1,2,3 --out sim/results/regression.txt
```

The runner prints one line for each configuration and seed. Logs are in the work folder.

### 7.7 Review checklist for a new or changed test

| # | Question |
|---|---|
| 1 | Does the header state purpose, trace, sequence, checks and target defect? |
| 2 | Is every listed check active in the log? |
| 3 | Do the expected values come from the specification? |
| 4 | Does the test fail with its fault in run_mutants.py? |
| 5 | Are planned violations limited and named? |
| 6 | Does the test leave the DUT internals alone? |
| 7 | Are all assertions hit and all failure counts zero? |
| 8 | Is the test in run_test and in section 15.2 of the specification? |

### 7.8 Testcase structure, randomization and self-checking (R-300)

- Structure: batch_begin, knobs, requests, batch_end; TEST-014 adds resets.
- Reusable tasks: section 7.3.
- Randomization and seeds: all random values come from +SEED. The log prints `seed=N`.
- Replay a seed: `python tests/run_sim.py one CFG-AXI3-DEF --test 14 --seed 2`.
- Self-checking: every value is compared during the run. No test passes by comparing a log afterwards.

## 8. How correctness is ensured

### 8.1 Oracles

| Oracle | Source of the expected behaviour | What it reads | What it detects | What it cannot detect |
|---|---|---|---|---|
| Scoreboard C01 to C26 | HDS sections 5, 10, 12; dns_ref_pkg | Handshakes of both sides | Wrong bytes, bursts, order, responses, limits, latency | A wrong reading of the specification that is also in dns_ref_pkg |
| dns_axi_chk | IHI 0022 A3, A5, A7 | Pins of both sides | Protocol errors | Unknown values, because the simulator has two states |
| dns_bind_chk | HDS section 10.5, SVA-003 | Internal signals | Queue overflow and underflow, wrong slot order | Performance errors |
| Cycle model | HDS section 10.3 | All outputs in every cycle | Any cycle difference | Errors that the model has too |

### 8.2 Qualification of the oracles

| Oracle part | Qualification (without the DUT where possible) | Result and date |
|---|---|---|
| Cycle model | check_model.py traffic, nine configurations, and check_mutants.py with 12 faults | After the corrections of BUG-002 to BUG-004: seed sets 1 to 3 passed in all configurations, with a subordinate that waits for the complete burst before AWREADY included, and 12 of 12 faults were detected, 2026-12-25 |
| All checks and tests | run_mutants.py, 25 faults in the RTL, three seeds | 25 of 25 detected, 2026-12-31 |
| Queue properties | run_formal.py, two control runs with a limit that is too low | Both controls fail as expected, 2026-12-31 |

### 8.3 Allowance rule

No allowance mechanism. For the wrong last flags of REQ-FUNC-017 the protocol checker receives the correct flags of the models, so no rule is switched off.

### 8.4 Pass rule

`tests/run_sim.py:99`, function `run`: exit code 0, the line `PASS tb_` in the log, and no line with `FAIL @` or `BIND FAIL`. The testbench prints PASS only if all check and assertion failures are 0 and every assertion that applies was hit. A suite passes when all its runs pass.

### 8.5 Evidence and reproducibility

The result tables name configuration, seed and cycles. The waveforms belong to seed 1. The logs of the runs are not in Git, so a reviewer runs the commands of Appendix A again.

### 8.6 Fail-before / pass-after for bug fixes

The three RTL bugs are put back by `run_mutants.py` as faults 21, 09 and 22. The named test passes without the fault and fails with it for three seeds. The first failing logs of the development were not kept.

### 8.7 Residual risk of the method

- One author wrote the specification, the model, the RTL and the tests. A wrong reading of the specification can be in all of them.
- A missing reset of a control flop shows only through random start values, not as an unknown value.
- Legal behavior of real subordinates that the model does not have, for example responses of different IDs in every order.

### 8.8 Assertions and checkers (R-301)

| Checker (file) | Protocol or interface | Bind target | Parameters | Assertion IDs | Requirements | Reset and disable | Hit count method |
|---|---|---|---|---|---|---|---|
| dns_axi_chk (tests/dns_axi_chk.sv) | AXI4, AXI3 | Instances u_chk_s and u_chk_m in tb_dns | DW, IDW, AXI3, NAME | AXI-01 to AXI-35 | REQ-IF-001, REQ-IF-002, REQ-IF-004, REQ-FUNC-009 | Off in reset, except AXI-30 | Counter for each rule, printed at the end |
| dns_fifo_chk (tests/dns_bind_chk.sv) | Queues | bind m_vlsit_sfifo_1clk | DEPTH | queue limits, COV-002 | REQ-FUNC-019, REQ-PARAM-003 | Off in reset | Counters of push, pop, full, empty |
| dns_beat_chk (tests/dns_bind_chk.sv) | Slots | bind m_vlsit_dns_beat_addr | SW | SVA-003 | REQ-FUNC-012 | Off in reset | Counter hits |
| dns_fsm_chk (tests/dns_bind_chk.sv) | FSM | bind m_vlsit_dns_burst_split | none | COV-002 | REQ-FUNC-008 | Off in reset | Counter for each transition |

Unexercised checkers: a protocol assertion that applies to the configuration and has no hit fails the run. The specification asked for a bind file with separate SVA properties; SVA-001, SVA-002 and SVA-004 to SVA-009 are scoreboard checks instead (section 12.1).

### 8.9 Scoreboard and reference model (R-302)

| Scoreboard or model | Transactions compared | Expected side (source) | Actual side (sample point) | Matching rule | End-of-test check | Error count read by the pass rule |
|---|---|---|---|---|---|---|
| mon_addr | M-side AW and AR | dns_ref_pkg | Clock edge at the DUT pins | In order for each ID | No expected burst left (C19) | check failures |
| mon_w | M-side W beats | dns_ref_pkg and the data of the S-side beat | Clock edge at the DUT pins | In order; by ID in AXI3 | Memory equals the golden memory (C18) | check failures |
| mon_b, mon_r | S-side responses | Responses of the subordinate model | Clock edge at the DUT pins | In order for each ID | All transactions complete (C19) | check failures |
| tb_dns_replay | All outputs | Cycle model | Before every clock edge | Same cycle | All vectors used | failures |

## 9. Test inventory

The last-but-two column names the fault of `sim/results/mutants.txt` that qualifies the test.

| Test (build options) | Scenario IDs | Purpose | Checks listed in the header | Requirements | Environment parts | Disturbance or injection | Waveform | Result and date |
|---|---|---|---|---|---|---|---|---|
| TEST-001 | TEST-001 | Aligned INCR writes, 1 to 16 beats | C01, C03, C04, C05, C11, C12, C13, C18, C19 | REQ-FUNC-002, REQ-FUNC-004, REQ-FUNC-013 | tb_dns | fault 01 | `waveforms_tests/TEST-001.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-002 | TEST-002 | Unaligned INCR writes, every start slot, sparse strobes | C01, C03, C04, C05, C11, C13, C18, C19 | REQ-FUNC-004, REQ-FUNC-012, REQ-FUNC-013 | tb_dns | fault 02 | `waveforms_tests/TEST-002.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-003 | TEST-003 | WRAP with container up to 16 M-side beats, every start | C01, C02, C03, C04, C07, C09, C10, C11, C18, C19 | REQ-FUNC-005 | tb_dns | fault 03 | `waveforms_tests/TEST-003.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-004 | TEST-004 | FIXED reads and writes, 1 to 16 beats, aligned and not | C01, C02, C03, C04, C07, C08, C10, C11, C12, C18, C19 | REQ-FUNC-007 | tb_dns | fault 04 | `waveforms_tests/TEST-004.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-005 | TEST-005 | Pass-through writes of every size and burst type | C01, C03, C04, C05, C11, C13, C18, C19 | REQ-FUNC-002, REQ-FUNC-003, REQ-FUNC-012 | tb_dns | fault 05 | `waveforms_tests/TEST-005.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-006 | TEST-006 | INCR reads around 255, 256, 257 and 1024 M-side beats | C01, C02, C03, C04, C07, C10, C11, C12, C18, C19 | REQ-FUNC-004, REQ-FUNC-008, REQ-FUNC-016 | tb_dns | fault 06 | `waveforms_tests/TEST-006.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-007 | TEST-007 | WRAP with container above 16 M-side beats, every start | C01, C02, C03, C04, C07, C10, C11, C12, C18, C19 | REQ-FUNC-006 | tb_dns | fault 07, 21 | `waveforms_tests/TEST-007.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-008 | TEST-008 | Pass-through reads of every size and burst type | C02, C07, C08, C09, C10, C16, C17, C19 | REQ-FUNC-003, REQ-FUNC-012 | tb_dns | fault 08 | `waveforms_tests/TEST-008.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-009 | TEST-009 | W before AW, also for each write of a slow AW channel; long stalls on each channel alone and together | C05, C13, C01 to C04, C07 to C12, C18, C19 | REQ-FUNC-014, REQ-FUNC-015, REQ-IF-002 | tb_dns | fault 09, 22 | `waveforms_tests/TEST-009.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-010 | TEST-010 | Exclusive pairs of 1 to 128 bytes, INCR and WRAP, single FIXED; AXI3 locked accesses | C01, C02, C09, C11, C03, C04, C07, C10, C18, C19 | REQ-FUNC-011 | tb_dns | fault 10 | `waveforms_tests/TEST-010.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-011 | TEST-011 | Same and changing IDs, queue full | C14 to C17, C26, C01, C02, C11, C12, C19 | REQ-FUNC-019, REQ-FUNC-020, REQ-PARAM-003 | tb_dns | fault 11 | `waveforms_tests/TEST-011.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-012 | TEST-012 | Every pair of responses in every position | C09, C11, C12, C07, C10, C01 to C04, C19 | REQ-FUNC-016, REQ-FUNC-018, REQ-ERR-001, REQ-ERR-002, REQ-ERR-003 | tb_dns | fault 12 | `waveforms_tests/TEST-012.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-013 | TEST-013 | AXI3 writes with 1 to 4 interleaved streams, lanes full; AWREADY only after the complete burst; all lanes at the burst depth, requests without data, long WRAP back to back, random writes with all IDs | C03, C06, C25, C26, C01, C04, C05, C11, C18, C19 | REQ-FUNC-008, REQ-FUNC-021, REQ-FUNC-022, REQ-FUNC-023, REQ-FUNC-024, REQ-PARAM-005 | tb_dns | fault 13, 23, 24, 25 | `waveforms_tests/TEST-013.vcd` | 2026-12-31: pass wherever it applies, `sim/results/regression.txt` |
| TEST-014 | TEST-014 | Reset at start and in the middle of traffic | C20, C21, C01 to C05, C07 to C13, C18, C19 | REQ-IF-004, REQ-RESET-001, REQ-RESET-002 | tb_dns | fault 14 | `waveforms_tests/TEST-014.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-015 | TEST-015 | Back-to-back bursts without stalls; single transactions | C23, C24, C01 to C05, C07, C11, C18, C19 | REQ-PERF-001, REQ-PERF-002, REQ-PERF-003 | tb_dns | fault 15 | `waveforms_tests/TEST-015.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-016 | TEST-016 | Extreme widths, address 12 and 64, ID 1 and 32, burst depth 2 | C01 to C05, C07 to C13, C18, C19 | REQ-PARAM-001 to REQ-PARAM-005 | tb_dns | fault 16 | `waveforms_tests/TEST-016.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-017 | TEST-017 | Each slice disabled alone, all disabled | C23, C24, C01 to C05, C07 to C13, C18, C19 | REQ-IF-005, REQ-PERF-003 | tb_dns | fault 17 | `waveforms_tests/TEST-017.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-018 | TEST-018 | Random traffic of all types with random stalls and errors, wrong RLAST from the subordinate model | C01 to C18, C19 | REQ-FUNC-001, REQ-FUNC-009, REQ-FUNC-010, REQ-FUNC-017, REQ-VER-001, REQ-VER-002 | tb_dns | fault 18 | `waveforms_tests/TEST-018.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-019 | TEST-019 | Change each input between clock edges | C22, C01 to C05, C07 to C13, C18, C19 | REQ-IF-003 | tb_dns | fault 19 | `waveforms_tests/TEST-019.vcd` | 2026-12-25: pass wherever it applies, `sim/results/regression.txt` |
| TEST-020 | TEST-020 | Splitter alone against the model, all sizes, lengths and start words | S01 to S10 | REQ-RTL-004 | tb_dns_split | fault 20 | `waveforms_tests/TEST-020.vcd` | 2026-12-25: pass in both builds, 0 failures, `sim/results/split.txt` |

## 10. Results

### 10.1 Summary

| Campaign | Date | Tests or rows | Pass | Fail | Not evidenced |
|---|---|---|---|---|---|
| Regression, 18 configurations, 3 seeds (`sim/results/regression.txt`) | 2026-12-31 | 54 | 54 | 0 | 0 |
| TEST-020 (`sim/results/split.txt`) | 2026-12-25 | 2 | 2 | 0 | 0 |
| Replay, 18 figures and 24 random files (`sim/results/replay.txt`) | 2026-12-25 | 42 | 42 | 0 | 0 |
| Figures against dumps (`waveforms_sim/waveform_compare.md`) | 2026-12-25 | 18 | 18 | 0 | 0 |
| Fault detection (`sim/results/mutants.txt`) | 2026-12-31 | 25 | 25 | 0 | 0 |
| Queue limits, 5 checks and 2 controls (`sim/results/formal.txt`) | 2026-12-31 | 7 | 7 | 0 | 0 |

The regression simulated 7,915,979 clock cycles. It ran with the coverage builds of `run_cov.py`: same RTL, tests and seeds as `run_sim.py regress`.

### 10.2 Failing tests

| Test | First failure line (`run.log:line`) | Checker | Triage status |
|---|---|---|---|
| none in the final runs | none | none | The bugs found on the way are BUG-001 to BUG-004 in the bug report |

## 11. Coverage and assertion status

| Kind | Status | Evidence |
|---|---|---|
| Code coverage | Line 57 of 57, branch 128 of 128, over all 18 configurations and TEST-020. Continuous assignments have no line or branch point, so their terms are not measured. Toggle is not measured | `sim/results/coverage.txt` |
| Functional coverage | Every reachable bin of COV-001 to COV-004 was hit in CFG-AXI4-DEF (116 bins), CFG-AXI3-DEF (137) and CFG-AXI3-IL4 (189). 18 bins are listed as unreachable, see 11.1 | `sim/results/coverage.txt` |
| FSM (COV-002) | All legal transitions of the splitter were taken, in every lane | `sim/results/coverage.txt` and `sim/results/split.txt` |
| Assertions | 35 protocol rules on each side. In every run, each rule that applies was hit and none failed | `sim/results/regression.txt`; the pass rule needs it |
| Requirement coverage | 46 of 53 requirements have a test or an assertion; 7 use inspection or analysis | Section 2.6 |

### 11.1 Functional bins that cannot be reached

All are queues of the AXI3 write lanes. `run_cov.py` stops if one of them is ever hit.

| Bins | Number | Reason | Evidence | Approval |
|---|---|---|---|---|
| Length queue: full; push and pop in one cycle | 4 in CFG-AXI3-DEF, 8 in CFG-AXI3-IL4 | A burst opens only while no lane has an open burst, so the queue holds at most one entry | Complete proof for 1, 2 and 4 lanes, `sim/results/formal.txt` | pending |
| Attribute queue: full | 2 in CFG-AXI3-DEF, 4 in CFG-AXI3-IL4 | A lane takes a request only when its splitter has room, and the splitter keeps a request until its data are stored | Not proved. Checked for 14 cycles after the reset with 2 lanes. In simulation the queue held at most 2 of 4 or 8 entries | pending |

## 12. Known gaps and inconsistencies

### 12.1 Inconsistencies between files

Compared: specification 0.4, tests, runner, results.

1. Section 15.3 of the specification asks for bind files for SVA-002 and SVA-004 to SVA-009. The testbench checks these rules in the scoreboard at the pins (DEC-017, confirmed on 2026-12-25).
2. Section 15.3 asks for covergroups. The testbench has counters, because the simulator flow has no coverage database (DEC-017, confirmed on 2026-12-25).
3. Section 15.2 names CFG-AXI4-DEF for most directed tests. The regression runs them in all configurations where they apply.

### 12.2 Gaps of the method

| # | Gap | Effect |
|---|---|---|
| G1 | Two-state simulation | An unknown value on a payload or a missing reset can stay hidden. Random start values reduce the risk |
| G2 | The formal plan of specification 15.4 was not run. Only the limits of the AXI3 write queues were checked | The handshake rules and the other queue rules are only sampled by simulation |
| G3 | No gate-level simulation and no timing analysis | Frequency is not shown; the logic depth is measured without a library |
| G4 | No toggle or expression coverage | A term of a continuous assignment that never has an effect would not be reported |
| G5 | The engineer has not reviewed the tests and waveforms | See `review_ledger.md` |

## 13. Risks, open questions and recommendations

| Item | Risk, question or recommendation | Options | Owner |
|---|---|---|---|
| Formal | Prove the splitter, the slice and the queues | Run the plan of specification 15.4 with a formal tool | User |
| Second simulator | Run the tests with a four-state simulator | Any simulator with SystemVerilog support | User |
| Code coverage | Line and branch are complete. Decide if expression or toggle coverage is needed, and its target | `--coverage-expr` and `--coverage-toggle` of Verilator | User |
| Unreachable bins | Approve the list of section 11.1 | Approve, or ask for a complete proof of the attribute queue | User |

## 14. Approval

| Issue | Version | Reviewer (name, role) | Date | Disposition | Comments |
|---|---|---|---|---|---|
| as-built | 0.5 | pending | pending | pending | Engineer review has not been done |

## Appendix A - Reproduction

Run from the folder `034_AXI4_Downsizer/verification`.

```powershell
python tests/run_sim.py regress --seeds 1,2,3 --jobs 6 --out sim/results/regression.txt
python tests/run_sim.py split
python tests/run_sim.py replay --vcddir waveforms_sim
python tests/compare_waves.py waveforms_sim ../spec/VLSIT_AXI4_DOWNSIZER_HDS/figures
python tests/run_sim.py waves
python tests/run_cov.py --seeds 1,2,3 --out sim/results/coverage.txt
python tests/run_formal.py --out sim/results/formal.txt
python tests/run_mutants.py --out sim/results/mutants.txt
python tests/run_checks.py lint
python tests/run_checks.py depth
python tests/run_checks.py equiv --base a43c0e1 --rename u_run_flag.reg_run=reg_run
python models/check_model.py traffic 1
```
