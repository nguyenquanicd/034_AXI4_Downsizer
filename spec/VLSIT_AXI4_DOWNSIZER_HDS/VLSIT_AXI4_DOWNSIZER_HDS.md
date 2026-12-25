---
document_type: asic_ip_design_specification
document_id: "AXI4-DOWNSIZER-SPEC"
title: "AXI4 Downsizer Design Specification"
ip_name: "AXI4_Downsizer"
version: "0.4"
status: "Draft"
language: "SystemVerilog IEEE 1800-2017"
rtl_rules: "VLSIT_RTL_Design_Rule.md"
csr_spec: "N/A (no software-visible registers, DEC-002)"
---

# AXI4 Downsizer Design Specification

> **Purpose:** Normative design contract for architecture, RTL, verification, DFT, and physical integration of the AXI4 downsizer: an AXI subordinate of data width S that drives an AXI manager of data width M, where M is smaller than S.
>
> Requirement terms: **shall** = mandatory and testable; **should** = recommended; **may** = optional. Every mandatory requirement has a stable REQ identifier and a verification method. Open points are recorded in section 20.

## Document map

1. [Purpose, scope, and product context](#1-purpose-scope-and-product-context)
2. [Normative references and precedence](#2-normative-references-and-precedence)
3. [Requirements and traceability](#3-requirements-and-traceability)
4. [Features and configurations](#4-features-and-configurations)
5. [Architecture](#5-architecture)
6. [External interfaces and ports](#6-external-interfaces-and-ports)
7. [Clock, reset, and power](#7-clock-reset-and-power)
8. [Parameters and elaboration configurations](#8-parameters-and-elaboration-configurations)
9. [Data representation and arithmetic](#9-data-representation-and-arithmetic)
10. [Detailed functional behavior](#10-detailed-functional-behavior)
11. [Register and programming model](#11-register-and-programming-model)
12. [Error handling and recovery](#12-error-handling-and-recovery)
13. [Performance, power, and area](#13-performance-power-and-area)
14. [RTL implementation contract](#14-rtl-implementation-contract)
15. [Verification specification](#15-verification-specification)
16. [DFT and testability](#16-dft-and-testability)
17. [Physical design and timing integration](#17-physical-design-and-timing-integration)
18. [Security, safety, and reliability](#18-security-safety-and-reliability)
19. [Requirement-to-verification traceability](#19-requirement-to-verification-traceability)
20. [Assumptions, dependencies, and decisions](#20-assumptions-dependencies-and-decisions)
21. [Glossary](#21-glossary)
22. [References used to shape this template](#22-references-used-to-shape-this-template)

## 1. Purpose, scope, and product context

### 1.1 Purpose and scope

A manager with a wide AXI data bus must often reach a subordinate with a narrow one, for example a 128-bit CPU port that reads a 32-bit boot SRAM. The downsizer sits between them. It is an AXI subordinate on the wide side (**S side**, S bits) and an AXI manager on the narrow side (**M side**, M bits). A transfer that is wider than the M side is cut into several M-side transfers. A transfer that already fits the M side passes with its attributes unchanged, and only its bytes move to the right part of the bus.

The ratio R = S / M is a power of 2 from 2 to 128. Two top modules cover two protocol profiles: `m_vlsit_axi4_downsizer` (AXI4) and `m_vlsit_axi3_downsizer` (AXI3).

**Included:** the five AXI channels on both sides; conversion of INCR, WRAP and FIXED bursts; splitting into bursts of legal length; serialisation of write data; packing of read data; merging of read and write responses; the exclusive-access rule; several transactions in flight with one ID at a time; AXI3 write data interleaving; an optional register slice on every channel; one clock and one reset.

**Excluded:** upsizing (use `014_AXI4_Upsizer`), clock-domain crossing (use `003_AsyncAXI4Bridge`), ID width conversion, protocol conversion, USER signals, AXI5 and ACE signals, out-of-order completion between read IDs, timeout, creation of error responses, registers and interrupts.

### 1.2 Deployment assumptions

| Item | Specification |
|---|---|
| Target SoC / product class | Bus-width adapter between a CPU, DMA, accelerator or interconnect port and a narrower memory or peripheral. Default S = 128 bit, M = 32 bit. |
| Technology / library assumptions | Soft RTL made of standard cells and flops. No macro and no technology cell. The 1 GHz target assumes a library where ten levels of logic fit in one period (ASM-001). |
| Operating modes and workload | One mode. Any mix of INCR, WRAP and FIXED, of 1 to 256 beats (AXI4) or 1 to 16 beats (AXI3), aligned or not, wide or narrow. |
| Security / privilege context | None. AxPROT passes unchanged and the IP makes no access decision. |
| External dependencies | A manager and a subordinate that follow REF-001 and are reset together with the IP (ASM-002). The subordinate behind the AXI3 top does not need to accept interleaved write data (DEC-018). |

### 1.3 Feature summary

| Feature ID | Feature | Required / optional | Configuration condition | Requirements |
|---|---|---|---|---|
| FEAT-001 | Data width conversion from S to M, ratio 2 to 128, set by two parameters | Required | Always present | REQ-FUNC-001, REQ-FUNC-002, REQ-PARAM-001 |
| FEAT-002 | INCR bursts converted and split at the longest legal burst | Required | Always present | REQ-FUNC-004, REQ-FUNC-008, REQ-FUNC-009 |
| FEAT-003 | WRAP bursts kept as WRAP, or converted to one or two INCR segments, first requested byte first | Required | Always present | REQ-FUNC-005, REQ-FUNC-006 |
| FEAT-004 | FIXED bursts converted to one INCR burst for each beat | Required | Always present | REQ-FUNC-007 |
| FEAT-005 | Pass-through of transfers that fit the M side | Required | Always present | REQ-FUNC-003, REQ-FUNC-012 |
| FEAT-006 | AXI4 top module with AxQOS and AxREGION | Required | m_vlsit_axi4_downsizer | REQ-FUNC-024, REQ-IF-001 |
| FEAT-007 | AXI3 top module with write data interleaving by WID | Required | m_vlsit_axi3_downsizer | REQ-FUNC-021, REQ-FUNC-022, REQ-FUNC-024, REQ-PARAM-005 |
| FEAT-008 | Several transactions in flight, one ID at a time | Required | Always present | REQ-FUNC-019, REQ-FUNC-020, REQ-PARAM-003 |
| FEAT-009 | Exclusive access kept when the result is one legal burst | Required | Always present | REQ-FUNC-011 |
| FEAT-010 | Merge of the responses of all parts, worst response first | Required | Always present | REQ-FUNC-016, REQ-FUNC-018, REQ-ERR-001 |
| FEAT-011 | Register slice on each channel, each one removable | Optional | PARA_AXI_AW_SLICE_EN and the four similar parameters | REQ-IF-003, REQ-IF-005, REQ-PPA-001 |

### 1.4 Real-world applications of the features

The user confirmed both application sets on 2026-12-24: set A, CPU, DMA and network-on-chip (NoC) ports to narrow memories and peripherals; set B, neural processing unit (NPU) and DMA ports of 512 to 1024 bits (ASM-003).

| Feature ID | Real-world application (named system, example product) | What the application needs from the feature | Typical values | Consequence if missing or wrong | Requirements | Source |
|---|---|---|---|---|---|---|
| FEAT-001 | 512-bit data port of an NPU in a smart-camera SoC that writes its status to a 32-bit peripheral bus and its tensors to a 64-bit SRAM | One converter covers every ratio between the wide port and the narrow target | S 512 to 1024 bit, M 32 to 128 bit, ratio 8 to 32 | The NPU cannot reach the peripheral, or two converters in series are needed | REQ-FUNC-001, REQ-FUNC-002, REQ-PARAM-001 | User answer 2026-12-24, set B (ASM-003) |
| FEAT-002 | 1024-bit DMA of the same NPU SoC that copies a 4 KB page into a 32-bit SRAM | A long burst is split at the legal length and nowhere else | 4096 bytes = 1024 beats of 4 bytes = 4 bursts of 256 | An illegal burst length hangs the SRAM controller | REQ-FUNC-004, REQ-FUNC-008, REQ-FUNC-009 | User answer 2026-12-24, set B (ASM-003) |
| FEAT-003 | 128-bit application CPU of an industrial gateway that loads instruction cache lines from a 32-bit boot SRAM | The word that the CPU waits for arrives first | 64-byte line, WRAP of 4 beats of 16 bytes, becomes WRAP of 16 beats of 4 bytes | The CPU waits for up to 12 more beats on each miss, and boot takes longer | REQ-FUNC-005, REQ-FUNC-006 | User answer 2026-12-24, set A (ASM-003) |
| FEAT-004 | 128-bit DMA of the gateway that writes the 32-bit data FIFO window of a serial audio interface | Each beat repeats the same address range | FIXED of 4 beats of 16 bytes at one 16-byte window, 4 bursts of 4 beats | Audio samples are written past the FIFO into other registers | REQ-FUNC-007 | User answer 2026-12-24, set A (ASM-003) |
| FEAT-005 | Device driver on the gateway CPU that writes a 32-bit control register of a timer | One store makes one bus transfer of the same size | 1 beat of 4 bytes, 1 M-side beat | A register with a side effect is accessed two times | REQ-FUNC-003, REQ-FUNC-012 | User answer 2026-12-24, set A (ASM-003) |
| FEAT-006 | 256-bit NoC of a display controller SoC with a 32-bit HyperRAM or OSPI memory port | Priority and region information reach the memory port | QOS 4 bit, REGION 4 bit, bursts up to 256 beats | Display reads lose their priority and the picture shows gaps | REQ-FUNC-024, REQ-IF-001 | User answer 2026-12-24, set A (ASM-003) |
| FEAT-007 | Older AXI3 DMA controller in a set-top box SoC that mixes the write data of two streams | Write beats of two IDs can alternate and still reach the right address | 2 streams, bursts up to 16 beats | Data of one stream lands in the buffer of the other | REQ-FUNC-021, REQ-FUNC-022, REQ-FUNC-024, REQ-PARAM-005 | User answer 2026-12-24, set A (ASM-003) |
| FEAT-008 | NPU of the smart camera that fetches 64-byte descriptors through a 64-bit port | The next descriptor is requested before the first one has arrived | 4 reads in flight, 8 beats of 8 bytes for each descriptor | Every fetch pays the full memory latency and the NPU waits | REQ-FUNC-019, REQ-FUNC-020, REQ-PARAM-003 | User answer 2026-12-24, set B (ASM-003) |
| FEAT-009 | Real-time operating system on the 128-bit gateway CPU with a semaphore in the 32-bit SRAM | An exclusive pair up to 16 M-side beats still works as an exclusive pair | 4 or 8 bytes per semaphore, at most 64 bytes with M 32 bit | Two tasks take the same semaphore, or no task ever gets it | REQ-FUNC-011 | User answer 2026-12-24, decision on exclusive access (DEC-007) |
| FEAT-010 | Boot ROM code of the gateway that reads an image from an OSPI memory with one bad block | One failed narrow beat marks the wide beat that contains it | 4 narrow responses for each 16-byte beat, 1 merged response | Corrupted code is executed as good code | REQ-FUNC-016, REQ-FUNC-018, REQ-ERR-001 | User answer 2026-12-24, set A (ASM-003) |
| FEAT-011 | 1 GHz NPU subsystem with long wires, and a 200 MHz peripheral subsystem of the same SoC | Fast designs keep the registers, slow designs remove them to save area and latency | 5 slices, about 630 of 1700 flops in the default configuration, 1 cycle each | Timing is not met, or area and latency are wasted | REQ-IF-003, REQ-IF-005, REQ-PPA-001 | User answer 2026-12-24, decision on slices (DEC-004) |

## 2. Normative references and precedence

### 2.1 Normative references

| Ref ID | Document and revision | Applicable clauses | Authority / notes |
|---|---|---|---|
| REF-001 | Arm, AMBA AXI and ACE Protocol Specification, IHI 0022 Issue H.c | A3.2, A3.3.1 (handshake and channel dependencies), A3.4.1 (burst rules, 4KB), A3.4.2 (transfer address), A3.4.4 (strobes, narrow transfers), A3.4.5 (responses), A4.3 (Modifiable), A5 (ordering), A7.1 and A7.2 (atomicity, exclusive) | Protocol authority. Read from the PDF copy of the user; no converted Markdown copy is kept with the skill (OPEN-001) |
| REF-002 | Decisions of section 20, confirmed by the user on 2026-12-24 | Section 20 | Product behavior |
| REF-003 | VLSIT RTL Design Rules v2, VLSIT_RTL_Design_Rule.md | All applicable rules | Mandatory RTL coding, hierarchy, reset, CDC, and naming baseline |
| REF-004 | IEEE 1800-2017 SystemVerilog | Synthesizable subset | Subject to REF-003 |
| REF-005 | VLSIT CSR Specification Template workbook | Not used | The IP has no software-visible registers |
| REF-006 | Arm, AMBA AXI Protocol Specification v1.0, IHI 0022B | 8.4 and 8.5 (write ordering, write data interleaving) | Authority for AXI3 write interleaving. Taken from the study in `014_AXI4_Upsizer/research/axi3_write_interleave_source.md` |

### 2.2 Source-of-truth and conflict handling

1. REF-001 defines protocol behavior; REF-006 defines AXI3 write interleaving.
2. The decisions of section 20 define product behavior within the freedom of the protocol.
3. REF-003 is mandatory for the RTL. A conflict is solved by a change of this specification, not by an RTL exception.
4. The cycle model `verification/models/dns_cycle_model.py` is an executable illustration of this specification. If they differ, this specification decides.
5. This file defines IP behavior. The module files under `modules/` narrow it and never override it.

**Naming rule:** the default naming rule of the skill vlsit-rtl-generator, VLSIT_RTL_Design_Rule.md v2, section 2 (path `reference/templates/VLSIT_RTL_Design_Rule.md` of the specification skill, version v2). Protocol ports are `i_axi_` or `o_axi_` followed by the signal name, where the direction is that at the boundary of the module.

### 2.3 Compliance declaration

| Standard | Revision / profile | Role implemented | Options | Deviations |
|---|---|---|---|---|
| AMBA AXI4 | IHI 0022H.c, AXI4 | Subordinate on the S side, Manager on the M side | AxQOS and AxREGION present; no USER signals | Non-modifiable transactions wider than M are split, which REF-001 A4.3.1 permits for a downsizer (ASM-004). No split indication is given |
| AMBA AXI3 | IHI 0022H.c and IHI 0022B, AXI3 | Subordinate on the S side, Manager on the M side | WID, 2-bit AxLOCK, 4-bit AxLEN | As above. Write interleaving is limited to PARA_AXI_WR_INTERLEAVE_DEPTH streams |

## 3. Requirements and traceability

Symbols: S and M are the data widths in bits. `lm` is log2(M / 8). BL is AxLEN + 1. LMAX is the longest INCR burst of the profile: 256 in the AXI4 top, 16 in the AXI3 top. A **slot** is one M-bit part of the S-side data bus; slot 0 holds the lowest bytes.

| ID | Requirement using shall/should/may | Source | Applies to | Verification method |
|---|---|---|---|---|
| REQ-FUNC-001 | The IP shall transfer every S-side transaction to the M side so that the bytes written or read, their addresses and their values are the same on both sides. | REF-001 A3.4.4 | All | Simulation with a byte scoreboard |
| REQ-FUNC-002 | The IP shall convert a transaction when AxSIZE is greater than `lm`, for every value of AxBURST, AxCACHE and AxLOCK. It shall pass every other transaction through. | REF-001 A4.3.1; DEC-006 | All | Simulation, assertion |
| REQ-FUNC-003 | For a pass-through transaction the IP shall drive AxADDR, AxLEN, AxSIZE, AxBURST and AxLOCK unchanged and shall make one M-side beat for each S-side beat. | REF-001 A3.4.4, A4.3.1 | All | Simulation, assertion |
| REQ-FUNC-004 | The IP shall convert an INCR transaction into one segment of type INCR with AxSIZE = `lm`, that starts at AxADDR and ends at the last byte of the last S-side beat (section 10.2, OP-001). | REF-001 A3.4.1, A3.4.2 | All | Simulation, assertion |
| REQ-FUNC-005 | The IP shall convert a WRAP transaction whose container has at most 16 M-side beats into one WRAP burst with the same AxADDR and AxSIZE = `lm`. | REF-001 A3.4.1; DEC-006 | All | Simulation, assertion |
| REQ-FUNC-006 | The IP shall convert a WRAP transaction whose container has more than 16 M-side beats into an INCR segment from AxADDR to the end of the container and, when AxADDR is not the start of the container, a second INCR segment from the start of the container to AxADDR. | REF-001 A3.4.1; DEC-006 | All | Simulation, assertion |
| REQ-FUNC-007 | The IP shall convert a FIXED transaction of BL beats into BL segments of type INCR. Each segment shall start at AxADDR and end at the last byte of the S-side beat. | REF-001 A3.4.1; DEC-006 | All | Simulation, assertion |
| REQ-FUNC-008 | The IP shall cut every INCR segment into bursts of LMAX beats, with the rest in the last burst. Each burst after the first shall start at the M-aligned address that follows the previous burst. | REF-001 A3.4.1 | All | Simulation, assertion |
| REQ-FUNC-009 | No M-side burst shall cross a 4KB boundary, be longer than LMAX beats, or, for types other than INCR, be longer than 16 beats. | REF-001 A3.4.1 | All | Assertion, protocol checker |
| REQ-FUNC-010 | The IP shall drive AxID, AxCACHE, AxPROT and, in the AXI4 profile, AxQOS and AxREGION of every M-side burst with the values of the S-side transaction. | REF-001 A4.3.1 | All | Simulation, assertion |
| REQ-FUNC-011 | For a converted transaction with AxLOCK = 1 (exclusive) the IP shall keep AxLOCK = 1 when the result is one burst of at most 16 beats, and shall drive AxLOCK = 0 on every burst otherwise. AXI3 locked accesses (AxLOCK = 2) shall keep their value on every burst. | REF-001 A7.2.4; DEC-007 | All | Simulation, assertion |
| REQ-FUNC-012 | The IP shall compute the first and last slot of every S-side beat from the transfer address of REF-001 A3.4.2: first slot = address bits [log2(S/8)-1:lm], last slot = the same bits of the last byte of the beat. | REF-001 A3.4.2, A3.4.4 | All | Simulation, assertion |
| REQ-FUNC-013 | The IP shall send each S-side W beat as one M-side W beat for each slot from the first to the last, with the WDATA and WSTRB of that slot. It shall send a slot also when its strobes are all 0. WLAST shall be 1 on the last beat of each M-side burst only. | REF-001 A3.4.4; DEC-010 | All | Simulation, assertion |
| REQ-FUNC-014 | WREADY on the S side shall be 0 while no accepted AW transaction has S-side W beats to take. In the AXI4 top the W beats shall be assigned to the AW transactions in the order of acceptance. | REF-001 A3.3.1, A5 | All | Simulation, assertion |
| REQ-FUNC-015 | The IP shall present the AWVALID of a burst before or in the same cycle as the first W beat of that burst, and shall not wait for AWREADY before it presents WVALID. | REF-001 A3.3.1 | All | Simulation, assertion |
| REQ-FUNC-016 | The IP shall collect the M-side R beats of one S-side beat, put each into its slot, drive RDATA bits of the other slots to 0, and send one S-side R beat with the RID of the transaction and the merged RRESP. RLAST shall be 1 on the last S-side beat only. | REF-001 A3.4.4, A3.4.5 | All | Simulation, assertion |
| REQ-FUNC-017 | The IP shall not use the M-side RLAST and the S-side WLAST. It shall find the end of a burst from its own counters. | DEC-009 | All | Inspection, simulation |
| REQ-FUNC-018 | The IP shall send exactly one S-side B response for each accepted AW, after the last M-side B of that AW, with the merged BRESP of all its bursts. | REF-001 A3.4.5 | All | Simulation, assertion |
| REQ-FUNC-019 | The IP shall accept a read transaction from its AR stage only when no read is in flight, or when all reads in flight have the same ARID and their number is below PARA_AXI_RD_OUTSTANDING_DEPTH. Requests shall reach the M side in the order of acceptance. | DEC-005 | All | Simulation, assertion |
| REQ-FUNC-020 | In the AXI4 top the rule of REQ-FUNC-019 shall apply to write transactions with AWID and PARA_AXI_WR_OUTSTANDING_DEPTH. | DEC-005 | AXI4 top | Simulation, assertion |
| REQ-FUNC-021 | The AXI3 top shall have PARA_AXI_WR_INTERLEAVE_DEPTH write lanes. A write transaction shall go to the lane that holds its AWID, else to a free lane, else it shall wait. Each lane shall hold at most PARA_AXI_WR_OUTSTANDING_DEPTH transactions and shall be free after the last B of its last transaction. | REF-006 8.5; DEC-008 | AXI3 top | Simulation, assertion |
| REQ-FUNC-022 | The AXI3 top shall give each S-side W beat to the lane whose AWID equals its WID and shall carry the WID to the M side. The first data beats shall follow the order of the addresses. With an interleave depth above 1, it shall present an M-side AW only when all beats of that burst are inside the IP, and shall send the beats of one burst without beats of another burst between them. With an interleave depth of 1, it shall present an M-side AW only when the W stage holds the first beat of that burst. | REF-006 8.4, 8.5; DEC-018 | AXI3 top | Simulation, assertion |
| REQ-FUNC-023 | A W beat whose WID matches no lane with pending beats shall wait in the W input stage without loss. | DEC-008 | AXI3 top | Simulation |
| REQ-FUNC-024 | The AXI4 top shall implement the AXI4 profile (8-bit AxLEN, 1-bit AxLOCK, AxQOS, AxREGION, no WID). The AXI3 top shall implement the AXI3 profile (4-bit AxLEN, 2-bit AxLOCK, WID, no AxQOS, no AxREGION). | REF-001 A2 | Both tops | Protocol checker, lint |
| REQ-IF-001 | The S side shall be an AXI subordinate and the M side an AXI manager, each with the five channels of the profile and no USER signals. | REF-001 A2 | All | Protocol checker, lint |
| REQ-IF-002 | A VALID output shall stay 1 with stable payload until its READY input is 1. A VALID output shall not depend on the READY input of its channel. | REF-001 A3.2.1, A3.3.1 | All | Assertion, formal |
| REQ-IF-003 | With all five slices enabled, no output shall depend combinationally on an input. | DEC-004 | All slices enabled | Structural analysis |
| REQ-IF-004 | While i_rst_n_axi is 0, every VALID and READY output shall be 0. After the release, every READY output shall stay 0 until the first rising edge of i_clk_axi. With a slice disabled, READY shall also follow the READY input of the other side. | REF-001 A3.1.2; DEC-004 | All | Reset test, assertion |
| REQ-IF-005 | Each PARA_AXI_AW_SLICE_EN, PARA_AXI_W_SLICE_EN, PARA_AXI_B_SLICE_EN, PARA_AXI_AR_SLICE_EN and PARA_AXI_R_SLICE_EN with the value 0 shall replace the slice of its channel by wires and shall change latency only, not function. | DEC-004 | All | Simulation |
| REQ-CLK-001 | Both sides shall use the one clock i_clk_axi, rising edge. The IP shall contain no clock-domain crossing. | DEC-002 | All | Inspection |
| REQ-RESET-001 | i_rst_n_axi shall be active low, asserted asynchronously and released synchronously to i_clk_axi outside the IP. It shall set every control register to the value of section 7.3. | REF-003; ASM-002 | All | Reset test |
| REQ-RESET-002 | A reset shall discard every transaction in flight. | ASM-002 | All | Reset test |
| REQ-PARAM-001 | PARA_AXI_S_DATA_W and PARA_AXI_M_DATA_W shall each be a power of 2 from 8 to 1024, with M smaller than S. | REF-001 A2; DEC-002 | All | Simulation of the extremes |
| REQ-PARAM-002 | PARA_AXI_ADDR_W shall be 12 to 64 and PARA_AXI_ID_W shall be 1 to 32. | DEC-002 | All | Simulation of the extremes |
| REQ-PARAM-003 | PARA_AXI_WR_OUTSTANDING_DEPTH and PARA_AXI_RD_OUTSTANDING_DEPTH shall each be a power of 2 of at least 2. | DEC-002 | All | Simulation |
| REQ-PARAM-004 | PARA_AXI_WR_BURST_DEPTH shall be a power of 2 of at least 2. It sets how many M-side write bursts of one lane may wait for their response. | DEC-011 | All | Simulation |
| REQ-PARAM-005 | PARA_AXI_WR_INTERLEAVE_DEPTH shall be 1 to 8 and shall exist in the AXI3 top only. | DEC-008 | AXI3 top | Simulation |
| REQ-PARAM-006 | The IP shall not check its parameters. The behavior outside REQ-PARAM-001 to REQ-PARAM-005 is not specified, and the integrator shall not use such values. | DEC-009 | All | Inspection |
| REQ-ERR-001 | The IP shall merge two responses into the one with the higher priority: DECERR, then SLVERR, then OKAY, then EXOKAY. RRESP shall be merged over the M-side beats of one S-side beat, and BRESP over the M-side bursts of one transaction. | REF-001 A3.4.5, A7.2.5; DEC-012 | All | Simulation, assertion |
| REQ-ERR-002 | After an error response the IP shall go on with the rest of the transaction. It shall transfer all beats and shall not drop, shorten or repeat a burst. | DEC-012 | All | Simulation |
| REQ-ERR-003 | The IP shall not create a response of its own and shall have no timeout. | DEC-009 | All | Simulation, inspection |
| REQ-ERR-004 | The IP shall not detect illegal input. Its behavior for an input that violates REF-001 is not specified. | DEC-009 | All | Inspection |
| REQ-PERF-001 | Without backpressure the AXI4 top shall transfer one M-side beat per cycle on W and on R, also between bursts and between transactions of the same ID, when the requests are waiting. | DEC-003 | AXI4 top | Simulation |
| REQ-PERF-002 | Without backpressure the AXI3 top shall lose at most one cycle on W for each M-side burst. | DEC-008 | AXI3 top | Simulation |
| REQ-PERF-003 | The latencies shall be those of the table in section 10.3. | DEC-003, DEC-004 | All | Simulation |
| REQ-PPA-001 | With all slices enabled, every register-to-register path shall have fewer than 10 logic levels, for a target clock of 1 GHz. | DEC-003 | All slices enabled | Synthesis and static timing analysis |
| REQ-RTL-001 | The RTL shall have the hierarchy of section 14.2. The two top modules shall hold their interface, parameters, interconnect and instances only. | REF-003 HIE rules | All | Inspection |
| REQ-RTL-002 | The RTL shall follow REF-003 and shall contain no latch. | REF-003 | All | Rule checker, lint |
| REQ-RTL-003 | Payload registers shall have no reset and shall be used only while the valid flag that guards them is 1. | REF-003 | All | Inspection, assertion |
| REQ-RTL-004 | The RTL shall compute segment lengths with the XOR form of section 10.2 and shall contain no multiplier, divider or remainder operator. | DEC-003 | All | Inspection, equivalence with the model |
| REQ-VER-001 | The testbench shall contain a manager model, a subordinate model with byte memory, a byte scoreboard and protocol checkers on both sides. Its expected values shall not come from the RTL. | DEC-013 | All | Review |
| REQ-VER-002 | Every configuration of section 4 shall run with at least three recorded random seeds. | DEC-013 | All | Simulation |
| REQ-PD-001 | The IP shall need one clock constraint and no timing exception. | DEC-002 | All | Constraint inspection |

## 4. Features and configurations

| Configuration ID | Enabled features | Disabled features | Interfaces / widths | Intended use | Verification target |
|---|---|---|---|---|---|
| CFG-AXI4-DEF | All of the AXI4 top, all slices | WID | AXI4, S 128, M 32, address 32, ID 4, depths 4 | Default configuration | TEST-001 to TEST-020 |
| CFG-AXI4-BYP | All of the AXI4 top | All slices | As CFG-AXI4-DEF | Low latency, low clock | TEST-017, TEST-018 |
| CFG-AXI3-DEF | All of the AXI3 top, all slices | AxQOS, AxREGION | AXI3, S 128, M 32, interleave depth 2 | AXI3 systems | TEST-013, TEST-018 |
| CFG-AXI3-IL4 | All of the AXI3 top | AxQOS, AxREGION, slices of W, B, AR and R | AXI3, S 128, M 32, write depth 8, interleave depth 4, AW slice only | Four interleaved streams | TEST-013, TEST-018 |
| CFG-AXI3-BYP | All of the AXI3 top | All slices, AxQOS, AxREGION | As CFG-AXI3-DEF | Low latency, low clock | TEST-017, TEST-018 |
| CFG-MIN-RATIO | All | WID | AXI4, S 1024, M 512 | Smallest ratio | TEST-016, TEST-018 |
| CFG-MAX-RATIO | All | WID | AXI4, S 1024, M 8 | Largest ratio, 128 slots | TEST-016, TEST-018 |
| CFG-MAX-AXI3 | All | AxQOS, AxREGION | AXI3, S 1024, M 8 | Most bursts for one request: 128 | TEST-016, TEST-018 |
| CFG-DEPTH-2 | All | WID | AXI4, S 128, M 32, depths 2 | Queues full | TEST-011, TEST-018 |

WID and PARA_AXI_WR_INTERLEAVE_DEPTH are absent from the AXI4 top. AxQOS and AxREGION are absent from the AXI3 top. A register slice with its enable parameter at 0 is replaced by wires. Illegal combinations: M not smaller than S, a width that is not a power of 2 or is outside 8 to 1024, a depth that is not a power of 2 or is below 2, an interleave depth outside 1 to 8. The IP does not check them (REQ-PARAM-006).

## 5. Architecture

### 5.1 Overview and block responsibilities

The write path and the read path are independent. Both use the same splitter, the same beat address block and the same register slice.

**One ID at a time.** Read transactions in flight always have the same ARID. AXI guarantees that data of one ID return in order and are not interleaved, so the IP needs no reorder buffer and puts no extra condition on the subordinate. A request with another ID waits. The cost is lost parallelism when a manager alternates IDs (DEC-005).

**No wide write buffer.** One S-side write beat is held in one stage while its slots leave one after the other. The bursts are known before the data leave, because the splitter works on the request.

**Lanes.** The state of one write ID is a lane. The AXI4 top has one lane. The AXI3 top has PARA_AXI_WR_INTERLEAVE_DEPTH lanes, one for each write stream that may be interleaved. With two or more lanes, each lane has a buffer for the longest M-side burst, 16 beats. A burst goes to the M side only when all its beats are inside the IP. This removes a deadlock: without the buffer, a burst could wait on the M side for data that are behind a beat of another ID on the S side (BUG-004, DEC-018).

| Block | Responsibility | Inputs / outputs | Clock/reset domain | State or storage |
|---|---|---|---|---|
| m_vlsit_dns_run_flag | Keeps every READY output low until the first clock edge after the reset | Reset in, `o_run` out | CLK-AXI / RST-AXI | 1 flop |
| m_vlsit_dns_wr_path | AW acceptance, W serialisation, B routing | S-side AW, W, B; M-side AW, W, B | CLK-AXI / RST-AXI | AW stage, W stages, three slices |
| m_vlsit_dns_wr_lane | State of one write ID: splitter, burst lengths, merged response | Request in, burst, slots and response out | CLK-AXI / RST-AXI | Length and response queues, counters |
| m_vlsit_dns_rd_path | AR acceptance, ID rule, R packing | S-side AR, R; M-side AR, R | CLK-AXI / RST-AXI | AR stage, word register, two slices |
| m_vlsit_dns_burst_split | Turns one request into its M-side bursts, one burst per cycle | Request in, burst out | CLK-AXI / RST-AXI | Decode stage, loop stage, FSM |
| m_vlsit_dns_beat_addr | Gives the slots of each S-side beat | Request attributes in, slots out | CLK-AXI / RST-AXI | Attribute queue, beat counter |
| m_vlsit_dns_slice | Optional register slice | One channel in, one channel out | CLK-AXI / RST-AXI | Two entries, or none |
| m_vlsit_sfifo_1clk | Show-ahead queue made of registers (reused) | Push, pop, head | CLK-AXI / RST-AXI | Section 10.5 |

### 5.2 Block diagram

![Block diagram of m_vlsit_axi4_downsizer](figures/dns_block_diagram.svg)

```json
{
 "page_name": "BLOCK_DIAGRAM",
 "out_name": "dns_block_diagram.drawio",
 "table_suffix": "",
 "layout": {
  "gap_h": 100,
  "gap_v": 120,
  "margin": 40,
  "block_h": 80
 },
 "top": {
  "frame_label": [
   "TOP",
   "(m_vlsit_axi4_downsizer)"
  ],
  "block_label": [
   "TOP",
   "(m_vlsit_axi4_downsizer)"
  ],
  "block_row": [
   "TOP (m_vlsit_axi4_downsizer)",
   "AXI4 downsizer. The AXI3 top has the same blocks.",
   "Section 14.2"
  ]
 },
 "frame_row": [
  "TOP (m_vlsit_axi4_downsizer) frame",
  "AXI4 downsizer. The AXI3 top has the same blocks.",
  "Section 14.2"
 ],
 "frame_interfaces": [
  "SAW",
  "SW",
  "SB",
  "MAW",
  "MW",
  "MB",
  "SAR",
  "SR",
  "MAR",
  "MR",
  "CRAXI"
 ],
 "blocks": [
  {
   "key": "W",
   "label": [
    "u_wr_path",
    "(m_vlsit_dns_wr_path)"
   ],
   "width": 240,
   "row": 0,
   "col": 0,
   "row_name": "u_wr_path (m_vlsit_dns_wr_path)",
   "function": "Write path. It accepts write requests, turns each into the bursts of the narrow side, cuts every wide write beat into narrow beats, and returns one merged response for each request.",
   "source": "Section 14.2, 10.2"
  },
  {
   "key": "R",
   "label": [
    "u_rd_path",
    "(m_vlsit_dns_rd_path)"
   ],
   "width": 240,
   "row": 2,
   "col": 0,
   "row_name": "u_rd_path (m_vlsit_dns_rd_path)",
   "function": "Read path. It accepts read requests, turns each into the bursts of the narrow side, and packs the narrow read beats into wide read beats with one merged response for each wide beat.",
   "source": "Section 14.2, 10.2"
  },
  {
   "key": "RUN",
   "label": [
    "u_run_flag",
    "(m_vlsit_dns_run_flag)"
   ],
   "width": 260,
   "row": 1,
   "col": 1,
   "row_name": "u_run_flag (m_vlsit_dns_run_flag)",
   "function": "One register that is 0 in reset and 1 from the first clock edge after it. It keeps every ready output low until then.",
   "source": "Section 14.2, 10.2"
  }
 ],
 "connectors": [
  {
   "id": "RUNW",
   "src": "RUN",
   "src_side": "L",
   "dst": "W",
   "dst_side": "B"
  },
  {
   "id": "RUNR",
   "src": "RUN",
   "src_side": "B",
   "dst": "R",
   "dst_side": "T"
  }
 ],
 "externals": [
  {
   "id": "SAW",
   "block": "W",
   "side": "L",
   "dir": "in",
   "pos": 0,
   "text": [
    "SAW",
    "AW (sub)"
   ]
  },
  {
   "id": "SW",
   "block": "W",
   "side": "L",
   "dir": "in",
   "pos": 0,
   "text": [
    "SW",
    "W (sub)"
   ]
  },
  {
   "id": "SB",
   "block": "W",
   "side": "L",
   "dir": "out",
   "pos": 0,
   "text": [
    "SB",
    "B (sub)"
   ]
  },
  {
   "id": "MAW",
   "block": "W",
   "side": "R",
   "dir": "out",
   "pos": 0,
   "text": [
    "MAW",
    "AW (mgr)"
   ]
  },
  {
   "id": "MW",
   "block": "W",
   "side": "R",
   "dir": "out",
   "pos": 0,
   "text": [
    "MW",
    "W (mgr)"
   ]
  },
  {
   "id": "MB",
   "block": "W",
   "side": "T",
   "dir": "in",
   "pos": 0,
   "text": [
    "MB",
    "B (mgr)"
   ]
  },
  {
   "id": "SAR",
   "block": "R",
   "side": "L",
   "dir": "in",
   "pos": 0,
   "text": [
    "SAR",
    "AR (sub)"
   ]
  },
  {
   "id": "SR",
   "block": "R",
   "side": "L",
   "dir": "out",
   "pos": 0,
   "text": [
    "SR",
    "R (sub)"
   ]
  },
  {
   "id": "MAR",
   "block": "R",
   "side": "R",
   "dir": "out",
   "pos": 0,
   "text": [
    "MAR",
    "AR (mgr)"
   ]
  },
  {
   "id": "MR",
   "block": "R",
   "side": "R",
   "dir": "in",
   "pos": 0,
   "text": [
    "MR",
    "R (mgr)"
   ]
  },
  {
   "id": "CRAXI",
   "block": "R",
   "side": "B",
   "dir": "in",
   "pos": 0,
   "text": [
    "CRAXI",
    "i_clk_axi, i_rst_n_axi"
   ]
  }
 ],
 "nets": [
  {
   "entry": "CRAXI",
   "sinks": [
    {
     "id": "CK0",
     "block": "W",
     "side": "L",
     "pos": 10
    },
    {
     "id": "CK1",
     "block": "R",
     "side": "L",
     "pos": 10
    },
    {
     "id": "CK2",
     "block": "RUN",
     "side": "R",
     "pos": 10
    }
   ]
  }
 ],
 "interfaces": [
  {
   "id": "SAW",
   "name": "AXI write address channel, subordinate side",
   "category": "AXI4 or AXI3",
   "active": "external manager -> TOP",
   "signals": "i_axi_awvalid, i_axi_awid, i_axi_awaddr, i_axi_awlen, i_axi_awsize, i_axi_awburst, i_axi_awlock, i_axi_awcache, i_axi_awprot, i_axi_awqos, i_axi_awregion; ready: o_axi_awready"
  },
  {
   "id": "SW",
   "name": "AXI write data channel, subordinate side (S bits)",
   "category": "AXI4 or AXI3",
   "active": "external manager -> TOP",
   "signals": "i_axi_wvalid, i_axi_wid (AXI3), i_axi_wdata, i_axi_wstrb, i_axi_wlast; ready: o_axi_wready"
  },
  {
   "id": "SB",
   "name": "AXI write response channel, subordinate side",
   "category": "AXI4 or AXI3",
   "active": "TOP -> external manager",
   "signals": "o_axi_bvalid, o_axi_bid, o_axi_bresp; ready: i_axi_bready"
  },
  {
   "id": "MAW",
   "name": "AXI write address channel, manager side",
   "category": "AXI4 or AXI3",
   "active": "TOP -> external subordinate",
   "signals": "o_axi_awvalid, o_axi_awid, o_axi_awaddr, o_axi_awlen, o_axi_awsize, o_axi_awburst, o_axi_awlock, o_axi_awcache, o_axi_awprot, o_axi_awqos, o_axi_awregion; ready: i_axi_awready"
  },
  {
   "id": "MW",
   "name": "AXI write data channel, manager side (M bits)",
   "category": "AXI4 or AXI3",
   "active": "TOP -> external subordinate",
   "signals": "o_axi_wvalid, o_axi_wid (AXI3), o_axi_wdata, o_axi_wstrb, o_axi_wlast; ready: i_axi_wready"
  },
  {
   "id": "MB",
   "name": "AXI write response channel, manager side",
   "category": "AXI4 or AXI3",
   "active": "external subordinate -> TOP",
   "signals": "i_axi_bvalid, i_axi_bid, i_axi_bresp; ready: o_axi_bready"
  },
  {
   "id": "SAR",
   "name": "AXI read address channel, subordinate side",
   "category": "AXI4 or AXI3",
   "active": "external manager -> TOP",
   "signals": "i_axi_arvalid, i_axi_arid, i_axi_araddr, i_axi_arlen, i_axi_arsize, i_axi_arburst, i_axi_arlock, i_axi_arcache, i_axi_arprot, i_axi_arqos, i_axi_arregion; ready: o_axi_arready"
  },
  {
   "id": "SR",
   "name": "AXI read data channel, subordinate side (S bits)",
   "category": "AXI4 or AXI3",
   "active": "TOP -> external manager",
   "signals": "o_axi_rvalid, o_axi_rid, o_axi_rdata, o_axi_rresp, o_axi_rlast; ready: i_axi_rready"
  },
  {
   "id": "MAR",
   "name": "AXI read address channel, manager side",
   "category": "AXI4 or AXI3",
   "active": "TOP -> external subordinate",
   "signals": "o_axi_arvalid, o_axi_arid, o_axi_araddr, o_axi_arlen, o_axi_arsize, o_axi_arburst, o_axi_arlock, o_axi_arcache, o_axi_arprot, o_axi_arqos, o_axi_arregion; ready: i_axi_arready"
  },
  {
   "id": "MR",
   "name": "AXI read data channel, manager side (M bits)",
   "category": "AXI4 or AXI3",
   "active": "external subordinate -> TOP",
   "signals": "i_axi_rvalid, i_axi_rid, i_axi_rdata, i_axi_rresp, i_axi_rlast; ready: o_axi_rready"
  },
  {
   "id": "RUNW",
   "name": "Run enable of the write path",
   "category": "custom",
   "active": "u_run_flag -> u_wr_path",
   "signals": "w_run"
  },
  {
   "id": "RUNR",
   "name": "Run enable of the read path",
   "category": "custom",
   "active": "u_run_flag -> u_rd_path",
   "signals": "w_run"
  },
  {
   "id": "CRAXI",
   "name": "Clock and reset",
   "category": "custom",
   "active": "SoC -> TOP",
   "signals": "SoC -> TOP: i_clk_axi, i_rst_n_axi"
  }
 ],
 "legend_note": "Solid block: module instance. Dashed block: function written in the RTL of the framed module.",
 "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 5-1. Top frame with the instances of the write path, the read path and the run flag. The AXI3 top has the same blocks. CRAXI is the clock and reset of every block; it is drawn at the read path only. Source: `figures/dns_block_diagram.drawio` (draw.io, VLSIT library, generated by `vlsit_spec_diagram.py`).*

### 5.3 Transaction and dataflow

**Write.** (1) The AW stage takes a request and finds a lane for its AWID. (2) The lane decodes the request and makes one M-side burst per cycle. The length of each burst goes into a queue when AWVALID is first presented. (3) The W stage takes an S-side beat and sends its slots, first to last. The length queue decides where WLAST is set. In the AXI3 top with two or more lanes, the slots go into the buffer of the lane first, and the AW select opens a burst when its beats are complete. (4) The lane collects one B for each burst. The last one releases the merged response to the S side and frees the entry.

**Read.** (1) The AR stage takes a request when no other ID is in flight. (2) The splitter makes the bursts. (3) The word register collects the M-side beats of one S-side beat and merges their responses. (4) With the last slot the wide beat goes to the S side. The last beat of the request frees the entry.

<!-- SEQUENCE-DIAGRAM:write_sequence -->
![Sequence of a write that is split into two bursts](figures/dns_write_sequence.svg)

```json
{
 "title": "Write of 65 beats of 16 bytes, S 128 bit, M 32 bit",
 "out_name": "dns_write_sequence.drawio",
 "participants": [
  {
   "id": "MG",
   "label": "Manager"
  },
  {
   "id": "DN",
   "label": "Downsizer"
  },
  {
   "id": "SB",
   "label": "Subordinate"
  }
 ],
 "messages": [
  {
   "src": "MG",
   "dst": "DN",
   "text": "AW, 65 beats"
  },
  {
   "src": "DN",
   "dst": "SB",
   "text": "AW, 256 beats"
  },
  {
   "src": "DN",
   "dst": "SB",
   "text": "AW, 4 beats"
  },
  {
   "src": "MG",
   "dst": "DN",
   "text": "W, 65 wide beats"
  },
  {
   "src": "DN",
   "dst": "SB",
   "text": "W, 256 beats, WLAST"
  },
  {
   "src": "SB",
   "dst": "DN",
   "text": "B of burst 1",
   "kind": "reply"
  },
  {
   "src": "DN",
   "dst": "SB",
   "text": "W, 4 beats, WLAST"
  },
  {
   "src": "SB",
   "dst": "DN",
   "text": "B of burst 2",
   "kind": "reply"
  },
  {
   "src": "DN",
   "dst": "MG",
   "text": "one merged B",
   "kind": "reply"
  }
 ]
}
```

*Figure 5-2. A write of 65 beats of 16 bytes becomes bursts of 256 and 4 beats. The manager gets one response. Source: `figures/dns_write_sequence.drawio` (draw.io, VLSIT library, generated by `vlsit_sequence_diagram.py`).*
<!-- /SEQUENCE-DIAGRAM:write_sequence -->

### 5.4 Invariants

- INV-001: the bytes selected on the M side for a transaction are exactly the bytes that the S-side transaction selects, at the same addresses, in the same order.
- INV-002: no M-side burst crosses a 4KB boundary or is longer than the profile permits.
- INV-003: all read transactions in flight have one ARID; all transactions of one write lane have one AWID; no two busy lanes have the same AWID.
- INV-004: the number of M-side W beats of a burst is AxLEN + 1, and WLAST is on the last one.
- INV-005: an M-side W beat is never valid before the AWVALID of its burst has been presented.
- INV-006: exactly one B response goes to the S side for each accepted AW, after the last M-side B of that AW.
- INV-007: a VALID output stays asserted with stable payload until its READY.
- INV-008: no queue is written when full or read when empty.

## 6. External interfaces and ports

### 6.1 Interface inventory

| Interface ID | Type and revision | Role | Direction at IP boundary | Clock domain | Required / optional | Configurations |
|---|---|---|---|---|---|---|
| IF-001 | AXI4 or AXI3 (IHI 0022H.c) | Subordinate, S side, S bits | AW, W, AR in; B, R out | CLK-AXI | Required | AXI4 profile in the AXI4 top, AXI3 profile in the AXI3 top |
| IF-002 | AXI4 or AXI3 (IHI 0022H.c) | Manager, M side, M bits | AW, W, AR out; B, R in | CLK-AXI | Required | As IF-001 |
| IF-003 | Clock and reset | Inputs | i_clk_axi, i_rst_n_axi | CLK-AXI | Required | All |

### 6.2 Complete port list

A width with two values gives the AXI4 top first, then the AXI3 top. A parameter never adds or removes a port. "Register" in the timing column holds with the slice of the channel enabled (REQ-IF-003).

| Port | Direction | Width | Meaning (function) | Clock domain | Signal type | Reset / idle value | Timing / sampling | Configurations |
|---|---|---:|---|---|---|---|---|---|
| i_clk_axi | Input | 1 | Clock of all logic | CLK-AXI | clock | Not applicable | Rising edge | both tops |
| i_rst_n_axi | Input | 1 | Active-low reset of all control state | CLK-AXI | reset | Not applicable | Asynchronous assertion, synchronous release | both tops |
| i_axi_awid | Input | PARA_AXI_ID_W | Write transaction ID, unchanged | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_awaddr | Input | PARA_AXI_ADDR_W | Start address | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_awlen | Input | 8 (AXI4), 4 (AXI3) | Beats minus 1 | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_awsize | Input | 3 | log2 of the bytes in a beat | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_awburst | Input | 2 | Burst type: 0 FIXED, 1 INCR, 2 WRAP | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_awlock | Input | 1 (AXI4), 2 (AXI3) | Lock: 1 exclusive, 2 locked (AXI3) | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_awcache | Input | 4 | Memory attributes, unchanged | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_awprot | Input | 3 | Protection attributes, unchanged | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_awqos | Input | 4 | Quality of service, unchanged | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, AXI4 top only |
| i_axi_awregion | Input | 4 | Region identifier, unchanged | CLK-AXI | data (valid with AWVALID) | Driven by the connected component | Sampled with the handshake | S side, AXI4 top only |
| i_axi_awvalid | Input | 1 | Write address valid | CLK-AXI | level (held until READY) | Must be 0 in reset | Sampled at the rising edge | S side, both tops |
| o_axi_awready | Output | 1 | Write address ready | CLK-AXI | level | 0 in reset and until the first clock edge | Logic of registers, up to 8 levels (section 17.1.2) | S side, both tops |
| i_axi_wid | Input | PARA_AXI_ID_W | Write data ID | CLK-AXI | data (valid with WVALID) | Driven by the connected component | Sampled with the handshake | S side, AXI3 top only |
| i_axi_wdata | Input | PARA_AXI_S_DATA_W | Write data | CLK-AXI | data (valid with WVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_wstrb | Input | PARA_AXI_S_DATA_W / 8 | Write strobes, one for each byte | CLK-AXI | data (valid with WVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_wlast | Input | 1 | Last beat of the burst. Not used by the IP (REQ-FUNC-017) | CLK-AXI | data (valid with WVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_wvalid | Input | 1 | Write data valid | CLK-AXI | level (held until READY) | Must be 0 in reset | Sampled at the rising edge | S side, both tops |
| o_axi_wready | Output | 1 | Write data ready | CLK-AXI | level | 0 in reset and until the first clock edge | Logic of registers, up to 8 levels (section 17.1.2) | S side, both tops |
| o_axi_bid | Output | PARA_AXI_ID_W | Write response ID | CLK-AXI | data (valid with BVALID) | No reset, not used while VALID is 0 | Register, stable until READY | S side, both tops |
| o_axi_bresp | Output | 2 | Write response, merged | CLK-AXI | data (valid with BVALID) | No reset, not used while VALID is 0 | Register, stable until READY | S side, both tops |
| o_axi_bvalid | Output | 1 | Write response valid | CLK-AXI | level (held until READY) | 0 in reset | Register | S side, both tops |
| i_axi_bready | Input | 1 | Write response ready | CLK-AXI | level | Driven by the connected component | Sampled at the rising edge | S side, both tops |
| i_axi_arid | Input | PARA_AXI_ID_W | Read transaction ID, unchanged | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_araddr | Input | PARA_AXI_ADDR_W | Start address | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_arlen | Input | 8 (AXI4), 4 (AXI3) | Beats minus 1 | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_arsize | Input | 3 | log2 of the bytes in a beat | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_arburst | Input | 2 | Burst type: 0 FIXED, 1 INCR, 2 WRAP | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_arlock | Input | 1 (AXI4), 2 (AXI3) | Lock: 1 exclusive, 2 locked (AXI3) | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_arcache | Input | 4 | Memory attributes, unchanged | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_arprot | Input | 3 | Protection attributes, unchanged | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, both tops |
| i_axi_arqos | Input | 4 | Quality of service, unchanged | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, AXI4 top only |
| i_axi_arregion | Input | 4 | Region identifier, unchanged | CLK-AXI | data (valid with ARVALID) | Driven by the connected component | Sampled with the handshake | S side, AXI4 top only |
| i_axi_arvalid | Input | 1 | Read address valid | CLK-AXI | level (held until READY) | Must be 0 in reset | Sampled at the rising edge | S side, both tops |
| o_axi_arready | Output | 1 | Read address ready | CLK-AXI | level | 0 in reset and until the first clock edge | Logic of registers, up to 8 levels (section 17.1.2) | S side, both tops |
| o_axi_rid | Output | PARA_AXI_ID_W | Read data ID | CLK-AXI | data (valid with RVALID) | No reset, not used while VALID is 0 | Register, stable until READY | S side, both tops |
| o_axi_rdata | Output | PARA_AXI_S_DATA_W | Read data; slots that the beat does not use are 0 | CLK-AXI | data (valid with RVALID) | No reset, not used while VALID is 0 | Register, stable until READY | S side, both tops |
| o_axi_rresp | Output | 2 | Read response, merged | CLK-AXI | data (valid with RVALID) | No reset, not used while VALID is 0 | Register, stable until READY | S side, both tops |
| o_axi_rlast | Output | 1 | Last beat of the burst | CLK-AXI | data (valid with RVALID) | No reset, not used while VALID is 0 | Register, stable until READY | S side, both tops |
| o_axi_rvalid | Output | 1 | Read data valid | CLK-AXI | level (held until READY) | 0 in reset | Register | S side, both tops |
| i_axi_rready | Input | 1 | Read data ready | CLK-AXI | level | Driven by the connected component | Sampled at the rising edge | S side, both tops |
| o_axi_awid | Output | PARA_AXI_ID_W | Write transaction ID, unchanged | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_awaddr | Output | PARA_AXI_ADDR_W | Start address, after conversion | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_awlen | Output | 8 (AXI4), 4 (AXI3) | Beats minus 1, after conversion | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_awsize | Output | 3 | log2 of the bytes in a beat, after conversion | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_awburst | Output | 2 | Burst type: 0 FIXED, 1 INCR, 2 WRAP, after conversion | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_awlock | Output | 1 (AXI4), 2 (AXI3) | Lock: 1 exclusive, 2 locked (AXI3), after conversion | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_awcache | Output | 4 | Memory attributes, unchanged | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_awprot | Output | 3 | Protection attributes, unchanged | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_awqos | Output | 4 | Quality of service, unchanged | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, AXI4 top only |
| o_axi_awregion | Output | 4 | Region identifier, unchanged | CLK-AXI | data (valid with AWVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, AXI4 top only |
| o_axi_awvalid | Output | 1 | Write address valid | CLK-AXI | level (held until READY) | 0 in reset | Register | M side, both tops |
| i_axi_awready | Input | 1 | Write address ready | CLK-AXI | level | Driven by the connected component | Sampled at the rising edge | M side, both tops |
| o_axi_wid | Output | PARA_AXI_ID_W | Write data ID | CLK-AXI | data (valid with WVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, AXI3 top only |
| o_axi_wdata | Output | PARA_AXI_M_DATA_W | Write data | CLK-AXI | data (valid with WVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_wstrb | Output | PARA_AXI_M_DATA_W / 8 | Write strobes, one for each byte | CLK-AXI | data (valid with WVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_wlast | Output | 1 | Last beat of the burst | CLK-AXI | data (valid with WVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_wvalid | Output | 1 | Write data valid | CLK-AXI | level (held until READY) | 0 in reset | Register | M side, both tops |
| i_axi_wready | Input | 1 | Write data ready | CLK-AXI | level | Driven by the connected component | Sampled at the rising edge | M side, both tops |
| i_axi_bid | Input | PARA_AXI_ID_W | Write response ID | CLK-AXI | data (valid with BVALID) | Driven by the connected component | Sampled with the handshake | M side, both tops |
| i_axi_bresp | Input | 2 | Write response | CLK-AXI | data (valid with BVALID) | Driven by the connected component | Sampled with the handshake | M side, both tops |
| i_axi_bvalid | Input | 1 | Write response valid | CLK-AXI | level (held until READY) | Must be 0 in reset | Sampled at the rising edge | M side, both tops |
| o_axi_bready | Output | 1 | Write response ready | CLK-AXI | level | 0 in reset and until the first clock edge | Register | M side, both tops |
| o_axi_arid | Output | PARA_AXI_ID_W | Read transaction ID, unchanged | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_araddr | Output | PARA_AXI_ADDR_W | Start address, after conversion | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_arlen | Output | 8 (AXI4), 4 (AXI3) | Beats minus 1, after conversion | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_arsize | Output | 3 | log2 of the bytes in a beat, after conversion | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_arburst | Output | 2 | Burst type: 0 FIXED, 1 INCR, 2 WRAP, after conversion | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_arlock | Output | 1 (AXI4), 2 (AXI3) | Lock: 1 exclusive, 2 locked (AXI3), after conversion | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_arcache | Output | 4 | Memory attributes, unchanged | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_arprot | Output | 3 | Protection attributes, unchanged | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, both tops |
| o_axi_arqos | Output | 4 | Quality of service, unchanged | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, AXI4 top only |
| o_axi_arregion | Output | 4 | Region identifier, unchanged | CLK-AXI | data (valid with ARVALID) | No reset, not used while VALID is 0 | Register, stable until READY | M side, AXI4 top only |
| o_axi_arvalid | Output | 1 | Read address valid | CLK-AXI | level (held until READY) | 0 in reset | Register | M side, both tops |
| i_axi_arready | Input | 1 | Read address ready | CLK-AXI | level | Driven by the connected component | Sampled at the rising edge | M side, both tops |
| i_axi_rid | Input | PARA_AXI_ID_W | Read data ID | CLK-AXI | data (valid with RVALID) | Driven by the connected component | Sampled with the handshake | M side, both tops |
| i_axi_rdata | Input | PARA_AXI_M_DATA_W | Read data | CLK-AXI | data (valid with RVALID) | Driven by the connected component | Sampled with the handshake | M side, both tops |
| i_axi_rresp | Input | 2 | Read response | CLK-AXI | data (valid with RVALID) | Driven by the connected component | Sampled with the handshake | M side, both tops |
| i_axi_rlast | Input | 1 | Last beat of the burst. Not used by the IP (REQ-FUNC-017) | CLK-AXI | data (valid with RVALID) | Driven by the connected component | Sampled with the handshake | M side, both tops |
| i_axi_rvalid | Input | 1 | Read data valid | CLK-AXI | level (held until READY) | Must be 0 in reset | Sampled at the rising edge | M side, both tops |
| o_axi_rready | Output | 1 | Read data ready | CLK-AXI | level | 0 in reset and until the first clock edge | Logic of registers, 2 levels | M side, both tops |

### 6.3 Protocol behavior

Protocol: REF-001, AXI4 and AXI3 profiles, no USER signals.

- **Handshake.** Every transfer is sampled at the rising edge of i_clk_axi. VALID and payload are held until READY (REQ-IF-002).
- **Outstanding and IDs.** Reads and AXI4 writes: up to the depth parameter, one ID at a time. AXI3 writes: up to PARA_AXI_WR_INTERLEAVE_DEPTH IDs, each up to the depth. The IDs pass unchanged.
- **Ordering.** Requests keep their order on the read channel and in the AXI4 write channel. AXI3 writes of different IDs leave in the order in which their bursts are complete inside the IP, with round robin between lanes that are complete at the same time. The M-side write data of two bursts are never interleaved. AXI3 writes of one ID keep their order.
- **Address, size, burst.** Section 10.2, OP-001. Unaligned starts are supported.
- **Byte enables.** The strobes of each slot pass unchanged. A slot with no strobe set is still sent (REQ-FUNC-013).
- **Attributes.** AxCACHE, AxPROT, AxQOS and AxREGION pass unchanged. A Non-modifiable transaction wider than M is converted, since there is no other way to carry it (ASM-004).
- **Atomicity.** A wide access becomes several narrow accesses. Another manager can see a part of it. Data that need single-copy atomicity wider than M bits shall not be placed behind the IP (ASM-005).

| Case | Legal behavior | Illegal / unsupported case | IP response | Requirement IDs |
|---|---|---|---|---|
| INCR, wide | One or more INCR bursts | None | Converted | REQ-FUNC-004, REQ-FUNC-008 |
| WRAP, container up to 16 M-side beats | One WRAP burst | None | Converted | REQ-FUNC-005 |
| WRAP, larger container | One or two INCR segments | None | Converted | REQ-FUNC-006 |
| FIXED, wide | One INCR segment for each beat | None | Converted | REQ-FUNC-007 |
| AxSIZE not above `lm` | Same burst on the M side | None | Passed through | REQ-FUNC-003 |
| Exclusive, result one burst up to 16 beats | Lock kept | None | EXOKAY possible | REQ-FUNC-011 |
| Exclusive, larger or split result | Lock cleared | Exclusive use is not supported | OKAY, and a write always updates the memory (ERR-003) | REQ-FUNC-011 |
| W data before AW | Beat waits | None | WREADY stays 0 | REQ-FUNC-014 |
| Read with another ID | Waits for the reads in flight | None | ARREADY goes to 0 after one more request | REQ-FUNC-019 |
| AXI3, more interleaved streams than lanes | Not applicable | Illegal for this IP | W channel can block (ERR-005) | REQ-FUNC-021 |
| AxBURST = 3, burst across 4KB, WRAP of illegal length, wrong WLAST | Not applicable | Violates REF-001 | Not specified (ERR-004) | REQ-ERR-004 |

### 6.4 Interrupts and events

**Not required (confirmed by user, 2026-12-24):** the IP has no interrupt or event output; errors are reported by BRESP and RRESP (DEC-002).

## 7. Clock, reset, and power

### 7.1 Clock domains

| Domain | Clock port | Edge | Frequency range | Source | Relationship to other clocks | Gating policy |
|---|---|---|---|---|---|---|
| CLK-AXI | i_clk_axi | Rising | Up to 1 GHz with all slices; no minimum | SoC clock controller | The only clock | No clock gate inside the IP; synthesis may insert gates for the load enables |

### 7.2 CDC and RDC

**Not required (confirmed by user, 2026-12-24):** the IP has one clock and one reset and therefore no crossing (DEC-002). Use `003_AsyncAXI4Bridge` outside the IP for a crossing.

### 7.3 Reset domains and sequencing

| Reset ID | Port | Polarity / assertion | Sync or async | Scope | Deassertion | Reset value |
|---|---|---|---|---|---|---|
| RST-AXI | i_rst_n_axi | Active-low | Asynchronous assertion, synchronous release (ASM-002) | All control registers | Synchronous to i_clk_axi, made outside the IP | Run flag 0; all stage valid flags 0; all counters 0; all queues empty; FSM in ENUM_ST_IDLE; merged responses EXOKAY (the neutral value); slice valid, skid and ready flags 0 |

- **Release.** The run flag and the slice ready flags are set at the first rising edge after the release. The first request can be accepted at the second rising edge.
- **Transactions in flight.** They are lost. The manager and the subordinate are reset together with the IP and hold their VALID outputs at 0 during the reset.
- **Payload.** Payload registers have no reset (REQ-RTL-003). RDATA slots that no M-side beat has written are driven to 0 by a per-slot flag, not by a data reset.
- **Not supported:** software reset, partial reset, retention, stopped clock with transactions in flight that must survive a reset.

### 7.4 Power intent (if applicable)

**Not required (confirmed by user, 2026-12-24):** the IP belongs to one power domain of the SoC and has no isolation or retention (DEC-002).

## 8. Parameters and elaboration configurations

Parameters are declared as `parameter logic [31:0]` with the three comment lines of REF-003 above each. Derived constants are `localparam logic [31:0]`.

| Parameter | Purpose | Default | Legal values / range | Dependencies / invalid combinations | Effect |
|---|---|---|---|---|---|
| PARA_AXI_S_DATA_W | S-side data width | 128 | Power of 2, 8 to 1024 (bit) | Larger than PARA_AXI_M_DATA_W | Port widths, W stage, word register, R slice |
| PARA_AXI_M_DATA_W | M-side data width | 32 | Power of 2, 8 to 1024 (bit) | Smaller than PARA_AXI_S_DATA_W | Port widths, number of slots |
| PARA_AXI_ADDR_W | Address width | 32 | 12 to 64 (bit) | None | Port widths. Only the low 12 bits are changed by the IP |
| PARA_AXI_ID_W | ID width | 4 | 1 to 32 (bit) | None | Port widths, ID compare depth |
| PARA_AXI_WR_OUTSTANDING_DEPTH | S-side write transactions in flight, for each lane | 4 | Power of 2, 2 or more (count) | None | Attribute queue of the lane |
| PARA_AXI_RD_OUTSTANDING_DEPTH | S-side read transactions in flight | 4 | Power of 2, 2 or more (count) | None | Attribute queue of the read path |
| PARA_AXI_WR_BURST_DEPTH | M-side write bursts that wait for a response, for each lane | 8 | Power of 2, 2 or more (count) | A smaller value than the bursts in flight limits speed, not function | Length queue and response queue |
| PARA_AXI_WR_INTERLEAVE_DEPTH | AXI3 top only: write lanes | 2 | 1 to 8 (count) | At least the number of streams that the manager interleaves. 1 when the manager does not interleave: this saves the lane buffers and their latency | One m_vlsit_dns_wr_lane for each count; from 2 on, one buffer of 16 M-side beats for each lane |
| PARA_AXI_AW_SLICE_EN | Slice on AW, M side | 1 | 0 or 1 (none) | 1 for REQ-IF-003 and REQ-PPA-001 | 1 cycle and 2 entries |
| PARA_AXI_W_SLICE_EN | Slice on W, M side | 1 | 0 or 1 (none) | As above | As above |
| PARA_AXI_B_SLICE_EN | Slice on B, S side | 1 | 0 or 1 (none) | As above | As above |
| PARA_AXI_AR_SLICE_EN | Slice on AR, M side | 1 | 0 or 1 (none) | As above | As above |
| PARA_AXI_R_SLICE_EN | Slice on R, S side | 1 | 0 or 1 (none) | As above | As above |

| Derived constant | Value | Meaning |
|---|---|---|
| LPARA_RATIO | PARA_AXI_S_DATA_W / PARA_AXI_M_DATA_W | Number of slots, 2 to 128 |
| LPARA_M_SIZE | log2(PARA_AXI_M_DATA_W / 8) | `lm`, the full AxSIZE of the M side |
| LPARA_S_SIZE | log2(PARA_AXI_S_DATA_W / 8) | Full AxSIZE of the S side |
| LPARA_LEN_W | 8 (AXI4), 4 (AXI3) | Width of AxLEN |
| LPARA_REM_W | 12 - LPARA_M_SIZE | Width of a segment length minus 1; a segment stays inside 4KB |

| Configuration | Parameter overrides | Features/interfaces | Expected hierarchy | Elaboration/lint/synthesis target |
|---|---|---|---|---|
| CFG-AXI4-DEF | None | AXI4 | One lane | Elaborate, lint, synthesize |
| CFG-AXI4-BYP | Five slice parameters 0 | AXI4 | As above, slices are wires | Elaborate, lint |
| CFG-AXI3-DEF | None | AXI3 | Two lanes | Elaborate, lint, synthesize |
| CFG-AXI3-IL4 | Write depth 8, interleave depth 4, slices of W, B, AR and R 0 | AXI3 | Four lanes | Elaborate, lint |
| CFG-AXI3-BYP | Five slice parameters 0 | AXI3 | Two lanes, slices are wires | Elaborate, lint |
| CFG-MIN-RATIO | S 1024, M 512 | AXI4 | One lane | Elaborate, lint |
| CFG-MAX-RATIO | S 1024, M 8 | AXI4 | One lane | Elaborate, lint, synthesize |
| CFG-MAX-AXI3 | S 1024, M 8 | AXI3 | Two lanes | Elaborate, lint |
| CFG-DEPTH-2 | Outstanding depths 2, burst depth 2 | AXI4 | One lane | Elaborate, lint |

The behavior for illegal values is not specified and not checked (REQ-PARAM-006).

## 9. Data representation and arithmetic

Byte n of a data bus is bits [8n+7:8n], and WSTRB[n] belongs to it. AXI is byte-invariant: the byte at address A keeps its address on both sides. The IP moves bytes and never swaps them.

**Slot.** Slot k of the S-side bus is bits [(k+1) x M - 1 : k x M]. The byte with address A is in slot A[LPARA_S_SIZE-1:LPARA_M_SIZE]. All M-side transfers use the full M bus or, for a narrow pass-through, the byte lanes that its address selects.

| Quantity | Width | Encoding / range | Extension / truncation | Overflow / invalid behavior |
|---|---:|---|---|---|
| AxLEN, M side | 8 (AXI4), 4 (AXI3) | Beats minus 1 | Taken from the segment length after the split | Cannot overflow (REQ-FUNC-008) |
| Segment length minus 1 (`rem`) | LPARA_REM_W | 0 to 4096/(M/8) - 1, unsigned | None | A legal transaction stays inside 4KB, so it fits |
| Shift `rs` = AxSIZE - lm | 3 | 1 to 7 for a converted transaction | None | Not used for pass-through |
| Word index `a_m` | LPARA_REM_W | AxADDR[11:lm], unsigned | Bits above 11 never change | None |
| Slot number | log2(R) | 0 to R - 1 | None | None |
| Beat counter, S side | 8 (AXI4), 4 (AXI3) | 0 to AxLEN | None | Returns to 0 after the last beat |
| Response | 2 | OKAY 0, EXOKAY 1, SLVERR 2, DECERR 3 | None | All four codes are legal |

**Wrap-around.** The next address of a WRAP beat is formed with a mask, not with a remainder: bits inside the container come from the incremented address, bits above it stay as in AxADDR. The container size is a power of 2, so the mask is `(AxLEN << AxSIZE) | (2^AxSIZE - 1)`.

## 10. Detailed functional behavior

### 10.1 Modes and state transitions

The IP has one FSM type, the burst splitter. Each m_vlsit_dns_burst_split instance has one copy: one in the read path and one in each write lane. All other control uses flags and counters.

<!-- FSM-DIAGRAM:burst-splitter -->
![FSM state diagram of the burst splitter](figures/dns_burst_split_fsm.svg)

```json
{
 "page_name": "FSM_BURST_SPLIT",
 "out_name": "dns_burst_split_fsm.drawio",
 "function": "burst splitter",
 "initial": "ENUM_ST_IDLE",
 "reset": {
  "signal": "i_rst_n_axi",
  "active_level": "low"
 },
 "state_pattern": "^[A-Za-z_][A-Za-z0-9_]*$",
 "states": [
  {
   "name": "ENUM_ST_IDLE",
   "conditional_exit": true,
   "hold_conditions": [
    "no request"
   ]
  },
  {
   "name": "ENUM_ST_SEG0",
   "conditional_exit": true,
   "hold_conditions": [
    "segment continues or next request loaded"
   ]
  },
  {
   "name": "ENUM_ST_SEG1",
   "conditional_exit": true,
   "hold_conditions": [
    "segment continues"
   ]
  }
 ],
 "transitions": [
  {
   "src": "ENUM_ST_IDLE",
   "dst": "ENUM_ST_IDLE",
   "label": "no request"
  },
  {
   "src": "ENUM_ST_IDLE",
   "dst": "ENUM_ST_SEG0",
   "label": "request loaded"
  },
  {
   "src": "ENUM_ST_SEG0",
   "dst": "ENUM_ST_SEG0",
   "label": "segment continues or next request loaded"
  },
  {
   "src": "ENUM_ST_SEG0",
   "dst": "ENUM_ST_SEG1",
   "label": "second segment"
  },
  {
   "src": "ENUM_ST_SEG0",
   "dst": "ENUM_ST_IDLE",
   "label": "request finished"
  },
  {
   "src": "ENUM_ST_SEG1",
   "dst": "ENUM_ST_SEG1",
   "label": "segment continues"
  },
  {
   "src": "ENUM_ST_SEG1",
   "dst": "ENUM_ST_IDLE",
   "label": "last segment finished"
  },
  {
   "src": "ENUM_ST_SEG1",
   "dst": "ENUM_ST_SEG0",
   "label": "finished and next loaded"
  }
 ],
 "condition_aliases": [
  {
   "label": "no request",
   "expression": "!w_load"
  },
  {
   "label": "request loaded",
   "expression": "w_load"
  },
  {
   "label": "segment continues or next request loaded",
   "expression": "!w_seg_done || (!w_two_seg && w_load)"
  },
  {
   "label": "second segment",
   "expression": "w_seg_done && w_two_seg"
  },
  {
   "label": "request finished",
   "expression": "w_seg_done && !w_two_seg && !w_load"
  },
  {
   "label": "segment continues",
   "expression": "!w_seg_done"
  },
  {
   "label": "last segment finished",
   "expression": "w_seg_done && !w_load"
  },
  {
   "label": "finished and next loaded",
   "expression": "w_seg_done && w_load"
  }
 ],
 "layout": {
  "margin": 160,
  "fast_search": true,
  "orientation": "lr"
 }
}
```

*Figure 10-1. FSM of the burst splitter. Source: `figures/dns_burst_split_fsm.drawio` (draw.io, VLSIT library, generated by `vlsit_fsm_diagram.py`).*
<!-- /FSM-DIAGRAM:burst-splitter -->

#### FSM burst splitter

Purpose, owning block, clock and reset: steps through the segments of one request in the loop stage of m_vlsit_dns_burst_split. Clock i_clk_axi, reset i_rst_n_axi.

| Mode/state | Entry condition | State function | Hold behavior | Outputs / side effects |
|---|---|---|---|---|
| ENUM_ST_IDLE | Reset, or the last burst was taken and no request is decoded | No burst to issue | Holds while no request is decoded | Burst valid is 0 |
| ENUM_ST_SEG0 | A decoded request is loaded | Issues the bursts of the first segment, the one burst of a pass-through or short WRAP, or the repeated segment of a FIXED request | Holds until the last burst of the segment, and of all repeats, is taken | Burst valid is 1 |
| ENUM_ST_SEG1 | The first segment of a long WRAP is finished and the second one is not empty | Issues the bursts from the start of the container | Holds until the last burst is taken | Burst valid is 1 |

| Source state | Destination state | Abstract transition event | Exact condition / priority |
|---|---|---|---|
| ENUM_ST_IDLE | ENUM_ST_IDLE | no request | `!w_load` |
| ENUM_ST_IDLE | ENUM_ST_SEG0 | request loaded | `w_load` |
| ENUM_ST_SEG0 | ENUM_ST_SEG0 | segment continues or next request loaded | `!w_seg_done or (!w_two_seg and w_load)` |
| ENUM_ST_SEG0 | ENUM_ST_SEG1 | second segment | `w_seg_done and w_two_seg` |
| ENUM_ST_SEG0 | ENUM_ST_IDLE | request finished | `w_seg_done and !w_two_seg and !w_load` |
| ENUM_ST_SEG1 | ENUM_ST_SEG1 | segment continues | `!w_seg_done` |
| ENUM_ST_SEG1 | ENUM_ST_IDLE | last segment finished | `w_seg_done and !w_load` |
| ENUM_ST_SEG1 | ENUM_ST_SEG0 | finished and next loaded | `w_seg_done and w_load` |

`w_load` is 1 when the decode stage is valid and the loop is free, that is idle or giving its last burst away. `w_seg_done` is 1 when the last burst of the segment, and of the last FIXED repeat, is taken. `w_two_seg` is 1 for a WRAP request with a second segment. The state register has two bits. The unused code goes to ENUM_ST_IDLE.

### 10.2 Operations

| Operation ID | Inputs / preconditions | Processing semantics | Result / completion | Latency / ordering |
|---|---|---|---|---|
| OP-001 | AW or AR accepted | Conversion of the request, described below | One or more M-side bursts | One burst per cycle after the first |
| OP-002 | Write, INCR | Slots of each beat leave in rising order | M-side W beats, WLAST at the end of each burst | In order |
| OP-003 | Write, WRAP | As OP-002; the beat address wraps at the container end | First byte requested is the first byte written | In order |
| OP-004 | Write, FIXED | The slots repeat for each beat | One burst for each S-side beat | In order |
| OP-005 | Write, pass-through | One slot for each beat | Same number of beats on both sides | In order |
| OP-006 | Read, INCR, WRAP or FIXED | M-side beats fill the slots of one S-side beat | S-side beat after its last slot | In order |
| OP-007 | Read, pass-through | One M-side beat fills one slot | Same number of beats on both sides | In order |
| OP-008 | Responses of a transaction | Merge by priority (REQ-ERR-001) | RRESP for each S-side beat, one BRESP for each write | BRESP after the last burst |
| OP-009 | Exclusive access | Lock kept or cleared (REQ-FUNC-011) | EXOKAY possible, or OKAY | As the underlying burst |
| OP-010 | Request with another ID, or depth reached | Request waits in its stage | READY goes to 0 when the stage is full | Continues when the count allows it |
| OP-011 | Reset | All control state cleared | Transactions lost | First request at the second clock edge after the release |
| OP-012 | AXI3 write with interleaved data | Beats go to the buffer of the lane of their WID | One M-side burst after the other, each when it is complete | First data beats follow the address order |
| OP-013 | Slice disabled | Channel registers removed | Same function | One cycle less on the channel |

**OP-001, conversion of a request.** All values are unsigned. Inputs: A = AxADDR, L = AxLEN, Z = AxSIZE. The request is converted when Z is greater than `lm`; otherwise all attributes pass and the steps below do not apply.

$$rs = Z - lm, \qquad ones = 2^{rs} - 1, \qquad span = (L \ll rs)\ |\ ones, \qquad a_m = A[11:lm]$$

`span` is the number of M-side beats of an aligned transaction, minus 1. The offset `off` is the number of M-side beats that an unaligned start leaves out.

| Burst type | `off` | First segment: start, beats minus 1 | Second segment: start, beats minus 1 | Type on the M side |
|---|---|---|---|---|
| INCR | a_m AND ones | A, span XOR off | None | INCR |
| WRAP, span below 16 | Not used | A, span | None | WRAP |
| WRAP, span 16 or more | a_m AND span | A, span XOR off | Container start, off - 1; none when off is 0 | INCR |
| FIXED | a_m AND ones | A, ones XOR off; repeated L + 1 times | None | INCR |

The XOR replaces the subtraction span - off. It is exact, because `off` only has bits that are 1 in `span`: `span` is all ones for WRAP, and its low `rs` bits are all ones for INCR. The conversion was compared with the byte addresses of REF-001 A3.4.2 for 222,248 transactions in the model, with no difference.

**Split loop.** Let `rem` be the beats minus 1 that are left in the segment. When `rem` is below LMAX the burst has AxLEN = rem and is the last of the segment. Otherwise the burst has AxLEN = LMAX - 1, `rem` decreases by LMAX, and the next address is the M-aligned address plus LMAX beats. LMAX is a power of 2, so only the upper bits of `rem` and of the word index change.

**Example.** S 128, M 32. WRAP read of 8 beats of 16 bytes from 0x1060: rs = 2, span = 31, off = 24. First segment 0x1060, 31 XOR 24 = 7, 8 beats. Second segment 0x1000, 23, 24 beats. This is waveform WF-009.

**Lock.** `lock_out = 1` when AxLOCK = 1, span is below 16, and the request is not FIXED with L above 0. For INCR the rule uses `span`, not the shorter length of an unaligned start; an exclusive access is aligned by REF-001 A7.2.4.

**Slots.** For each S-side beat with address B: first slot = B[LPARA_S_SIZE-1:lm], last slot = (B OR (2^Z - 1))[LPARA_S_SIZE-1:lm]. The same rule serves converted and pass-through transfers. For a pass-through the two are equal.

**Response merge.** With the 2-bit codes a and b: bit 1 = a[1] OR b[1]. Bit 0 = 1 when bit 1 is 1 and one of the codes is DECERR, or when both codes are EXOKAY.

### 10.3 Cycle-level behavior

The user confirmed the plan on 2026-12-24: 16 waveforms, and two with the slices disabled. All waveforms are generated from the cycle model with S 128 and M 32. The cycle row gives the cycle number; a value is sampled at the end of its cycle.

| Waveform ID | Function / operation | Scenario (success / error / corner) | Signals shown | Figure | Confirmed by user |
|---|---|---|---|---|---|
| WF-001 | OP-001, OP-002, OP-008 | Success: INCR write | AW, W, B, both sides | ![WF-001](figures/dns_wf001_write_incr.svg) | 2026-12-24 |
| WF-002 | OP-002 | Corner: unaligned start, partial strobes | AW, W with strobes, B | ![WF-002](figures/dns_wf002_write_unaligned.svg) | 2026-12-24 |
| WF-003 | OP-001, OP-002 | Corner: more than 256 M-side beats | AW, W, B, both sides | ![WF-003](figures/dns_wf003_write_split256.svg) | 2026-12-24 |
| WF-004 | OP-003 | Success: WRAP kept | AW, W, B, both sides | ![WF-004](figures/dns_wf004_write_wrap.svg) | 2026-12-24 |
| WF-005 | OP-004 | Success: FIXED | AW, W, B, both sides | ![WF-005](figures/dns_wf005_write_fixed.svg) | 2026-12-24 |
| WF-006 | OP-005 | Success: pass-through | AW, W, B, both sides | ![WF-006](figures/dns_wf006_write_pass.svg) | 2026-12-24 |
| WF-007 | OP-002 | Corner: W before AW, stalls on AW and W | AW, W, both sides | ![WF-007](figures/dns_wf007_write_backpress.svg) | 2026-12-24 |
| WF-008 | OP-006 | Success: INCR read | AR, R, both sides | ![WF-008](figures/dns_wf008_read_incr.svg) | 2026-12-24 |
| WF-009 | OP-001, OP-006 | Corner: WRAP in two segments | AR, R, both sides | ![WF-009](figures/dns_wf009_read_wrap_split.svg) | 2026-12-24 |
| WF-010 | OP-007 | Success: pass-through | AR, R, both sides | ![WF-010](figures/dns_wf010_read_pass.svg) | 2026-12-24 |
| WF-011 | OP-008 | Error: SLVERR in one of three bursts | AW, M-side W, B | ![WF-011](figures/dns_wf011_bresp_merge.svg) | 2026-12-24 |
| WF-012 | OP-008 | Error: SLVERR and DECERR in one S-side beat | AR, R with responses | ![WF-012](figures/dns_wf012_rresp_merge.svg) | 2026-12-24 |
| WF-013 | OP-009 | Success: lock kept. Corner: lock cleared | AR with lock, R | ![WF-013](figures/dns_wf013_exclusive.svg) | 2026-12-24 |
| WF-014 | OP-010 | Corner: depth reached, then another ID | AR and R with IDs | ![WF-014](figures/dns_wf014_id_wait_full.svg) | 2026-12-24 |
| WF-015 | OP-011 | Corner: reset in a write | Reset, AW, W | ![WF-015](figures/dns_wf015_reset.svg) | 2026-12-24 |
| WF-016 | OP-012 | Success: two streams | AW, W, B with IDs | ![WF-016](figures/dns_wf016_axi3_interleave.svg) | 2026-12-24 |
| WF-017 | OP-013, OP-002 | Success: slices off, write | AW, W, B, both sides | ![WF-017](figures/dns_wf017_write_no_slice.svg) | 2026-12-24 |
| WF-018 | OP-013, OP-006 | Success: slices off, read | AR, R, both sides | ![WF-018](figures/dns_wf018_read_no_slice.svg) | 2026-12-24 |

**Latency** in cycles without backpressure and with empty queues, measured in the model (`gen_waveforms.py measure`):

| Path | AXI4, slices on | AXI4, slices off | AXI3, slices on | AXI3, slices off |
|---|---|---|---|---|
| AW handshake S side to first M-side AWVALID | 4 | 3 | Set by the data, see next row | Set by the data |
| First W handshake S side to M-side AWVALID, burst of N M-side beats, interleave depth 2 or more | Not applicable | Not applicable | N + 2 | N + 1 |
| First W handshake S side to first M-side WVALID, burst of N M-side beats, interleave depth 2 or more | Not applicable | Not applicable | N + 3 | N + 2 |
| First W handshake S side to M-side AWVALID, interleave depth 1 | Not applicable | Not applicable | 3 | 2 |
| W handshake S side to first M-side WVALID, first beat of a burst | 2 | 1 | 4 with interleave depth 1 | 3 with interleave depth 1 |
| AR handshake S side to first M-side ARVALID | 4 | 3 | 4 | 3 |
| Last M-side R beat of an S-side beat to S-side RVALID | 2 | 1 | 2 | 1 |
| Last M-side B to S-side BVALID | 1 | 0 | 1 | 0 |

**Cycles of WF-001** (write INCR, 2 beats):

| Cycle / event | Input condition | State/action | Output condition |
|---|---|---|---|
| 1 | AW handshake | Request enters the AW stage | AWREADY 1 |
| 2 | None | Request in the AW stage, given to the lane | WREADY 0 |
| 3 | First W handshake | Request in the decode stage | WREADY 1 |
| 4 | None | Burst in the loop stage, offered to the AW slice; its length is queued | AWVALID 0 |
| 5 | None | First slot offered to the W slice | AWVALID 1 |
| 6 to 13 | WREADY 1 on the M side | One slot for each cycle | WVALID 1, WLAST 1 in cycle 13 |
| 15 | M-side B | Merge and count | BREADY 1 |
| 16 | None | None | S-side BVALID 1 |

**WF-001 Write INCR: 2 beats of 16 bytes become 8 beats of 4 bytes**

![WF-001](figures/dns_wf001_write_incr.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p...................."},
  {"name": "cycle", "wave": "=====================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "010.................."},
    {"name": "o_axi_awready", "wave": "01..................."},
    {"name": "i_axi_awaddr", "wave": "x=x..................", "data": ["1000"]},
    {"name": "i_axi_awlen", "wave": "x=x..................", "data": ["1"]},
    {"name": "i_axi_awburst", "wave": "x=x..................", "data": ["INCR"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1......0..........."},
    {"name": "o_axi_wready", "wave": "0..10...10..........."},
    {"name": "i_axi_wdata", "wave": "x.=.=....x...........", "data": ["A0", "A1"]},
    {"name": "i_axi_wlast", "wave": "0...1....0..........."}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0....10.............."},
    {"name": "i_axi_awready", "wave": "1...................."},
    {"name": "o_axi_awaddr", "wave": "x....=x..............", "data": ["1000"]},
    {"name": "o_axi_awlen", "wave": "x....=x..............", "data": ["7"]},
    {"name": "o_axi_awburst", "wave": "x....=x..............", "data": ["INCR"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0.....1.......0......"},
    {"name": "i_axi_wready", "wave": "1...................."},
    {"name": "o_axi_wdata", "wave": "x.....========x......", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3"]},
    {"name": "o_axi_wlast", "wave": "0............10......"}
  ],
  ["M side B",
    {"name": "i_axi_bvalid", "wave": "0..............10...."},
    {"name": "o_axi_bready", "wave": "01..................."},
    {"name": "i_axi_bresp", "wave": "x..............=x....", "data": ["OKAY"]}
  ],
  ["S side B",
    {"name": "o_axi_bvalid", "wave": "0...............10..."},
    {"name": "i_axi_bready", "wave": "1...................."},
    {"name": "o_axi_bresp", "wave": "x...............=x...", "data": ["OKAY"]}
  ]
 ],
 "head": {"text": "WF-001 Write INCR: 2 beats of 16 bytes become 8 beats of 4 bytes"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-002 Write INCR, start 0x1006: the first M-side beat is at slot 1**

![WF-002](figures/dns_wf002_write_unaligned.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p......................"},
  {"name": "cycle", "wave": "=======================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "010...................."},
    {"name": "o_axi_awready", "wave": "01....................."},
    {"name": "i_axi_awaddr", "wave": "x=x....................", "data": ["1006"]},
    {"name": "i_axi_awlen", "wave": "x=x....................", "data": ["2"]},
    {"name": "i_axi_awburst", "wave": "x=x....................", "data": ["INCR"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1.........0.........."},
    {"name": "o_axi_wready", "wave": "0..10..10..10.........."},
    {"name": "i_axi_wdata", "wave": "x.=.=...=...x..........", "data": ["A0", "A1", "A2"]},
    {"name": "i_axi_wstrb", "wave": "x.=.=...=...x..........", "data": ["FFC0", "FFFF", "03FF"]},
    {"name": "i_axi_wlast", "wave": "0.......1...0.........."}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0....10................"},
    {"name": "i_axi_awready", "wave": "1......................"},
    {"name": "o_axi_awaddr", "wave": "x....=x................", "data": ["1006"]},
    {"name": "o_axi_awlen", "wave": "x....=x................", "data": ["10"]},
    {"name": "o_axi_awburst", "wave": "x....=x................", "data": ["INCR"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0.....1..........0....."},
    {"name": "i_axi_wready", "wave": "1......................"},
    {"name": "o_axi_wdata", "wave": "x.....===========x.....", "data": ["A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3", "A2.0", "A2.1", "A2.2", "A2.3"]},
    {"name": "o_axi_wstrb", "wave": "x.....===========x.....", "data": ["C", "F", "F", "F", "F", "F", "F", "F", "F", "3", "0"]},
    {"name": "o_axi_wlast", "wave": "0...............10....."}
  ],
  ["S side B",
    {"name": "o_axi_bvalid", "wave": "0..................10.."},
    {"name": "i_axi_bready", "wave": "1......................"},
    {"name": "o_axi_bresp", "wave": "x..................=x..", "data": ["OKAY"]}
  ]
 ],
 "head": {"text": "WF-002 Write INCR, start 0x1006: the first M-side beat is at slot 1"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-003 Write INCR of 65 beats: 260 M-side beats, split into 256 and 4**

![WF-003](figures/dns_wf003_write_split256.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p.........................."},
  {"name": "cycle", "wave": "=========|=================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "257", "258", "259", "260", "261", "262", "263", "264", "265", "266", "267", "268", "269", "270", "271", "272", "273"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "010......|0................"},
    {"name": "o_axi_awready", "wave": "01.......|1................"},
    {"name": "i_axi_awaddr", "wave": "x=x......|x................", "data": ["1000"]},
    {"name": "i_axi_awlen", "wave": "x=x......|x................", "data": ["64"]},
    {"name": "i_axi_awburst", "wave": "x=x......|x................", "data": ["INCR"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1......|1...0............"},
    {"name": "o_axi_wready", "wave": "0..10...1|0..10............"},
    {"name": "i_axi_wdata", "wave": "x.=.=....|=...x............", "data": ["A0", "A1", "A64"]},
    {"name": "i_axi_wlast", "wave": "0........|1...0............"}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0....1.0.|0................"},
    {"name": "i_axi_awready", "wave": "1........|1................"},
    {"name": "o_axi_awaddr", "wave": "x....==x.|x................", "data": ["1000", "1400"]},
    {"name": "o_axi_awlen", "wave": "x....==x.|x................", "data": ["255", "3"]},
    {"name": "o_axi_awburst", "wave": "x....==x.|x................", "data": ["INCR", "INCR"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0.....1..|1........0......."},
    {"name": "i_axi_wready", "wave": "1........|1................"},
    {"name": "o_axi_wdata", "wave": "x.....===|=========x.......", "data": ["A0.0", "A0.1", "A0.2", "A62.3", "A63.0", "A63.1", "A63.2", "A63.3", "A64.0", "A64.1", "A64.2", "A64.3"]},
    {"name": "o_axi_wlast", "wave": "0........|0...10..10......."}
  ],
  ["M side B",
    {"name": "i_axi_bvalid", "wave": "0........|0.....10..10....."},
    {"name": "o_axi_bready", "wave": "01.......|1................"},
    {"name": "i_axi_bresp", "wave": "x........|x.....=x..=x.....", "data": ["OKAY", "OKAY"]}
  ],
  ["S side B",
    {"name": "o_axi_bvalid", "wave": "0........|0..........10...."},
    {"name": "i_axi_bready", "wave": "1........|1................"},
    {"name": "o_axi_bresp", "wave": "x........|x..........=x....", "data": ["OKAY"]}
  ]
 ],
 "head": {"text": "WF-003 Write INCR of 65 beats: 260 M-side beats, split into 256 and 4"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-004 Write WRAP: 32-byte container stays one WRAP burst of 8 beats**

![WF-004](figures/dns_wf004_write_wrap.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p...................."},
  {"name": "cycle", "wave": "=====================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "010.................."},
    {"name": "o_axi_awready", "wave": "01..................."},
    {"name": "i_axi_awaddr", "wave": "x=x..................", "data": ["1010"]},
    {"name": "i_axi_awlen", "wave": "x=x..................", "data": ["1"]},
    {"name": "i_axi_awburst", "wave": "x=x..................", "data": ["WRAP"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1......0..........."},
    {"name": "o_axi_wready", "wave": "0..10...10..........."},
    {"name": "i_axi_wdata", "wave": "x.=.=....x...........", "data": ["A0", "A1"]},
    {"name": "i_axi_wlast", "wave": "0...1....0..........."}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0....10.............."},
    {"name": "i_axi_awready", "wave": "1...................."},
    {"name": "o_axi_awaddr", "wave": "x....=x..............", "data": ["1010"]},
    {"name": "o_axi_awlen", "wave": "x....=x..............", "data": ["7"]},
    {"name": "o_axi_awburst", "wave": "x....=x..............", "data": ["WRAP"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0.....1.......0......"},
    {"name": "i_axi_wready", "wave": "1...................."},
    {"name": "o_axi_wdata", "wave": "x.....========x......", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3"]},
    {"name": "o_axi_wlast", "wave": "0............10......"}
  ],
  ["M side B",
    {"name": "i_axi_bvalid", "wave": "0..............10...."},
    {"name": "o_axi_bready", "wave": "01..................."},
    {"name": "i_axi_bresp", "wave": "x..............=x....", "data": ["OKAY"]}
  ],
  ["S side B",
    {"name": "o_axi_bvalid", "wave": "0...............10..."},
    {"name": "i_axi_bready", "wave": "1...................."},
    {"name": "o_axi_bresp", "wave": "x...............=x...", "data": ["OKAY"]}
  ]
 ],
 "head": {"text": "WF-004 Write WRAP: 32-byte container stays one WRAP burst of 8 beats"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-005 Write FIXED: every S-side beat becomes one INCR burst at the same address**

![WF-005](figures/dns_wf005_write_fixed.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p...................."},
  {"name": "cycle", "wave": "=====================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "010.................."},
    {"name": "o_axi_awready", "wave": "01..................."},
    {"name": "i_axi_awaddr", "wave": "x=x..................", "data": ["1000"]},
    {"name": "i_axi_awlen", "wave": "x=x..................", "data": ["1"]},
    {"name": "i_axi_awburst", "wave": "x=x..................", "data": ["FIXED"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1......0..........."},
    {"name": "o_axi_wready", "wave": "0..10...10..........."},
    {"name": "i_axi_wdata", "wave": "x.=.=....x...........", "data": ["A0", "A1"]},
    {"name": "i_axi_wlast", "wave": "0...1....0..........."}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0....1.0............."},
    {"name": "i_axi_awready", "wave": "1...................."},
    {"name": "o_axi_awaddr", "wave": "x....==x.............", "data": ["1000", "1000"]},
    {"name": "o_axi_awlen", "wave": "x....==x.............", "data": ["3", "3"]},
    {"name": "o_axi_awburst", "wave": "x....==x.............", "data": ["INCR", "INCR"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0.....1.......0......"},
    {"name": "i_axi_wready", "wave": "1...................."},
    {"name": "o_axi_wdata", "wave": "x.....========x......", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3"]},
    {"name": "o_axi_wlast", "wave": "0........10..10......"}
  ],
  ["M side B",
    {"name": "i_axi_bvalid", "wave": "0..........10..10...."},
    {"name": "o_axi_bready", "wave": "01..................."},
    {"name": "i_axi_bresp", "wave": "x..........=x..=x....", "data": ["OKAY", "OKAY"]}
  ],
  ["S side B",
    {"name": "o_axi_bvalid", "wave": "0...............10..."},
    {"name": "i_axi_bready", "wave": "1...................."},
    {"name": "o_axi_bresp", "wave": "x...............=x...", "data": ["OKAY"]}
  ]
 ],
 "head": {"text": "WF-005 Write FIXED: every S-side beat becomes one INCR burst at the same address"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-006 Write pass-through: AxSIZE fits the M side, only the slot is selected**

![WF-006](figures/dns_wf006_write_pass.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p................"},
  {"name": "cycle", "wave": "=================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "010.............."},
    {"name": "o_axi_awready", "wave": "01..............."},
    {"name": "i_axi_awaddr", "wave": "x=x..............", "data": ["1004"]},
    {"name": "i_axi_awlen", "wave": "x=x..............", "data": ["3"]},
    {"name": "i_axi_awburst", "wave": "x=x..............", "data": ["INCR"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1.....0........"},
    {"name": "o_axi_wready", "wave": "0..101..0........"},
    {"name": "i_axi_wdata", "wave": "x.=.=.==x........", "data": ["A0", "A1", "A2", "A3"]},
    {"name": "i_axi_wlast", "wave": "0......10........"}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0....10.........."},
    {"name": "i_axi_awready", "wave": "1................"},
    {"name": "o_axi_awaddr", "wave": "x....=x..........", "data": ["1004"]},
    {"name": "o_axi_awlen", "wave": "x....=x..........", "data": ["3"]},
    {"name": "o_axi_awburst", "wave": "x....=x..........", "data": ["INCR"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0.....1...0......"},
    {"name": "i_axi_wready", "wave": "1................"},
    {"name": "o_axi_wdata", "wave": "x.....====x......", "data": ["A0.1", "A1.2", "A2.3", "A3.0"]},
    {"name": "o_axi_wlast", "wave": "0........10......"}
  ],
  ["M side B",
    {"name": "i_axi_bvalid", "wave": "0..........10...."},
    {"name": "o_axi_bready", "wave": "01..............."},
    {"name": "i_axi_bresp", "wave": "x..........=x....", "data": ["OKAY"]}
  ],
  ["S side B",
    {"name": "o_axi_bvalid", "wave": "0...........10..."},
    {"name": "i_axi_bready", "wave": "1................"},
    {"name": "o_axi_bresp", "wave": "x...........=x...", "data": ["OKAY"]}
  ]
 ],
 "head": {"text": "WF-006 Write pass-through: AxSIZE fits the M side, only the slot is selected"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-007 W before AW, and backpressure on the M-side AW and W**

![WF-007](figures/dns_wf007_write_backpress.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p......................."},
  {"name": "cycle", "wave": "========================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "0....10................."},
    {"name": "o_axi_awready", "wave": "01......................"},
    {"name": "i_axi_awaddr", "wave": "x....=x.................", "data": ["1000"]},
    {"name": "i_axi_awlen", "wave": "x....=x.................", "data": ["1"]},
    {"name": "i_axi_awburst", "wave": "x....=x.................", "data": ["INCR"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "01...........0.........."},
    {"name": "o_axi_wready", "wave": "0......10...10.........."},
    {"name": "i_axi_wdata", "wave": "x=......=....x..........", "data": ["A0", "A1"]},
    {"name": "i_axi_wlast", "wave": "0.......1....0.........."}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0........1...0.........."},
    {"name": "i_axi_awready", "wave": "0...........1..........."},
    {"name": "o_axi_awaddr", "wave": "x........=...x..........", "data": ["1000"]},
    {"name": "o_axi_awlen", "wave": "x........=...x..........", "data": ["7"]},
    {"name": "o_axi_awburst", "wave": "x........=...x..........", "data": ["INCR"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0.........1..........0.."},
    {"name": "i_axi_wready", "wave": "1.............0.1.01...."},
    {"name": "o_axi_wdata", "wave": "x.........=====..==.=x..", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3"]},
    {"name": "o_axi_wlast", "wave": "0...................10.."}
  ]
 ],
 "head": {"text": "WF-007 W before AW, and backpressure on the M-side AW and W"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-008 Read INCR: 8 beats of 4 bytes are packed into 2 beats of 16 bytes**

![WF-008](figures/dns_wf008_read_incr.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p..................."},
  {"name": "cycle", "wave": "====================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19"]},
  ["S side AR",
    {"name": "i_axi_arvalid", "wave": "010................."},
    {"name": "o_axi_arready", "wave": "01.................."},
    {"name": "i_axi_araddr", "wave": "x=x.................", "data": ["1000"]},
    {"name": "i_axi_arlen", "wave": "x=x.................", "data": ["1"]},
    {"name": "i_axi_arburst", "wave": "x=x.................", "data": ["INCR"]}
  ],
  ["M side AR",
    {"name": "o_axi_arvalid", "wave": "0....10............."},
    {"name": "i_axi_arready", "wave": "1..................."},
    {"name": "o_axi_araddr", "wave": "x....=x.............", "data": ["1000"]},
    {"name": "o_axi_arlen", "wave": "x....=x.............", "data": ["7"]},
    {"name": "o_axi_arburst", "wave": "x....=x.............", "data": ["INCR"]}
  ],
  ["M side R",
    {"name": "i_axi_rvalid", "wave": "0.......1.......0..."},
    {"name": "o_axi_rready", "wave": "01.................."},
    {"name": "i_axi_rdata", "wave": "x.......========x...", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3"]}
  ],
  ["S side R",
    {"name": "o_axi_rvalid", "wave": "0............10..10."},
    {"name": "i_axi_rready", "wave": "1..................."},
    {"name": "o_axi_rdata", "wave": "x............=x..=x.", "data": ["A0", "A1"]},
    {"name": "o_axi_rlast", "wave": "0................10."}
  ]
 ],
 "head": {"text": "WF-008 Read INCR: 8 beats of 4 bytes are packed into 2 beats of 16 bytes"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-009 Read WRAP of 128 bytes from 0x1060: INCR of 8 beats, then INCR of 24 beats**

![WF-009](figures/dns_wf009_read_wrap_split.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p.............................."},
  {"name": "cycle", "wave": "=====================|=========", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "36", "37", "38", "39", "40", "41", "42", "43", "44"]},
  ["S side AR",
    {"name": "i_axi_arvalid", "wave": "010..................|0........"},
    {"name": "o_axi_arready", "wave": "01...................|1........"},
    {"name": "i_axi_araddr", "wave": "x=x..................|x........", "data": ["1060"]},
    {"name": "i_axi_arlen", "wave": "x=x..................|x........", "data": ["7"]},
    {"name": "i_axi_arburst", "wave": "x=x..................|x........", "data": ["WRAP"]}
  ],
  ["M side AR",
    {"name": "o_axi_arvalid", "wave": "0....1.0.............|0........"},
    {"name": "i_axi_arready", "wave": "1....................|1........"},
    {"name": "o_axi_araddr", "wave": "x....==x.............|x........", "data": ["1060", "1000"]},
    {"name": "o_axi_arlen", "wave": "x....==x.............|x........", "data": ["7", "23"]},
    {"name": "o_axi_arburst", "wave": "x....==x.............|x........", "data": ["INCR", "INCR"]}
  ],
  ["M side R",
    {"name": "i_axi_rvalid", "wave": "0.......1............|1...0...."},
    {"name": "o_axi_rready", "wave": "01...................|1........"},
    {"name": "i_axi_rdata", "wave": "x.......=============|====x....", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3", "A2.0", "A2.1", "A2.2", "A2.3", "A3.0", "A7.0", "A7.1", "A7.2", "A7.3"]}
  ],
  ["S side R",
    {"name": "o_axi_rvalid", "wave": "0............10..10..|010..10.."},
    {"name": "i_axi_rready", "wave": "1....................|1........"},
    {"name": "o_axi_rdata", "wave": "x............=x..=x..|x=x..=x..", "data": ["A0", "A1", "A6", "A7"]},
    {"name": "o_axi_rlast", "wave": "0....................|0....10.."}
  ]
 ],
 "head": {"text": "WF-009 Read WRAP of 128 bytes from 0x1060: INCR of 8 beats, then INCR of 24 beats"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-010 Read pass-through: one S-side beat for each M-side beat**

![WF-010](figures/dns_wf010_read_pass.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p..............."},
  {"name": "cycle", "wave": "================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15"]},
  ["S side AR",
    {"name": "i_axi_arvalid", "wave": "010............."},
    {"name": "o_axi_arready", "wave": "01.............."},
    {"name": "i_axi_araddr", "wave": "x=x.............", "data": ["1008"]},
    {"name": "i_axi_arlen", "wave": "x=x.............", "data": ["2"]},
    {"name": "i_axi_arburst", "wave": "x=x.............", "data": ["INCR"]}
  ],
  ["M side AR",
    {"name": "o_axi_arvalid", "wave": "0....10........."},
    {"name": "i_axi_arready", "wave": "1..............."},
    {"name": "o_axi_araddr", "wave": "x....=x.........", "data": ["1008"]},
    {"name": "o_axi_arlen", "wave": "x....=x.........", "data": ["2"]},
    {"name": "o_axi_arburst", "wave": "x....=x.........", "data": ["INCR"]}
  ],
  ["M side R",
    {"name": "i_axi_rvalid", "wave": "0.......1..0...."},
    {"name": "o_axi_rready", "wave": "01.............."},
    {"name": "i_axi_rdata", "wave": "x.......===x....", "data": ["A0.2", "A1.3", "A2.0"]}
  ],
  ["S side R",
    {"name": "o_axi_rvalid", "wave": "0.........1..0.."},
    {"name": "i_axi_rready", "wave": "1..............."},
    {"name": "o_axi_rdata", "wave": "x.........===x..", "data": ["A0", "A1", "A2"]},
    {"name": "o_axi_rlast", "wave": "0...........10.."}
  ]
 ],
 "head": {"text": "WF-010 Read pass-through: one S-side beat for each M-side beat"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-011 Error: SLVERR on the second of three M-side bursts**

![WF-011](figures/dns_wf011_bresp_merge.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p......................."},
  {"name": "cycle", "wave": "========================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "010....................."},
    {"name": "o_axi_awready", "wave": "01......................"},
    {"name": "i_axi_awaddr", "wave": "x=x.....................", "data": ["1000"]},
    {"name": "i_axi_awlen", "wave": "x=x.....................", "data": ["2"]},
    {"name": "i_axi_awburst", "wave": "x=x.....................", "data": ["FIXED"]}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0....1..0..............."},
    {"name": "i_axi_awready", "wave": "1......................."},
    {"name": "o_axi_awaddr", "wave": "x....===x...............", "data": ["1000", "1000", "1000"]},
    {"name": "o_axi_awlen", "wave": "x....===x...............", "data": ["3", "3", "3"]},
    {"name": "o_axi_awburst", "wave": "x....===x...............", "data": ["INCR", "INCR", "INCR"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0.....1...........0....."},
    {"name": "i_axi_wready", "wave": "1......................."},
    {"name": "o_axi_wdata", "wave": "x.....============x.....", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3", "A2.0", "A2.1", "A2.2", "A2.3"]},
    {"name": "o_axi_wlast", "wave": "0........10..10..10....."}
  ],
  ["M side B",
    {"name": "i_axi_bvalid", "wave": "0..........10..10..10..."},
    {"name": "o_axi_bready", "wave": "01......................"},
    {"name": "i_axi_bresp", "wave": "x..........=x..=x..=x...", "data": ["OKAY", "SLVERR", "OKAY"]}
  ],
  ["S side B",
    {"name": "o_axi_bvalid", "wave": "0...................10.."},
    {"name": "i_axi_bready", "wave": "1......................."},
    {"name": "o_axi_bresp", "wave": "x...................=x..", "data": ["SLVERR"]}
  ]
 ],
 "head": {"text": "WF-011 Error: SLVERR on the second of three M-side bursts"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-012 Error: SLVERR and DECERR in beat A0 merge to DECERR; beat A1 is OKAY**

![WF-012](figures/dns_wf012_rresp_merge.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p..................."},
  {"name": "cycle", "wave": "====================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19"]},
  ["S side AR",
    {"name": "i_axi_arvalid", "wave": "010................."},
    {"name": "o_axi_arready", "wave": "01.................."},
    {"name": "i_axi_araddr", "wave": "x=x.................", "data": ["1000"]},
    {"name": "i_axi_arlen", "wave": "x=x.................", "data": ["1"]},
    {"name": "i_axi_arburst", "wave": "x=x.................", "data": ["INCR"]}
  ],
  ["M side AR",
    {"name": "o_axi_arvalid", "wave": "0....10............."},
    {"name": "i_axi_arready", "wave": "1..................."},
    {"name": "o_axi_araddr", "wave": "x....=x.............", "data": ["1000"]},
    {"name": "o_axi_arlen", "wave": "x....=x.............", "data": ["7"]},
    {"name": "o_axi_arburst", "wave": "x....=x.............", "data": ["INCR"]}
  ],
  ["M side R",
    {"name": "i_axi_rvalid", "wave": "0.......1.......0..."},
    {"name": "o_axi_rready", "wave": "01.................."},
    {"name": "i_axi_rdata", "wave": "x.......========x...", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3"]},
    {"name": "i_axi_rresp", "wave": "x.......========x...", "data": ["OKAY", "SLVERR", "DECERR", "OKAY", "OKAY", "OKAY", "OKAY", "OKAY"]}
  ],
  ["S side R",
    {"name": "o_axi_rvalid", "wave": "0............10..10."},
    {"name": "i_axi_rready", "wave": "1..................."},
    {"name": "o_axi_rdata", "wave": "x............=x..=x.", "data": ["A0", "A1"]},
    {"name": "o_axi_rresp", "wave": "x............=x..=x.", "data": ["DECERR", "OKAY"]},
    {"name": "o_axi_rlast", "wave": "0................10."}
  ]
 ],
 "head": {"text": "WF-012 Error: SLVERR and DECERR in beat A0 merge to DECERR; beat A1 is OKAY"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-013 Exclusive: 4 beats keep the lock; 32 beats clear it and answer OKAY**

![WF-013](figures/dns_wf013_exclusive.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p..........................."},
  {"name": "cycle", "wave": "====================|=======", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "42", "43", "44", "45", "46", "47", "48"]},
  ["S side AR",
    {"name": "i_axi_arvalid", "wave": "01.0................|0......"},
    {"name": "o_axi_arready", "wave": "01..................|1......"},
    {"name": "i_axi_araddr", "wave": "x==x................|x......", "data": ["1000", "1080"]},
    {"name": "i_axi_arlen", "wave": "x==x................|x......", "data": ["0", "7"]},
    {"name": "i_axi_arburst", "wave": "x==x................|x......", "data": ["INCR", "INCR"]},
    {"name": "i_axi_arlock", "wave": "x==x................|x......", "data": ["1", "1"]}
  ],
  ["M side AR",
    {"name": "o_axi_arvalid", "wave": "0....1.0............|0......"},
    {"name": "i_axi_arready", "wave": "1...................|1......"},
    {"name": "o_axi_araddr", "wave": "x....==x............|x......", "data": ["1000", "1080"]},
    {"name": "o_axi_arlen", "wave": "x....==x............|x......", "data": ["3", "31"]},
    {"name": "o_axi_arburst", "wave": "x....==x............|x......", "data": ["INCR", "INCR"]},
    {"name": "o_axi_arlock", "wave": "x....==x............|x......", "data": ["1", "0"]}
  ],
  ["M side R",
    {"name": "i_axi_rvalid", "wave": "0.......1...........|1.0...."},
    {"name": "o_axi_rready", "wave": "01..................|1......"},
    {"name": "i_axi_rdata", "wave": "x.......============|==x....", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "B0.0", "B0.1", "B0.2", "B0.3", "B1.0", "B1.1", "B1.2", "B1.3", "B7.2", "B7.3"]},
    {"name": "i_axi_rresp", "wave": "x.......============|==x....", "data": ["EXOKAY", "EXOKAY", "EXOKAY", "EXOKAY", "OKAY", "OKAY", "OKAY", "OKAY", "OKAY", "OKAY", "OKAY", "OKAY", "OKAY", "OKAY"]}
  ],
  ["S side R",
    {"name": "o_axi_rvalid", "wave": "0............10..10.|0..10.."},
    {"name": "i_axi_rready", "wave": "1...................|1......"},
    {"name": "o_axi_rdata", "wave": "x............=x..=x.|x..=x..", "data": ["A0", "B0", "B7"]},
    {"name": "o_axi_rresp", "wave": "x............=x..=x.|x..=x..", "data": ["EXOKAY", "OKAY", "OKAY"]},
    {"name": "o_axi_rlast", "wave": "0............10.....|0..10.."}
  ]
 ],
 "head": {"text": "WF-013 Exclusive: 4 beats keep the lock; 32 beats clear it and answer OKAY"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-014 Read depth 2: the third request waits for a free entry, then ID 2 waits for ID 1**

![WF-014](figures/dns_wf014_id_wait_full.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p..............................."},
  {"name": "cycle", "wave": "================================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24", "25", "26", "27", "28", "29", "30", "31"]},
  ["S side AR",
    {"name": "i_axi_arvalid", "wave": "01...........0.................."},
    {"name": "o_axi_arready", "wave": "01..0.......10........1........."},
    {"name": "i_axi_arid", "wave": "x====........x..................", "data": ["1", "1", "1", "2"]},
    {"name": "i_axi_araddr", "wave": "x====........x..................", "data": ["1000", "1100", "1200", "1300"]}
  ],
  ["M side AR",
    {"name": "o_axi_arvalid", "wave": "0....1.0.......10........10....."},
    {"name": "i_axi_arready", "wave": "1..............................."},
    {"name": "o_axi_arid", "wave": "x....==x.......=x........=x.....", "data": ["1", "1", "1", "2"]},
    {"name": "o_axi_araddr", "wave": "x....==x.......=x........=x.....", "data": ["1000", "1100", "1200", "1300"]}
  ],
  ["M side R",
    {"name": "i_axi_rvalid", "wave": "0.......1.......0.1...0.....1..."},
    {"name": "o_axi_rready", "wave": "01.............................."},
    {"name": "i_axi_rdata", "wave": "x.......========x.====x.....====", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "B0.0", "B0.1", "B0.2", "B0.3", "C0.0", "C0.1", "C0.2", "C0.3", "D0.0", "D0.1", "D0.2", "D0.3"]}
  ],
  ["S side R",
    {"name": "o_axi_rvalid", "wave": "0............10..10....10......."},
    {"name": "i_axi_rready", "wave": "1..............................."},
    {"name": "o_axi_rdata", "wave": "x............=x..=x....=x.......", "data": ["A0", "B0", "C0"]},
    {"name": "o_axi_rid", "wave": "x............=x..=x....=x.......", "data": ["1", "1", "1"]},
    {"name": "o_axi_rlast", "wave": "0............10..10....10......."}
  ]
 ],
 "head": {"text": "WF-014 Read depth 2: the third request waits for a free entry, then ID 2 waits for ID 1"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-015 Reset during a write; a new write B after the release**

![WF-015](figures/dns_wf015_reset.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p........................."},
  {"name": "i_rst_n_axi", "wave": "1........0.1.............."},
  {"name": "cycle", "wave": "==========================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24", "25"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "010.........10............"},
    {"name": "o_axi_awready", "wave": "01.......0..1............."},
    {"name": "i_axi_awaddr", "wave": "x=x.........=x............", "data": ["1000", "1000"]},
    {"name": "i_axi_awlen", "wave": "x=x.........=x............", "data": ["1", "1"]},
    {"name": "i_axi_awburst", "wave": "x=x.........=x............", "data": ["INCR", "INCR"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1......0..1.......0....."},
    {"name": "o_axi_wready", "wave": "0..10...10....10...10....."},
    {"name": "i_axi_wdata", "wave": "x.=.=....x..=..=....x.....", "data": ["A0", "A1", "B0", "B1"]},
    {"name": "i_axi_wlast", "wave": "0...1....0.....1....0....."}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0....10.........10........"},
    {"name": "i_axi_awready", "wave": "1........0.1.............."},
    {"name": "o_axi_awaddr", "wave": "x....=x.........=x........", "data": ["1000", "1000"]},
    {"name": "o_axi_awlen", "wave": "x....=x.........=x........", "data": ["7", "7"]},
    {"name": "o_axi_awburst", "wave": "x....=x.........=x........", "data": ["INCR", "INCR"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0.....1..0.......1.......0"},
    {"name": "i_axi_wready", "wave": "1........0.1.............."},
    {"name": "o_axi_wdata", "wave": "x.....===x.......========x", "data": ["A0.0", "A0.1", "A0.2", "B0.0", "B0.1", "B0.2", "B0.3", "B1.0", "B1.1", "B1.2", "B1.3"]},
    {"name": "o_axi_wlast", "wave": "0.......................10"}
  ]
 ],
 "head": {"text": "WF-015 Reset during a write; a new write B after the release"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-016 AXI3 write data interleave, depth 2: each burst is sent when it is complete**

![WF-016](figures/dns_wf016_axi3_interleave.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p......................................"},
  {"name": "cycle", "wave": "=======================================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24", "25", "26", "27", "28", "29", "30", "31", "32", "33", "34", "35", "36", "37", "38"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "01..0.................................."},
    {"name": "o_axi_awready", "wave": "010101................................."},
    {"name": "i_axi_awid", "wave": "x==.x..................................", "data": ["1", "2"]},
    {"name": "i_axi_awaddr", "wave": "x==.x..................................", "data": ["1000", "2000"]},
    {"name": "i_axi_awlen", "wave": "x==.x..................................", "data": ["1", "1"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1...........0........................"},
    {"name": "o_axi_wready", "wave": "0...1.0..10..10........................"},
    {"name": "i_axi_wid", "wave": "x.=..==...=...x........................", "data": ["1", "2", "1", "2"]},
    {"name": "i_axi_wdata", "wave": "x.=..==...=...x........................", "data": ["A0", "B0", "A1", "B1"]},
    {"name": "i_axi_wlast", "wave": "0.....1.......0........................"}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0.................10.......10.........."},
    {"name": "i_axi_awready", "wave": "1......................................"},
    {"name": "o_axi_awid", "wave": "x.................=x.......=x..........", "data": ["1", "2"]},
    {"name": "o_axi_awaddr", "wave": "x.................=x.......=x..........", "data": ["1000", "2000"]},
    {"name": "o_axi_awlen", "wave": "x.................=x.......=x..........", "data": ["7", "7"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0..................1.......01.......0.."},
    {"name": "i_axi_wready", "wave": "1......................................"},
    {"name": "o_axi_wid", "wave": "x..................========x========x..", "data": ["1", "1", "1", "1", "1", "1", "1", "1", "2", "2", "2", "2", "2", "2", "2", "2"]},
    {"name": "o_axi_wdata", "wave": "x..................========x========x..", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3", "B0.0", "B0.1", "B0.2", "B0.3", "B1.0", "B1.1", "B1.2", "B1.3"]},
    {"name": "o_axi_wlast", "wave": "0.........................10.......10.."}
  ],
  ["S side B",
    {"name": "o_axi_bvalid", "wave": "0............................10.......1"},
    {"name": "i_axi_bready", "wave": "1......................................"},
    {"name": "o_axi_bid", "wave": "x............................=x.......=", "data": ["1", "2"]},
    {"name": "o_axi_bresp", "wave": "x............................=x.......=", "data": ["OKAY", "OKAY"]}
  ]
 ],
 "head": {"text": "WF-016 AXI3 write data interleave, depth 2: each burst is sent when it is complete"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-017 The write of WF-001 with all register slices off**

![WF-017](figures/dns_wf017_write_no_slice.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p.................."},
  {"name": "cycle", "wave": "===================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18"]},
  ["S side AW",
    {"name": "i_axi_awvalid", "wave": "010................"},
    {"name": "o_axi_awready", "wave": "01................."},
    {"name": "i_axi_awaddr", "wave": "x=x................", "data": ["1000"]},
    {"name": "i_axi_awlen", "wave": "x=x................", "data": ["1"]},
    {"name": "i_axi_awburst", "wave": "x=x................", "data": ["INCR"]}
  ],
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1......0........."},
    {"name": "o_axi_wready", "wave": "0..10...10........."},
    {"name": "i_axi_wdata", "wave": "x.=.=....x.........", "data": ["A0", "A1"]},
    {"name": "i_axi_wlast", "wave": "0...1....0........."}
  ],
  ["M side AW",
    {"name": "o_axi_awvalid", "wave": "0...10............."},
    {"name": "i_axi_awready", "wave": "1.................."},
    {"name": "o_axi_awaddr", "wave": "x...=x.............", "data": ["1000"]},
    {"name": "o_axi_awlen", "wave": "x...=x.............", "data": ["7"]},
    {"name": "o_axi_awburst", "wave": "x...=x.............", "data": ["INCR"]}
  ],
  ["M side W",
    {"name": "o_axi_wvalid", "wave": "0....1.......0....."},
    {"name": "i_axi_wready", "wave": "1.................."},
    {"name": "o_axi_wdata", "wave": "x....========x.....", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3"]},
    {"name": "o_axi_wlast", "wave": "0...........10....."}
  ],
  ["M side B",
    {"name": "i_axi_bvalid", "wave": "0.............10..."},
    {"name": "o_axi_bready", "wave": "01................."},
    {"name": "i_axi_bresp", "wave": "x.............=x...", "data": ["OKAY"]}
  ],
  ["S side B",
    {"name": "o_axi_bvalid", "wave": "0.............10..."},
    {"name": "i_axi_bready", "wave": "1.................."},
    {"name": "o_axi_bresp", "wave": "x.............=x...", "data": ["OKAY"]}
  ]
 ],
 "head": {"text": "WF-017 The write of WF-001 with all register slices off"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

**WF-018 The read of WF-008 with all register slices off**

![WF-018](figures/dns_wf018_read_no_slice.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p................."},
  {"name": "cycle", "wave": "==================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17"]},
  ["S side AR",
    {"name": "i_axi_arvalid", "wave": "010..............."},
    {"name": "o_axi_arready", "wave": "01................"},
    {"name": "i_axi_araddr", "wave": "x=x...............", "data": ["1000"]},
    {"name": "i_axi_arlen", "wave": "x=x...............", "data": ["1"]},
    {"name": "i_axi_arburst", "wave": "x=x...............", "data": ["INCR"]}
  ],
  ["M side AR",
    {"name": "o_axi_arvalid", "wave": "0...10............"},
    {"name": "i_axi_arready", "wave": "1................."},
    {"name": "o_axi_araddr", "wave": "x...=x............", "data": ["1000"]},
    {"name": "o_axi_arlen", "wave": "x...=x............", "data": ["7"]},
    {"name": "o_axi_arburst", "wave": "x...=x............", "data": ["INCR"]}
  ],
  ["M side R",
    {"name": "i_axi_rvalid", "wave": "0......1.......0.."},
    {"name": "o_axi_rready", "wave": "01................"},
    {"name": "i_axi_rdata", "wave": "x......========x..", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3"]}
  ],
  ["S side R",
    {"name": "o_axi_rvalid", "wave": "0..........10..10."},
    {"name": "i_axi_rready", "wave": "1................."},
    {"name": "o_axi_rdata", "wave": "x..........=x..=x.", "data": ["A0", "A1"]},
    {"name": "o_axi_rlast", "wave": "0..............10."}
  ]
 ],
 "head": {"text": "WF-018 The read of WF-008 with all register slices off"},
 "foot": {"text": "S 128 bit, M 32 bit. Label A1.2 is slot 2 of S-side beat 1 of transaction A."}
}
```

### 10.4 Arbitration, buffering, and throughput

- **Arbitration.** None between read and write. In the AXI3 top with two or more lanes, a round robin selects between the lanes that have a complete burst, so no lane can starve another. With one lane, no arbiter is needed.
- **Backpressure.** A stall on an M-side channel fills the slice of the channel (two beats) and then stops the stage before it. AW and W stall separately. In the AXI3 top a stall of W also fills the lane buffers; a full buffer stops the W stage. A full buffer always holds a complete burst, because a burst has at most 16 beats, so the buffer is emptied as soon as the M side goes on. A stall on the S-side R channel stops the word register and then RREADY on the M side.
- **Queue full.** With the length queue or response queue full, no new burst is presented. This cannot block for ever, since the W beats and responses of earlier bursts empty the queues.
- **Simultaneous push and pop.** Every queue accepts both at one edge.
- **Throughput.** AXI4 top: 384 M-side beats in 384 cycles for six back-to-back INCR bursts of 16 beats, on W and on R. AXI3 top: 384 write beats in 407 cycles with 24 bursts, one lost cycle between bursts. A read or an AXI4 write that changes the ID waits for the round trip of the transactions in flight.
- **S-side rate.** One S-side beat needs as many cycles as it has slots, 4 in the default configuration. The M side limits the bandwidth.

### 10.5 Memories and storage

No memory macro is used. All storage is flops. The width of each AxID, AxADDR and data item follows the parameters; the last column gives flops for the default configuration.

| Storage ID | Kind | Depth × width | Ports | Read latency | Write mask | Reset/init | ECC/parity | Implementation |
|---|---|---|---|---|---|---|---|---|
| MEM-001 | AW stage and AR stage | 1 × 65 each | 1 write, 1 read | 0 | None | Valid flag only | None | Flops, 132 in total |
| MEM-002 | Splitter, decode and loop stage, one for the read path and one for each write lane | 1 × about 185 | 1 write, 1 read | 0 | None | Valid flag and state | None | Flops, about 370 in the AXI4 top |
| MEM-003 | Attribute queue, one for the read path and one for each write lane | Outstanding depth × 17 | 1 write, 1 read | 0, show-ahead | None | Pointers and flags | None | Flops, 68 and pointers each |
| MEM-004 | Length queue of a write lane | PARA_AXI_WR_BURST_DEPTH × AxLEN width | 1 write, 1 read | 0, show-ahead | None | Pointers and flags | None | Flops, 64 and pointers |
| MEM-005 | Response queue of a write lane | PARA_AXI_WR_BURST_DEPTH × 1 | 1 write, 1 read | 0, show-ahead | None | Pointers and flags | None | Flops, 8 and pointers |
| MEM-006 | W stage; in the AXI3 top also the W input stage | 1 × S + S/8 (+ ID) | 1 write, 1 read by slot | 0 | None | Valid flag only | None | Flops, 144 and control for each stage |
| MEM-009 | Lane buffer, AXI3 top with interleave depth 2 or more, one for each lane | 16 × (M + M/8) | 1 write, 1 read | 0, show-ahead | None | Pointers and flags | None | Flops, 576 and pointers each for M = 32 |
| MEM-007 | Word register of the read path | 1 × S + response | 1 write by slot, 1 read | 0 | One enable for each slot | Valid flag, full flag, slot flags | None | Flops, about 140 |
| MEM-008 | Register slices | 2 × channel width each | 1 write, 1 read | 1 | None | Flags only | None | Flops: AW 130, W 74, B 12, AR 130, R 270 |

A queue is never read when empty, so read-during-write of one entry does not happen. No storage needs initialization.

## 11. Register and programming model

### 11.1 CSR specification source

**Not required (confirmed by user, 2026-12-24):** the IP has no software-visible register and no workbook; every option is a parameter (DEC-002).

### 11.2 Software sequences

Software does not program the IP. The sequences below describe the use of the AXI interface by the connected manager. The CSR column holds no register action, because the IP has no register.

#### 11.2.1 Initialization

**Scope and prerequisites:** All configurations. The SoC supplies the clock and the reset. The flow also shows one complete transaction, which is common to all modes.

**Limitations:** The IP, the manager and the subordinate are reset together (ASM-002). A step with option O is used only on the path that the flowchart shows: S06 and S07 for a write, S08 for a read, S10 after an error.

<!-- FLOW-DIAGRAM:init_flow -->
![Flowchart of the use of m_vlsit_axi4_downsizer](figures/dns_programming_flow.svg)

```json
{
 "title": "Use of m_vlsit_axi4_downsizer",
 "out_name": "dns_programming_flow.drawio",
 "nodes": [
  {
   "id": "BEGIN",
   "kind": "start",
   "text": "Start"
  },
  {
   "id": "S01",
   "kind": "step",
   "option": "M",
   "text": "Choose the top module and the parameters"
  },
  {
   "id": "S02",
   "kind": "step",
   "option": "M",
   "text": "Assert the reset with the clock running"
  },
  {
   "id": "S03",
   "kind": "step",
   "option": "M",
   "text": "Release the reset for the IP and both neighbours"
  },
  {
   "id": "S04",
   "kind": "step",
   "option": "M",
   "text": "Issue a request on AW or AR"
  },
  {
   "id": "S05",
   "kind": "decision",
   "option": "M",
   "text": "Write request?"
  },
  {
   "id": "S06",
   "kind": "step",
   "option": "O",
   "text": "Send all write beats on W"
  },
  {
   "id": "S07",
   "kind": "step",
   "option": "O",
   "text": "Take one response on B"
  },
  {
   "id": "S08",
   "kind": "step",
   "option": "O",
   "text": "Take all read beats on R"
  },
  {
   "id": "S09",
   "kind": "decision",
   "option": "M",
   "text": "Response is SLVERR or DECERR?"
  },
  {
   "id": "S10",
   "kind": "step",
   "option": "O",
   "text": "Handle the error in the manager"
  },
  {
   "id": "FINISH",
   "kind": "end",
   "text": "End"
  }
 ],
 "edges": [
  {
   "src": "BEGIN",
   "dst": "S01"
  },
  {
   "src": "S01",
   "dst": "S02"
  },
  {
   "src": "S02",
   "dst": "S03"
  },
  {
   "src": "S03",
   "dst": "S04"
  },
  {
   "src": "S04",
   "dst": "S05"
  },
  {
   "src": "S05",
   "dst": "S06",
   "label": "yes"
  },
  {
   "src": "S05",
   "dst": "S08",
   "label": "no"
  },
  {
   "src": "S06",
   "dst": "S07"
  },
  {
   "src": "S07",
   "dst": "S09"
  },
  {
   "src": "S08",
   "dst": "S09"
  },
  {
   "src": "S09",
   "dst": "S10",
   "label": "yes"
  },
  {
   "src": "S09",
   "dst": "FINISH",
   "label": "no"
  },
  {
   "src": "S10",
   "dst": "FINISH"
  }
 ]
}
```

*Figure 11-1. Initialization and one transaction. Source: `figures/dns_programming_flow.drawio` (draw.io, VLSIT library, generated by `vlsit_flow_diagram.py`).*
<!-- /FLOW-DIAGRAM:init_flow -->

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| S01 | Choose the top module and the parameters | M | Elaboration | N/A: no register | Selects the profile, widths, depths and slices of section 8 |
| S02 | Assert the reset with the clock running | M | i_rst_n_axi = 0 | N/A: no register | Clears all control state |
| S03 | Release the reset for the IP and both neighbours | M | i_rst_n_axi = 1, synchronous to i_clk_axi | N/A: no register | The READY outputs go to 1 after the first clock edge |
| S04 | Issue a request on AW or AR | M | AXI, S side, AW or AR handshake | N/A: no register | Starts a transaction |
| S05 | Write request? | M | Decision in the manager | N/A: no register | Yes: S06. No: S08 |
| S06 | Send all write beats on W | O | AXI W, AxLEN + 1 beats | N/A: no register | The IP cuts each beat into its slots |
| S07 | Take one response on B | O | AXI B handshake | N/A: no register | One merged response for the transaction. Go to S09 |
| S08 | Take all read beats on R | O | AXI R, AxLEN + 1 beats | N/A: no register | One merged response for each beat |
| S09 | Response is SLVERR or DECERR? | M | BRESP or RRESP | N/A: no register | Yes: S10. No: end |
| S10 | Handle the error in the manager | O | Decision in the manager | N/A: no register | The IP keeps no error state and needs no clearing |

#### 11.2.2 Interrupt service

**Scope and prerequisites:** Does not apply. The IP has no interrupt output (section 6.4).

**Limitations:** Errors reach the manager by BRESP and RRESP only. The manager raises its own interrupt if it needs one.

#### 11.2.3 Direct Memory Access (DMA)

**Scope and prerequisites:** Does not apply. The IP has no DMA engine and no request lines. A DMA controller is one possible manager on the S side and uses the modes below.

**Limitations:** No restriction beyond those of the modes.

#### 11.2.4 Mode 1: pass-through transfer

**Scope and prerequisites:** AxSIZE is not greater than `lm`. Any burst type.

**Limitations:** The wide bus carries only M bits for each beat. Use this mode for registers with side effects.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| P01 | Issue the request with AxSIZE up to `lm` | M | AXI AW or AR | N/A: no register | The request appears on the M side with the same attributes |
| P02 | Transfer the data | M | AXI W or R | N/A: no register | One M-side beat for each S-side beat |
| P03 | Take the response | M | AXI B, or RRESP with the data | N/A: no register | Ends the mode; the next request can use another mode |

#### 11.2.5 Mode 2: INCR conversion

**Scope and prerequisites:** AxBURST is INCR and AxSIZE is greater than `lm`. The start can be unaligned.

**Limitations:** The access is not atomic beyond M bits (ASM-005).

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| I01 | Issue the INCR request | M | AXI AW or AR | N/A: no register | Becomes one burst, or more when it exceeds LMAX beats |
| I02 | Transfer the data | M | AXI W or R | N/A: no register | R times more beats on the M side when aligned |
| I03 | Take the response | M | AXI B, or RRESP with the data | N/A: no register | Merged over all bursts (write) or over each S-side beat (read) |

#### 11.2.6 Mode 3: WRAP conversion

**Scope and prerequisites:** AxBURST is WRAP and AxSIZE is greater than `lm`. Used by caches for the critical word first.

**Limitations:** A container above 16 M-side beats becomes up to two INCR segments, so the M side does not see a WRAP burst.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| W01 | Issue the WRAP request | M | AXI AW or AR | N/A: no register | One WRAP burst, or one or two INCR segments |
| W02 | Transfer the data in wrap order | M | AXI W or R | N/A: no register | The first beat holds the requested address |
| W03 | Take the response | M | AXI B, or RRESP with the data | N/A: no register | As mode 2 |

#### 11.2.7 Mode 4: FIXED conversion

**Scope and prerequisites:** AxBURST is FIXED and AxSIZE is greater than `lm`. Used for a FIFO window that is as wide as the S-side beat.

**Limitations:** Inside one beat the M-side address rises. A FIFO with a single M-bit address needs AxSIZE up to `lm`, which is mode 1.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| F01 | Issue the FIXED request | M | AXI AW or AR | N/A: no register | One INCR burst at the same address for each S-side beat |
| F02 | Transfer the data | M | AXI W or R | N/A: no register | The same slots repeat in each beat |
| F03 | Take the response | M | AXI B, or RRESP with the data | N/A: no register | As mode 2 |

#### 11.2.8 Mode 5: exclusive access

**Scope and prerequisites:** AxLOCK = 1. The subordinate has an exclusive monitor. The access is at most 16 M-side beats, 64 bytes for M = 32.

**Limitations:** A larger access loses its lock. Its exclusive write then always updates the memory and answers OKAY. Software shall treat an OKAY answer to the exclusive read as "not supported" and shall not issue the write.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| E01 | Issue the exclusive read | M | AXI AR, ARLOCK = 1 | N/A: no register | The lock stays when the result is one burst up to 16 beats |
| E02 | Check RRESP | M | AXI R | N/A: no register | EXOKAY on every beat: go on. OKAY: exclusive access is not supported here, leave the mode |
| E03 | Issue the exclusive write | O | AXI AW and W, AWLOCK = 1 | N/A: no register | Only after EXOKAY, with the same address, size, length and ID |
| E04 | Check BRESP | O | AXI B | N/A: no register | EXOKAY: the write was done. OKAY: repeat from E01 |

#### 11.2.9 Mode 6: AXI3 write data interleaving

**Scope and prerequisites:** AXI3 top. The manager mixes the write beats of up to PARA_AXI_WR_INTERLEAVE_DEPTH IDs. The subordinate does not need to support interleaving, and it may wait for the complete burst before AWREADY (DEC-018).

**Limitations:** Transactions with the same AWID are not interleaved. More streams than lanes can block the W channel (ERR-005).

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| L01 | Issue one AW for each stream, with different AWID | M | AXI3 AW | N/A: no register | Each ID takes a lane |
| L02 | Send the first beat of each stream in the order of the addresses | M | AXI3 W with WID | N/A: no register | REF-006 requires this order |
| L03 | Mix the other beats | M | AXI3 W with WID | N/A: no register | Each beat goes to the buffer of the lane of its WID. The burst is sent when it is complete |
| L04 | Take one response for each stream | M | AXI3 B | N/A: no register | The lane is free again after the last response |

### 11.3 CSR connection to the design

**Not required (confirmed by user, 2026-12-24):** no register exists, so nothing is connected (DEC-002).

### 11.4 APB access behavior of the CSR

**Not required (confirmed by user, 2026-12-24):** the IP has no APB interface (DEC-002).

## 12. Error handling and recovery

| Error ID | Detection condition | Observable response/status | Interrupt | Clear/recovery | Reset behavior |
|---|---|---|---|---|---|
| ERR-001 | SLVERR or DECERR on an M-side read beat | The S-side beat that contains it has the merged RRESP. Other beats keep their own response | None | None needed; the burst goes on | Lost |
| ERR-002 | SLVERR or DECERR on an M-side write response | The one BRESP of the transaction has the merged value | None | None needed; the merged value is cleared after the last response | Merged value set to EXOKAY |
| ERR-003 | Exclusive access that cannot stay one burst of up to 16 beats | Lock cleared, response OKAY. The write updates the memory | None | Software uses a smaller exclusive access (section 11.2.8) | None |
| ERR-004 | Input that violates REF-001 | Not detected, behavior not specified | None | Reset of the IP and its neighbours | Cleared |
| ERR-005 | AXI3: more interleaved write streams than lanes | Not detected. The W channel can stop | None | Reset. Set the interleave depth to the need of the manager | Cleared |
| ERR-006 | The subordinate never answers | Not detected. The transaction stays open, and requests with another ID wait | None | Timeout outside the IP, then reset | Cleared |

Priority of errors at the same time: DECERR, then SLVERR (REQ-ERR-001). Reads and writes do not affect each other. A failed part does not stop the other parts of the transaction, so a write can update some bytes and still answer with an error, as in any AXI burst.

## 13. Performance, power, and area

The targets were set before the RTL. The RTL was measured with yosys and ABC without a technology library, so the depth and flop counts are measured and the frequency is not. No timing analysis has been run (OPEN-002).

| Metric ID | Metric | Target / limit | Conditions | Measurement method | Hard / goal |
|---|---|---|---|---|---|
| PPA-001 | Maximum frequency | 1 GHz | All slices enabled, library not selected (ASM-001) | Static timing analysis after synthesis | Hard for logic depth, goal for frequency |
| PPA-002 | Area | Estimate: 1,700 flops, 1,070 with all slices disabled. Measured on the RTL: 1,708 and 1,082; AXI3 with interleave depth 1: 1,618; depth 2 (default): 3,099, before the lane buffers 1,920; depth 4: 4,877; depth 8: 8,433 | CFG-AXI4-DEF, CFG-AXI4-BYP, CFG-AXI3-DEF | Technology-independent synthesis | Goal |
| PPA-003 | Power | No value set | No library and no activity file | Synthesis with switching activity | Goal |
| PERF-001 | Throughput | 1 M-side beat for each cycle on W and R | AXI4 top, same ID, no backpressure | Simulation | Hard (REQ-PERF-001) |
| PERF-002 | AXI3 write throughput | At most 1 lost cycle for each M-side burst | AXI3 top, no backpressure | Simulation | Hard (REQ-PERF-002) |
| PERF-003 | Latency | Table in section 10.3 | Empty queues, no backpressure | Simulation | Hard (REQ-PERF-003) |

### 13.1 Frequency and combinational logic depth targets

One logic level is one library cell with at most four data inputs, for example NAND4, AOI22 or XNOR2. The depth sizes the pipeline before RTL, so a wide compare or multiplexer does not break the frequency later.

| Target ID | Clock domain | Target frequency (period) | Hard / goal | Usable logic time per stage | Maximum combinational depth per register-to-register stage | Input and output logic budget | Technology basis | Source |
|---|---|---|---|---|---|---|---|---|
| FREQ-001 | CLK-AXI | 1 GHz (1.0 ns) | Depth hard, frequency goal | About 0.75 ns after 0.25 ns for clock-to-Q, setup and uncertainty | 9 levels, fewer than 10 | Inputs: 3 levels inside the IP, except the M-side BID of the AXI3 top, see DP-009. S-side AWREADY, ARREADY and WREADY: up to 8 levels. Other outputs: 1 level after a register | Technology-independent; about 75 ps for each level with wires is assumed (ASM-001) | User answer 2026-12-24 (DEC-003) |

### 13.2 Deep combinational paths and architecture decisions

The estimates count levels as defined in 13.1, for the largest legal parameters. The measurement maps the complete RTL to cells of at most four data inputs with ABC, for the smallest depth:

| Configuration | Longest path, register to register | Longest path with ports | Limit |
|---|---|---|---|
| CFG-AXI4-DEF | 8 | 8 | 9 |
| CFG-AXI3-DEF | 8 | 8 | 9 |
| AXI3, interleave depth 1 | 8 | 8 | 9 |
| AXI3, interleave depth 4 | 8 | 8 | 9 |
| AXI3, interleave depth 8 | 9 | 9 | 9 |
| CFG-AXI4-BYP | 8 | 8 | 9, not required with slices off |
| AXI4, S 1024, M 8, address 64, ID 32 | 9 | 9 | 9 |
| AXI3, S 1024, M 8, address 64, ID 32, interleave depth 8 | 9 | 9 | 9 |

These counts have no wire load and no buffers for fanout. The result at the largest AXI3 parameters has no margin and depends on the mapper: another description of the same logic gave 10 levels in version 0.3. It shows that a mapping with 9 levels exists, not that every synthesis tool finds it (OPEN-002). A count of two-input gates gives larger numbers for the same logic (19 for AXI4 and 23 for AXI3 in the first RTL version); it is not the definition of 13.1.

| Path ID | Block / function | Start register -> end register | Estimated depth (method) | Target | Decision | Latency or interface impact | Requirement |
|---|---|---|---|---|---|---|---|
| DP-001 | AR stage and AXI4 AW stage: ID compare, permission, READY | reg_ar_id -> decode stage enable, and o_axi_arready | 7 (32-bit compare 4, permission 1, splitter free 1, enable 1) | FREQ-001 | Request held in a stage before the compare; count flags for zero and full are registers | 1 cycle in section 10.3 | REQ-PPA-001 |
| DP-002 | Splitter decode: shift by `rs`, masks | reg_ar_size -> reg_dec_span | 6 (size subtract 2, shift 3, mask 1) | FREQ-001 | Results stored in the decode stage | 1 cycle in section 10.3 | REQ-PPA-001 |
| DP-003 | Segment load: XOR and off - 1 | reg_dec_off -> reg_rem | 6 (12-bit decrement 4, select 2) | FREQ-001 | XOR replaces a 12-bit subtraction | None | REQ-RTL-004 |
| DP-004 | Split loop: last-burst test, next length and address | reg_rem -> reg_rem, reg_word | 7 (OR of the upper bits 2, 8-bit step 3, select 2) | FREQ-001 | Only upper bits are stepped | One burst for each cycle | REQ-PPA-001 |
| DP-005 | W stage: slot select 128 to 1 | reg_ws_slot (one-hot) -> W slice | 7 (AND-OR 1, OR tree 4, slice input select 2) | FREQ-001 | One-hot slot register; fanout of up to 1024 bits is buffered | None | REQ-PPA-001 |
| DP-006 | Beat address: next address and slots | reg_beat_addr -> W stage slots | 7 (7-bit increment 3, wrap mask 2, one-hot decode 2) | FREQ-001 | Only the low 7 bits are kept | None | REQ-PPA-001 |
| DP-007 | AXI3 W input stage: WID compare, lane select | reg_wa_id -> reg_ws_slot | 8 (32-bit compare 4, 8-lane select 3, load 1) | FREQ-001 | Separate W input stage in the AXI3 top | 1 cycle in section 10.3 | REQ-PPA-001 |
| DP-008 | AXI3 AW stage: compare with 8 lanes | reg_aw_id -> lane select -> decode enable | 5 after a registered compare | FREQ-001 | The compare result is a register; one AW in two cycles | AXI3 AW rate 1 in 2 cycles | REQ-PPA-001 |
| DP-009 | B routing: BID compare, response merge | i_axi_bid -> B slice | 9 (32-bit compare 4, 8-lane select 3, merge 2) | FREQ-001 | Meets the depth, but starts at an input port: only 1 lane in the AXI4 top, which gives 2 levels | The integrator registers the M-side B channel when the AXI3 top runs near 1 GHz (OPEN-003) | REQ-PPA-001 |
| DP-010 | Word register: slot write, RRESP merge | reg_word_slot -> word register | 3 | FREQ-001 | Meets the target | None | REQ-PPA-001 |

## 14. RTL implementation contract

### 14.1 Required coding baseline

REF-003 is mandatory and has no local exception. The points that matter most for this IP are:

- One module per file, ANSI ports, `input wire` and `output logic`, unsigned four-state vectors, named connections.
- `always_ff` with one clock for each register block, `always_comb` with defaults for logic, no latch (user rule), no function call that hides a deep path.
- Generate loops for lanes and slots with constant bounds. The lane instance is `gen_lane[n].u_lane`.
- No division, multiplication or remainder operator in the RTL. log2 of a parameter is an elaboration constant.
- Comments state the function of each block named in section 4.1 of the module file.

### 14.2 RTL hierarchy

This is a new design. The hierarchy has the fewest modules that meet the constraints:

- m_vlsit_dns_burst_split, m_vlsit_dns_beat_addr and m_vlsit_dns_slice are separate because the write and the read path both use them.
- m_vlsit_dns_wr_lane is separate because the AXI3 top needs several copies.
- m_vlsit_dns_wr_path and m_vlsit_dns_rd_path are separate because both top modules use them.
- The AW stage, W stages, AW select, B routing, AR stage, ID rule and word register are small and not shared, so they stay function blocks of their path.
- m_vlsit_dns_run_flag is separate because the top holds connections only (REQ-RTL-001) and both paths use the flag. It has no other owner (DEC-019).

| Module | Responsibility | Parent / instance | Clock/reset domains | Interface | Source | Module specification |
|---|---|---|---|---|---|---|
| m_vlsit_axi4_downsizer | Structural top, AXI4: ports, parameters, interconnect and instances, with the tie of the unused WID input | None, top | CLK-AXI / RST-AXI | Section 6 | top | N/A: described by this file |
| m_vlsit_axi3_downsizer | Structural top, AXI3: ports, parameters, interconnect and instances, with the tie of the unused QOS and REGION inputs | None, top | CLK-AXI / RST-AXI | Section 6 | top | N/A: described by this file |
| m_vlsit_dns_wr_path | Write path | both tops / u_wr_path | CLK-AXI / RST-AXI | AW, W, B of both sides | new | [M01](modules/M01_m_vlsit_dns_wr_path.md) |
| m_vlsit_dns_wr_lane | State of one write ID | m_vlsit_dns_wr_path / gen_lane[n].u_lane | CLK-AXI / RST-AXI | Request, burst, slots, response | new | [M02](modules/M02_m_vlsit_dns_wr_lane.md) |
| m_vlsit_dns_rd_path | Read path | both tops / u_rd_path | CLK-AXI / RST-AXI | AR, R of both sides | new | [M03](modules/M03_m_vlsit_dns_rd_path.md) |
| m_vlsit_dns_burst_split | Burst splitter | m_vlsit_dns_wr_lane, m_vlsit_dns_rd_path / u_split | CLK-AXI / RST-AXI | Request, burst | new | [M04](modules/M04_m_vlsit_dns_burst_split.md) |
| m_vlsit_dns_beat_addr | Beat address and slots | m_vlsit_dns_wr_lane, m_vlsit_dns_rd_path / u_beat | CLK-AXI / RST-AXI | Attributes, slots | new | [M05](modules/M05_m_vlsit_dns_beat_addr.md) |
| m_vlsit_dns_slice | Register slice or wires | both paths / u_aw_slice, u_w_slice, u_b_slice, u_ar_slice, u_r_slice | CLK-AXI / RST-AXI | Valid, ready, data | new | [M06](modules/M06_m_vlsit_dns_slice.md) |
| m_vlsit_dns_run_flag | Run flag: 0 in reset, 1 from the first clock edge after it | both tops / u_run_flag | CLK-AXI / RST-AXI | Run flag | new | [M07](modules/M07_m_vlsit_dns_run_flag.md) |
| m_vlsit_sfifo_1clk | Show-ahead queue of flops | u_attr_fifo, u_len_fifo, u_resp_fifo | CLK-AXI / RST-AXI | Write, read, full, empty | reused | N/A: copy of `014_AXI4_Upsizer/rtl/common/m_vlsit_sfifo_1clk.sv` (DEP-001) |
| m_vlsit_tie | Constant for unused inputs | AXI4 top / u_tie_wid; AXI3 top / u_tie_qos_region | None | Constant output | reused | N/A: library cell wrapper of `000_Common/rtl_lib` (DEP-001) |

### 14.3 Synthesis assumptions

| Item | Value / source |
|---|---|
| Top / source file list | m_vlsit_axi4_downsizer and m_vlsit_axi3_downsizer; `rtl/filelist.f`, delivered with the RTL |
| Frontend version and options | Not selected (OPEN-002) |
| Parameters/configuration | Section 8 |
| Libraries/corners | Not selected (OPEN-002) |
| Memory flow | N/A: no memory macro |
| Lint rule configuration | Rule checker of vlsit-rtl-generator and one lint tool, no waiver without a written reason |

## 15. Verification specification

### 15.1 Scope and strategy

Levels: block simulation, protocol checking, formal checks of the handshake and queue properties, lint, structural analysis for combinational paths. CDC and RDC do not apply. The simulation plan of 15.2 has been run on the RTL; the results are in [verification/dv_spec.md](../../verification/dv_spec.md). Formal proof has not been run.

**Checks done on this specification.** The cycle model in `verification/models` was run before the specification was written (DEC-013):

- `check_model.py conv`: closed form of section 10.2 against the byte addresses of REF-001 A3.4.2. 222,248 transactions, no difference.
- `check_model.py traffic`: random traffic with random stalls, byte-level compare, protocol rules, ID rules, response merge. Nine configurations with three seeds each, all passed. The AXI3 configurations were also run with a subordinate that gives AWREADY only after the complete burst, all passed.
- `check_mutants.py`: 12 faults were put into the model, one at a time. All 12 were detected.

These results show that the specified behavior is consistent. The RTL is compared with the same model in every clock cycle by `tests/run_sim.py replay`: the 18 waveforms of section 10.3 and 24 random runs.

### 15.2 Requirement-based test plan

| Test ID | Requirements | Scenario / stimulus | Expected result | Test type | Configuration |
|---|---|---|---|---|---|
| TEST-001 | REQ-FUNC-002, REQ-FUNC-004, REQ-FUNC-013 | Aligned INCR writes, 1 to 16 beats | One burst, bytes correct, WLAST correct | Directed | CFG-AXI4-DEF |
| TEST-002 | REQ-FUNC-004, REQ-FUNC-012, REQ-FUNC-013 | Unaligned INCR writes, every start slot, sparse strobes | First burst shorter, slots without strobes still sent | Directed | CFG-AXI4-DEF |
| TEST-003 | REQ-FUNC-005 | WRAP with container up to 16 M-side beats, every start | One WRAP burst | Directed | CFG-AXI4-DEF |
| TEST-004 | REQ-FUNC-007 | FIXED reads and writes, 1 to 16 beats, aligned and not | One INCR burst for each beat | Directed | CFG-AXI4-DEF |
| TEST-005 | REQ-FUNC-002, REQ-FUNC-003, REQ-FUNC-012 | Pass-through writes of every size and burst type | Attributes unchanged, strobes in the right lanes | Directed | CFG-AXI4-DEF |
| TEST-006 | REQ-FUNC-004, REQ-FUNC-008, REQ-FUNC-016 | INCR reads around 255, 256, 257 and 1024 M-side beats | Bursts of 256 and a rest | Directed | CFG-AXI4-DEF |
| TEST-007 | REQ-FUNC-006 | WRAP with container above 16 M-side beats, every start | One or two INCR segments | Directed | CFG-AXI4-DEF |
| TEST-008 | REQ-FUNC-003, REQ-FUNC-012 | Pass-through reads of every size and burst type | One beat for each beat, right lanes | Directed | CFG-AXI4-DEF |
| TEST-009 | REQ-FUNC-014, REQ-FUNC-015, REQ-IF-002 | W before AW, also for each write of a slow AW channel; long stalls on each channel alone and together | No loss, stable payload, W not blocked by AWREADY | Directed | CFG-AXI4-DEF |
| TEST-010 | REQ-FUNC-011 | Exclusive pairs of 1 to 128 bytes, INCR and WRAP, single FIXED; AXI3 locked accesses | Lock kept or cleared as specified | Directed | CFG-AXI4-DEF, CFG-AXI3-DEF |
| TEST-011 | REQ-FUNC-019, REQ-FUNC-020, REQ-PARAM-003 | Same and changing IDs, queue full | Another ID waits, order kept | Directed | CFG-DEPTH-2 |
| TEST-012 | REQ-FUNC-016, REQ-FUNC-018, REQ-ERR-001, REQ-ERR-002, REQ-ERR-003 | Every pair of responses in every position | Merged by priority, one BRESP, no early end | Directed | CFG-AXI4-DEF |
| TEST-013 | REQ-FUNC-008, REQ-FUNC-021, REQ-FUNC-022, REQ-FUNC-023, REQ-FUNC-024, REQ-PARAM-005 | AXI3 writes with 1 to 4 interleaved streams, lanes full; AWREADY only after the complete burst | Data at the right address, first data in address order | Directed | CFG-AXI3-DEF, CFG-AXI3-IL4 |
| TEST-014 | REQ-IF-004, REQ-RESET-001, REQ-RESET-002 | Reset at start and in the middle of traffic | Outputs 0, clean restart | Directed | All |
| TEST-015 | REQ-PERF-001, REQ-PERF-002, REQ-PERF-003 | Back-to-back bursts without stalls; single transactions | Throughput and latency of section 10 | Directed | CFG-AXI4-DEF, CFG-AXI3-DEF |
| TEST-016 | REQ-PARAM-001 to REQ-PARAM-005 | Extreme widths, address 12 and 64, ID 1 and 32, burst depth 2 | Function unchanged | Random | CFG-MIN-RATIO, CFG-MAX-RATIO, CFG-MAX-AXI3 |
| TEST-017 | REQ-IF-005, REQ-PERF-003 | Each slice disabled alone, all disabled | Same data, latency one cycle less | Directed | CFG-AXI4-BYP, CFG-AXI3-BYP |
| TEST-018 | REQ-FUNC-001, REQ-FUNC-009, REQ-FUNC-010, REQ-FUNC-017, REQ-VER-001, REQ-VER-002 | Random traffic of all types with random stalls and errors, wrong RLAST from the subordinate model | Byte compare and protocol checks clean | Random | All |
| TEST-019 | REQ-IF-003 | Change each input between clock edges | No output changes | Directed | CFG-AXI4-DEF, CFG-AXI3-DEF |
| TEST-020 | REQ-RTL-004 | Splitter alone against the model, all sizes, lengths and start words | Same bursts | Directed | CFG-AXI4-DEF, CFG-MAX-AXI3 |

### 15.3 Assertions and coverage

Properties are placed in a bind file outside the synthesis RTL, clocked by i_clk_axi and disabled while i_rst_n_axi is 0.

| Property / coverage ID | Intent | Requirements | Checker / source set | Acceptance criterion |
|---|---|---|---|---|
| SVA-001 | Bytes selected on the M side equal those of the S side for each transaction | REQ-FUNC-001 | Scoreboard and bind file | No failure |
| SVA-002 | Each M-side request has legal length, type, address, attributes and lock | REQ-FUNC-002 to REQ-FUNC-011 | Bind file on the splitter | No failure |
| SVA-003 | First slot is not above the last slot; both match the reference address | REQ-FUNC-012 | Bind file on the beat address | No failure |
| SVA-004 | Number of M-side W beats matches AxLEN; WLAST only on the last; no W accepted without a pending AW | REQ-FUNC-013, REQ-FUNC-014 | Bind file on the write path | No failure |
| SVA-005 | WVALID never comes before the AWVALID of its burst | REQ-FUNC-015 | Bind file on the write path | No failure |
| SVA-006 | S-side RRESP is the merged value; RLAST only on the last beat | REQ-FUNC-016, REQ-ERR-001 | Bind file on the read path | No failure |
| SVA-007 | One S-side B for each AW, with the merged value | REQ-FUNC-018, REQ-ERR-001 | Bind file on the lane | No failure |
| SVA-008 | ID and depth rules | REQ-FUNC-019 to REQ-FUNC-021 | Bind file on both paths | No failure |
| SVA-009 | AXI3 first data beats follow the order of the M-side addresses | REQ-FUNC-022 | Bind file on the write path | No failure |
| SVA-010 | VALID and payload stable until READY, on both sides | REQ-IF-001, REQ-IF-002 | Protocol checker | No failure |
| SVA-011 | Outputs and valid flags in and after reset; no unknown value on a valid payload | REQ-IF-004, REQ-RESET-001, REQ-RTL-003 | Bind file on the top | No failure |
| COV-001 | Cross of burst type, size, start slot and length group | REQ-FUNC-004 to REQ-FUNC-008 | Covergroup on the S-side request | Every legal bin hit |
| COV-002 | FSM states and transitions; queues empty, full, push and pop together | REQ-FUNC-008, REQ-FUNC-019 | Covergroup on the paths | Every bin hit |
| COV-003 | Pairs of responses in one S-side beat and in one write | REQ-ERR-001 | Covergroup on the merge | All 16 pairs hit |
| COV-004 | AXI3: number of IDs in flight. A switch of the ID inside an M-side burst must not occur with interleave depth 2 or more | REQ-FUNC-021, REQ-FUNC-022 | Covergroup on the lanes | Every bin hit |

### 15.4 Formal, CDC, and RDC

| Analysis | Scope | Assumptions / constraints | Evaluation method |
|---|---|---|---|
| Formal | Splitter, beat address, slice and queue control | Legal requests; small widths and depths | Proof of SVA-002, SVA-003, SVA-010 and the queue limits |
| CDC / RDC | Not applicable, because there is one clock and one reset | Reset release synchronous to the clock (ASM-002) | Structural lint confirms one clock domain |

## 16. DFT and testability

| Topic | Requirement / decision |
|---|---|
| Scan architecture and scan eligibility | All flops are scannable. No latch, no gated clock in the RTL |
| Scan/test clocks, controls, reset behavior | The SoC controls i_clk_axi and i_rst_n_axi in test mode |
| Test-mode entry/exit and safe state | N/A: the IP has no test mode of its own |
| MBIST, memory repair, LBIST | N/A: no memory macro |
| Test access, wrappers, test points | Decided by the SoC DFT flow |
| Clock-gating test enable | Only for gates that synthesis inserts; connected by the SoC flow |
| ATPG constraints and exclusions | None |
| DFT insertion architecture and generated test artifacts | Owned by the SoC flow |

## 17. Physical design and timing integration

### 17.1 Timing constraints and budgets

The IP has one clock and needs no exception. An SDC file is delivered with the RTL in `sdc/`.

#### 17.1.1 Clock and analysis scenarios

| Clock ID | Port / source object | Primary/generated and master | Period, waveform, phase / ratio | Latency / uncertainty / transition | Clock group / mode | Constraint source |
|---|---|---|---|---|---|---|
| CLK-AXI | i_clk_axi | Primary | 1.0 ns, 50 percent duty, target of FREQ-001 | Set by the SoC; 0.25 ns is reserved for clock-to-Q, setup and uncertainty | Single clock, functional mode | `sdc/` with the RTL |

#### 17.1.2 Interface timing budgets

| Interface / port group | Direction | Reference clock | External min / max delay | Input transition / output load | IP timing budget | Mode / condition | Constraint source |
|---|---|---|---|---|---|---|---|
| All inputs except the M-side BID and BRESP | Input | CLK-AXI | 0 / 60 percent of the period | Set by the SoC | 40 percent | All slices on | `sdc/` with the RTL |
| M-side BID and BRESP, AXI3 top | Input | CLK-AXI | 0 / 10 percent of the period | Set by the SoC | 90 percent (DP-009) | All slices on | `sdc/` with the RTL |
| S-side AWREADY, ARREADY, WREADY | Output | CLK-AXI | 0 / 20 percent of the period | Set by the SoC | 80 percent | All slices on | `sdc/` with the RTL |
| All other outputs | Output | CLK-AXI | 0 / 60 percent of the period | Set by the SoC | 40 percent | All slices on | `sdc/` with the RTL |

The three S-side READY outputs come from registers through up to 8 levels, because the slices of AW, W and AR are on the M side. A design that is close to 1 GHz with long wires on the S side needs a register slice of the interconnect there (OPEN-003). Transition, capacitance and fanout limits come from the library.

#### 17.1.3 Timing exception inventory

| Exception ID | Type / SDC command | From | Through | To | Value and setup/hold/min/max meaning | Mode / condition | Technical rationale |
|---|---|---|---|---|---|---|---|
| None | None | None | None | None | None | All | Every path is a single-cycle path of one clock (REQ-PD-001). The asynchronous assertion of the reset is handled by recovery and removal checks |

### 17.2 Physical assumptions

| Topic | Requirement / assumption |
|---|---|
| Hard/memory macros and views | None |
| Floorplan, placement region, pin placement | S-side pins on one edge and M-side pins on the opposite edge shorten the data path |
| Utilization/congestion target | Set by the SoC. The slot multiplexer of ratio 64 and 128 is the densest part |
| Power intent, clock/reset trees | One clock tree and one reset tree |
| High-fanout controls, physical-only cells | One-hot slot select drives up to 1152 data and strobe bits at S 1024; synthesis buffers it |
| ECO/spare cells | Set by the SoC |
| Extraction and timing-analysis corners | Set by the SoC |
| Delivery form: RTL/netlist/hardened layout | Soft RTL |

## 18. Security, safety, and reliability

| Topic | Requirement / rationale | Verification method / expected behavior |
|---|---|---|
| Security boundary and threat assumptions | N/A: the IP is a bus adapter inside one trust domain | Inspection |
| Access control / privilege | AxPROT passes unchanged; the subordinate decides | TEST-018 |
| Secure clearing / zeroization | N/A: no key is stored. Data stay in payload registers until they are overwritten | Inspection |
| Information leakage / side channels | Unwritten slots of RDATA are 0, so old data do not reach a manager (REQ-FUNC-016) | TEST-008 |
| ECC/parity and fault detection | N/A: not requested by the user | Inspection |
| Safety goal / integrity level | N/A: no safety goal is assigned | Inspection |
| Diagnostics, fail-safe state, recovery | Error responses are forwarded; there is no timeout (ERR-006) | TEST-012 |

## 19. Requirement-to-verification traceability

| Requirement ID | RTL module/location | Test/property | Verification method / analysis | Configuration |
|---|---|---|---|---|
| REQ-FUNC-001 | both tops | TEST-018, SVA-001 | Simulation with a byte scoreboard | All |
| REQ-FUNC-002 | m_vlsit_dns_burst_split | TEST-001, TEST-005, SVA-002 | Simulation, assertion | All |
| REQ-FUNC-003 | m_vlsit_dns_burst_split | TEST-005, TEST-008, SVA-002 | Simulation, assertion | All |
| REQ-FUNC-004 | m_vlsit_dns_burst_split | TEST-001, TEST-002, TEST-006, SVA-002 | Simulation, assertion | All |
| REQ-FUNC-005 | m_vlsit_dns_burst_split | TEST-003, SVA-002 | Simulation, assertion | All |
| REQ-FUNC-006 | m_vlsit_dns_burst_split | TEST-007, SVA-002 | Simulation, assertion | All |
| REQ-FUNC-007 | m_vlsit_dns_burst_split | TEST-004, SVA-002 | Simulation, assertion | All |
| REQ-FUNC-008 | m_vlsit_dns_burst_split | TEST-006, TEST-013, SVA-002 | Simulation, assertion | All |
| REQ-FUNC-009 | m_vlsit_dns_burst_split | TEST-018, SVA-002 | Assertion, protocol checker | All |
| REQ-FUNC-010 | m_vlsit_dns_burst_split | TEST-018, SVA-002 | Simulation, assertion | All |
| REQ-FUNC-011 | m_vlsit_dns_burst_split | TEST-010, SVA-002 | Simulation, assertion | All |
| REQ-FUNC-012 | m_vlsit_dns_beat_addr | TEST-002, TEST-005, TEST-008, SVA-003 | Simulation, assertion | All |
| REQ-FUNC-013 | m_vlsit_dns_wr_path, m_vlsit_dns_wr_lane | TEST-001, TEST-002, SVA-004 | Simulation, assertion | All |
| REQ-FUNC-014 | m_vlsit_dns_wr_path | TEST-009, SVA-004 | Simulation, assertion | All |
| REQ-FUNC-015 | m_vlsit_dns_wr_lane | TEST-009, SVA-005 | Simulation, assertion | All |
| REQ-FUNC-016 | m_vlsit_dns_rd_path | TEST-006, TEST-012, SVA-006 | Simulation, assertion | All |
| REQ-FUNC-017 | m_vlsit_dns_rd_path, m_vlsit_dns_wr_path | TEST-018 | Inspection, simulation | All |
| REQ-FUNC-018 | m_vlsit_dns_wr_lane | TEST-012, SVA-007 | Simulation, assertion | All |
| REQ-FUNC-019 | m_vlsit_dns_rd_path | TEST-011, SVA-008 | Simulation, assertion | All |
| REQ-FUNC-020 | m_vlsit_dns_wr_path | TEST-011, SVA-008 | Simulation, assertion | AXI4 top |
| REQ-FUNC-021 | m_vlsit_dns_wr_path | TEST-013, SVA-008 | Simulation, assertion | AXI3 top |
| REQ-FUNC-022 | m_vlsit_dns_wr_path | TEST-013, SVA-009 | Simulation, assertion | AXI3 top |
| REQ-FUNC-023 | m_vlsit_dns_wr_path | TEST-013 | Simulation | AXI3 top |
| REQ-FUNC-024 | both tops | TEST-013, TEST-018 | Protocol checker, lint | Both tops |
| REQ-IF-001 | both tops | TEST-018, SVA-010 | Protocol checker, lint | All |
| REQ-IF-002 | m_vlsit_dns_slice, both paths | TEST-009, SVA-010 | Assertion, formal | All |
| REQ-IF-003 | both paths | TEST-019, structural analysis | Structural analysis | All slices enabled |
| REQ-IF-004 | both tops | TEST-014, SVA-011 | Reset test, assertion | All |
| REQ-IF-005 | m_vlsit_dns_slice | TEST-017 | Simulation | All |
| REQ-CLK-001 | all modules | Inspection | Inspection | All |
| REQ-RESET-001 | all modules | TEST-014, SVA-011 | Reset test | All |
| REQ-RESET-002 | all modules | TEST-014 | Reset test | All |
| REQ-PARAM-001 | both tops | TEST-016 | Simulation of the extremes | All |
| REQ-PARAM-002 | both tops | TEST-016 | Simulation of the extremes | All |
| REQ-PARAM-003 | both paths | TEST-011, TEST-016 | Simulation | All |
| REQ-PARAM-004 | m_vlsit_dns_wr_lane | TEST-016 | Simulation | All |
| REQ-PARAM-005 | m_vlsit_axi3_downsizer | TEST-013, TEST-016 | Simulation | AXI3 top |
| REQ-PARAM-006 | both tops | Inspection | Inspection | All |
| REQ-ERR-001 | m_vlsit_dns_rd_path, m_vlsit_dns_wr_lane | TEST-012, SVA-006, SVA-007 | Simulation, assertion | All |
| REQ-ERR-002 | both paths | TEST-012 | Simulation | All |
| REQ-ERR-003 | all modules | TEST-012 | Simulation, inspection | All |
| REQ-ERR-004 | all modules | Inspection | Inspection | All |
| REQ-PERF-001 | both paths | TEST-015 | Simulation | AXI4 top |
| REQ-PERF-002 | m_vlsit_dns_wr_path | TEST-015 | Simulation | AXI3 top |
| REQ-PERF-003 | both paths | TEST-015, TEST-017 | Simulation | All |
| REQ-PPA-001 | all modules | Analysis (section 13.2) | Synthesis and static timing analysis | All slices enabled |
| REQ-RTL-001 | both tops | Inspection | Inspection | All |
| REQ-RTL-002 | all modules | Analysis with rule checker and lint | Rule checker, lint | All |
| REQ-RTL-003 | all modules | SVA-011 | Inspection, assertion | All |
| REQ-RTL-004 | m_vlsit_dns_burst_split | TEST-020 | Inspection, equivalence with the model | All |
| REQ-VER-001 | not in RTL | TEST-018 | Review | All |
| REQ-VER-002 | not in RTL | TEST-018 | Simulation | All |
| REQ-PD-001 | all modules | Inspection | Constraint inspection | All |

## 20. Assumptions, dependencies, and decisions

| ID | Type | Assumption / dependency / unresolved decision | Technical impact / version / configuration | Resolution / status |
|---|---|---|---|---|
| DEC-001 | Decision | The IP follows the framework and the naming rule of `014_AXI4_Upsizer` | Two tops, parameter names, documentation style | User, 2026-12-24 |
| DEC-002 | Decision | One clock, one reset, no register, no interrupt, no CDC, no power domain; widths are powers of 2 from 8 to 1024 | Sections 6 to 8 and 11 | User, 2026-12-24, as part of DEC-001 |
| DEC-003 | Decision | Target 1 GHz with fewer than 10 logic levels between registers | Pipeline of section 13.2 | User, 2026-12-24 |
| DEC-004 | Decision | Each channel has a slice that a parameter can remove | REQ-IF-003 and 1 GHz hold only with all slices | User, 2026-12-24 |
| DEC-005 | Decision | Several transactions of one ID in flight; another ID waits | No reorder buffer, less parallelism for mixed IDs | User, 2026-12-24 |
| DEC-006 | Decision | Full support of WRAP and FIXED | OP-001. Other public downsizers reject some of them | User, 2026-12-24 |
| DEC-007 | Decision | Lock kept only when the result is one burst of at most 16 beats | REQ-FUNC-011 | User, 2026-12-24 |
| DEC-008 | Decision | AXI3 top with write interleaving. For this, AXI3 writes may have as many IDs in flight as there are lanes. The waiting rule of DEC-005 applies to reads and to AXI4 writes | REQ-FUNC-021 | Interleaving: user, 2026-12-24. The exception to DEC-005 follows from it and was reported to the user |
| DEC-009 | Decision | No error creation, no timeout, no check of input or parameters | ERR-004 to ERR-006 | Taken from the framework of DEC-001 |
| DEC-010 | Decision | A slot without strobes is still sent | Beat count is known from the request; some M-side cycles carry no data | Proposed by the author |
| DEC-011 | Decision | PARA_AXI_WR_BURST_DEPTH, default 8 | Limits M-side write bursts in flight for each lane | Proposed by the author |
| DEC-012 | Decision | Response priority DECERR, SLVERR, OKAY, EXOKAY | Same order as the AMD and Arm converters in the research log | Proposed by the author |
| DEC-013 | Decision | Cycle model with fault injection as evidence before RTL | `verification/models` | Proposed by the author |
| DEC-014 | Decision | 18 waveforms: 16 and two with slices disabled | Section 10.3 | User, 2026-12-24 |
| DEC-018 | Decision | AXI3 top with interleave depth 2 or more: each lane stores the M-side beats of a burst, and the burst opens when it is complete. Bursts are sent one after the other | A subordinate that waits for the complete burst before AWREADY cannot stop the write path. Costs flops (MEM-009) and latency (section 10.3). Always present, so no setting brings the deadlock back. Replaces DEP-002 and DEP-003 | BUG-004; approved by the user on 2026-12-25 (option A) |
| ASM-001 | Assumption | Ten levels of the definition in 13.1 fit in 1 ns of the target library | Frequency goal | Open until a library is selected (OPEN-002) |
| ASM-002 | Assumption | The reset is released synchronously, and both neighbours are reset together with the IP | No reset synchronizer inside | Integrator |
| ASM-003 | Assumption | The applications of section 1.4 are typical examples; the numbers are typical values, not measurements | Default parameters | Confirmed by the user, 2026-12-24 |
| ASM-004 | Assumption | Splitting a Non-modifiable transaction that is wider than M is acceptable to the system | REF-001 A4.3.1 permits it for a downsizer | Integrator |
| ASM-005 | Assumption | No agent needs single-copy atomicity above M bits behind the IP | REF-001 A7.1 | Integrator |
| DEP-001 | Dependency | m_vlsit_sfifo_1clk (local copy from 014) and m_vlsit_tie (000_Common) | Reused RTL | Available in the repository |
| DEC-015 | Decision | With the AW slice on, the length of a burst is queued when the slice takes the burst, and its W beats wait while the burst is in the skid register of the slice | Port `i_bst_hidden` of the lane. Needed for REQ-FUNC-015 when AWREADY is low for a long time | RTL generation, BUG-002; confirmed by the user on 2026-12-25 |
| DEC-016 | Decision | AXI3 top: WREADY counts the beat that leaves the W input stage as taken | Port `o_ent_more` of the beat address and the lane. Needed for REQ-FUNC-014. WF-016: WREADY is 0 in one more cycle | RTL generation, BUG-003; confirmed by the user on 2026-12-25 |
| DEC-017 | Decision | SVA-001, SVA-002 and SVA-004 to SVA-009 are checks of the scoreboard at the pins, and COV-001 to COV-004 are counters. SVA-003 and COV-002 use a bind file | The simulator flow has no coverage database. The rules are the same | RTL generation; confirmed by the user on 2026-12-25 |
| DEC-019 | Decision | The run flag is a module of its own, m_vlsit_dns_run_flag. The two tops hold connections and instances only | Same register and same cycle behavior as before. REQ-RTL-001 no longer allows the run flag in the top | Rules HIE-02 and R-089; approved by the user on 2026-12-25 |
| DEP-002 | Dependency | Withdrawn in version 0.3: the subordinate had to accept interleaved write data | The IP does not send interleaved write data any more | Closed by DEC-018 |
| DEP-003 | Dependency | Withdrawn in version 0.3: the subordinate was not allowed to wait for the complete burst before AWREADY | The complete burst is inside the IP before AWVALID, so its data never wait for the S side (BUG-004) | Closed by DEC-018 |
| OPEN-001 | Unresolved | REF-001 has no converted Markdown copy in the skill folder | Clauses were read from the PDF text; section numbers are those of Issue H.c | Convert the PDF locally if a searchable copy is wanted |
| OPEN-002 | Unresolved | Library, corner and synthesis tool | The frequency is not measured | Needed before synthesis |
| OPEN-003 | Unresolved | S-side READY outputs use 80 percent of the period, and the AXI3 B input uses 90 percent | May need extra slices in the interconnect at 1 GHz | Decide when the floorplan and library are known |

## 21. Glossary

| Term / acronym | Definition |
|---|---|
| AXI | Advanced eXtensible Interface, the Arm AMBA bus protocol of REF-001 |
| S side, M side | Wide subordinate interface and narrow manager interface of the IP |
| Beat | One transfer on a data channel |
| Burst | One address with its beats |
| Container | Address block inside which a WRAP burst turns around |
| CDC, RDC | Clock-domain crossing, reset-domain crossing |
| CSR | Control and status register |
| DFT | Design for test |
| Exclusive access | Read and write pair with AxLOCK = 1 that detects a write in between |
| FSM | Finite-state machine |
| Lane | Hardware for the state of one write ID |
| LMAX | Longest INCR burst of the profile, 256 or 16 beats |
| Modifiable | AXI attribute AxCACHE[1] that permits changes of a transaction |
| Pass-through | Transaction whose attributes are not changed |
| PPA | Power, performance, area |
| Segment | Contiguous part of a converted transaction, before the split at LMAX |
| Slice | Register stage with valid and ready |
| Slot | M-bit part of the S-side data bus |

## 22. References used to shape this template

1. The section structure is the VLSIT ASIC IP Design Specification Template of the skill vlsit-asic-ip-microspec.
2. The study of other converters is in [research/reference_ip_log.md](../../research/reference_ip_log.md). Ideas were compared; no code was copied.
