---
module: "m_vlsit_dns_beat_addr"
top_specification: "../VLSIT_AXI4_DOWNSIZER_HDS.md"
revision: "0.4"
---

# M05. m_vlsit_dns_beat_addr module specification

The TOP specification is [VLSIT_AXI4_DOWNSIZER_HDS.md](../VLSIT_AXI4_DOWNSIZER_HDS.md). It defines the requirements, the conversion rules and the terms slot, segment and lane. This file adds what this module needs.

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_vlsit_dns_beat_addr` |
| Parent and instance names | m_vlsit_dns_wr_lane / u_beat; m_vlsit_dns_rd_path / u_beat |
| Purpose | Gives the first slot, the last slot and the last flag of each S-side beat |
| TOP requirements implemented | REQ-FUNC-012 |
| Clock and reset domains | CLK-AXI (i_clk_axi), RST-AXI (i_rst_n_axi) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | Queue of accepted requests | PARA_DEPTH entries | REQ-FUNC-019, REQ-FUNC-021 |
| MF-02 | Transfer address for INCR, WRAP and FIXED | Always | REQ-FUNC-012 |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | Store the attributes | i_push | Entry valid | 1 | REQ-FUNC-012 |
| MFN-02 | Give the slot range of the beat | Entry valid | o_slot_first and o_slot_last | 0 | REQ-FUNC-012 |
| MFN-03 | Go to the next beat | i_beat_nxt | Next address and count, or next entry after the last beat | 1 | REQ-FUNC-012 |

## 4. Architecture

### 4.1 Function blocks and child instances

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| Beat address | function | Uses the start address for beat 0 and a register for the others. Next address: aligned address plus the size; WRAP keeps the bits above the container mask; FIXED does not change | Low address, log2(S/8) bits | u_attr_fifo | Slot range |
| Beat counter | function | Counts beats from 0 and compares with AxLEN. Returns to 0 after the last beat and removes the entry | Counter of AxLEN width | u_attr_fifo, i_beat_nxt | o_beat_last, u_attr_fifo |
| Slot range | function | First slot from the address; last slot from the address with the low AxSIZE bits set to 1 | None | Beat address | o_slot_first, o_slot_last |
| u_attr_fifo | instance (`m_vlsit_sfifo_1clk`) | Low address, AxLEN, AxSIZE and AxBURST of each request | TOP MEM-003 | Parent | Beat address, Beat counter |

### 4.2 Block diagram

![Block diagram of m_vlsit_dns_beat_addr](figures/m05_block_diagram.svg)

```json
{
 "page_name": "BLOCK_DIAGRAM",
 "out_name": "m05_block_diagram.drawio",
 "table_suffix": "M_VLSIT_DNS_BEAT_ADDR",
 "layout": {
  "gap_h": 150,
  "gap_v": 110,
  "margin": 40,
  "block_h": 60
 },
 "top": {
  "frame_label": [
   "u_beat",
   "(m_vlsit_dns_beat_addr)"
  ],
  "block_label": [
   "u_beat",
   "(m_vlsit_dns_beat_addr)"
  ],
  "block_row": [
   "u_beat (m_vlsit_dns_beat_addr)",
   "Beat address and slot range.",
   "Section 1"
  ]
 },
 "frame_row": [
  "u_beat (m_vlsit_dns_beat_addr) frame",
  "Beat address and slot range.",
  "Section 1"
 ],
 "frame_interfaces": [
  "ATT",
  "LAST",
  "SLOT"
 ],
 "blocks": [
  {
   "key": "FI",
   "label": [
    "u_attr_fifo",
    "(m_vlsit_sfifo_1clk)"
   ],
   "width": 220,
   "row": 0,
   "col": 0,
   "row_name": "u_attr_fifo (m_vlsit_sfifo_1clk)",
   "function": "Queue of the attributes of accepted requests.",
   "source": "Section 4.1"
  },
  {
   "key": "AD",
   "label": [
    "Beat address",
    "(function)"
   ],
   "width": 140,
   "row": 0,
   "col": 1,
   "row_name": "Beat address (function)",
   "function": "Holds the low address of the current wide beat and computes the next one with the wrap mask.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "CN",
   "label": [
    "Beat counter",
    "(function)"
   ],
   "width": 140,
   "row": 1,
   "col": 0,
   "row_name": "Beat counter (function)",
   "function": "Counts the wide beats and marks the last one.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "SR",
   "label": [
    "Slot range",
    "(function)"
   ],
   "width": 120,
   "row": 1,
   "col": 1,
   "row_name": "Slot range (function)",
   "function": "Gives the first and the last slot of the current beat.",
   "source": "Section 4.1",
   "block_type": "function"
  }
 ],
 "connectors": [
  {
   "id": "HEAD",
   "src": "FI",
   "src_side": "R",
   "dst": "AD",
   "dst_side": "L"
  },
  {
   "id": "HLEN",
   "src": "FI",
   "src_side": "B",
   "dst": "CN",
   "dst_side": "T"
  },
  {
   "id": "ADR",
   "src": "AD",
   "src_side": "B",
   "dst": "SR",
   "dst_side": "T"
  }
 ],
 "externals": [
  {
   "id": "ATT",
   "block": "FI",
   "side": "L",
   "dir": "in",
   "pos": 0,
   "text": [
    "ATT",
    "attributes"
   ]
  },
  {
   "id": "LAST",
   "block": "CN",
   "side": "L",
   "dir": "out",
   "pos": 0,
   "text": [
    "LAST",
    "last beat"
   ]
  },
  {
   "id": "SLOT",
   "block": "SR",
   "side": "R",
   "dir": "out",
   "pos": 0,
   "text": [
    "SLOT",
    "slots"
   ]
  }
 ],
 "nets": [],
 "interfaces": [
  {
   "id": "HEAD",
   "name": "Oldest entry",
   "category": "custom",
   "active": "u_attr_fifo -> Beat address",
   "signals": "w_ent_addr, w_ent_size, w_ent_burst, w_ent_len"
  },
  {
   "id": "HLEN",
   "name": "Length of the oldest entry",
   "category": "custom",
   "active": "u_attr_fifo -> Beat counter",
   "signals": "w_ent_len, w_ent_pop"
  },
  {
   "id": "ADR",
   "name": "Low address of the beat",
   "category": "custom",
   "active": "Beat address -> Slot range",
   "signals": "w_beat_addr, w_ent_size"
  },
  {
   "id": "ATT",
   "name": "Attributes of an accepted request",
   "category": "custom",
   "active": "parent -> u_beat",
   "signals": "i_push, i_push_addr, i_push_len, i_push_size, i_push_burst"
  },
  {
   "id": "LAST",
   "name": "Beat position",
   "category": "custom",
   "active": "u_beat -> parent",
   "signals": "o_beat_last, o_ent_valid; from the parent: i_beat_nxt"
  },
  {
   "id": "SLOT",
   "name": "Slot range",
   "category": "custom",
   "active": "u_beat -> parent",
   "signals": "o_slot_first, o_slot_last"
  }
 ],
 "legend_note": "Solid block: module instance. Dashed block: function written in the RTL of the framed module.",
 "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-1. Block diagram of `m_vlsit_dns_beat_addr`. Dashed blocks are functions written in this module, solid blocks are instances. Source: `figures/m05_block_diagram.drawio` (draw.io, VLSIT library, generated by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| i_clk_axi | input | 1 | clock | CLK-AXI | Not applicable | Clock | Parent i_clk_axi |
| i_rst_n_axi | input | 1 | reset | CLK-AXI | Not applicable | Reset, active low | Parent i_rst_n_axi |
| i_push | input | 1 | pulse (1 cycle) | CLK-AXI | Driven by the parent | Store one request | Parent |
| i_push_addr | input | log2(S/8) | data (valid with i_push) | CLK-AXI | Driven by the parent | Low address bits | Parent |
| i_push_len | input | PARA_AXI_LEN_W | data (valid with i_push) | CLK-AXI | Driven by the parent | AxLEN | Parent |
| i_push_size | input | 3 | data (valid with i_push) | CLK-AXI | Driven by the parent | AxSIZE | Parent |
| i_push_burst | input | 2 | data (valid with i_push) | CLK-AXI | Driven by the parent | AxBURST | Parent |
| o_ent_valid | output | 1 | level | CLK-AXI | 0 | A beat is described by the outputs | Parent |
| o_ent_more | output | 1 | level | CLK-AXI | No reset | Another beat follows, in this request or in a later one | Parent |
| i_beat_nxt | input | 1 | pulse (1 cycle) | CLK-AXI | Driven by the parent | The beat was used | Parent |
| o_slot_first | output | log2(R) | data (valid with o_ent_valid) | CLK-AXI | No reset | First slot | Parent |
| o_slot_last | output | log2(R) | data (valid with o_ent_valid) | CLK-AXI | No reset | Last slot | Parent |
| o_beat_last | output | 1 | data (valid with o_ent_valid) | CLK-AXI | No reset | Last beat of the request | Parent |

### 5.2 Interface groups and protocol

- **Push.** The parent counts the transactions and never pushes into a full queue.
- **Beat.** The outputs are valid while o_ent_valid is 1. i_beat_nxt is allowed only then.
- In the waveforms the group `entry` shows the head of the queue.

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| PARA_AXI_S_DATA_W | 128 | TOP section 8 | Slot count and data widths |
| PARA_AXI_M_DATA_W | 32 | TOP section 8 | Slot width |
| PARA_AXI_LEN_W | 8 | 8 (AXI4), 4 (AXI3) | AxLEN width; also sets LMAX |
| PARA_DEPTH | 4 | Power of 2, 2 or more | Entries of the queue |

## 7. FSMs

None: this module has a queue, an address register and a counter.

## 8. Waveforms

The waveforms come from the cycle model (`verification/models/gen_module_waveforms.py`), with S 128 and M 32.

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| MWF-01 | MFN-02, MFN-03 | Success: INCR, unaligned start | Entry, beat address, slots | ![MWF-01](figures/dns_m05_incr.svg) |
| MWF-02 | MFN-02, MFN-03 | Corner: narrow WRAP with a wait cycle | Entry, beat address, slots | ![MWF-02](figures/dns_m05_wrap.svg) |
| MWF-03 | MFN-01, MFN-02, MFN-03 | Success: FIXED; the entry leaves after the last beat | Entry, beat address, slots | ![MWF-03](figures/dns_m05_fixed.svg) |

![MWF-01](figures/dns_m05_incr.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p....."},
  {"name": "cycle", "wave": "======", "data": ["0", "1", "2", "3", "4", "5"]},
  ["entry",
    {"name": "o_ent_valid", "wave": "1..0.."},
    {"name": "w_ent_addr", "wave": "=..x..", "data": ["6"]},
    {"name": "w_ent_size", "wave": "=..x..", "data": ["4"]},
    {"name": "w_ent_burst", "wave": "=..x..", "data": ["INCR"]}
  ],
  ["beat",
    {"name": "i_beat_nxt", "wave": "1..0.."},
    {"name": "w_beat_addr", "wave": "==.x..", "data": ["6", "0"]},
    {"name": "reg_beat_cnt", "wave": "===x..", "data": ["0", "1", "2"]},
    {"name": "o_slot_first", "wave": "==.x..", "data": ["1", "0"]},
    {"name": "o_slot_last", "wave": "=..x..", "data": ["3"]},
    {"name": "o_beat_last", "wave": "0.10.."}
  ]
 ],
 "head": {"text": "MWF-01 INCR, 16-byte beats from offset 6"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-02](figures/dns_m05_wrap.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p......."},
  {"name": "cycle", "wave": "========", "data": ["0", "1", "2", "3", "4", "5", "6", "7"]},
  ["entry",
    {"name": "o_ent_valid", "wave": "1....0.."},
    {"name": "w_ent_addr", "wave": "=....x..", "data": ["8"]},
    {"name": "w_ent_size", "wave": "=....x..", "data": ["3"]},
    {"name": "w_ent_burst", "wave": "=....x..", "data": ["WRAP"]}
  ],
  ["beat",
    {"name": "i_beat_nxt", "wave": "101..0.."},
    {"name": "w_beat_addr", "wave": "==.==x..", "data": ["8", "0", "8", "0"]},
    {"name": "reg_beat_cnt", "wave": "==.==x..", "data": ["0", "1", "2", "3"]},
    {"name": "o_slot_first", "wave": "==.==x..", "data": ["2", "0", "2", "0"]},
    {"name": "o_slot_last", "wave": "==.==x..", "data": ["3", "1", "3", "1"]},
    {"name": "o_beat_last", "wave": "0...10.."}
  ]
 ],
 "head": {"text": "MWF-02 Narrow WRAP, 4 beats of 8 bytes from offset 8, one wait cycle"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-03](figures/dns_m05_fixed.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p....."},
  {"name": "cycle", "wave": "======", "data": ["0", "1", "2", "3", "4", "5"]},
  ["entry",
    {"name": "o_ent_valid", "wave": "1..0.."},
    {"name": "w_ent_addr", "wave": "=..x..", "data": ["C"]},
    {"name": "w_ent_size", "wave": "=..x..", "data": ["3"]},
    {"name": "w_ent_burst", "wave": "=..x..", "data": ["FIXED"]}
  ],
  ["beat",
    {"name": "i_beat_nxt", "wave": "1..0.."},
    {"name": "w_beat_addr", "wave": "=..x..", "data": ["C"]},
    {"name": "reg_beat_cnt", "wave": "===x..", "data": ["0", "1", "2"]},
    {"name": "o_slot_first", "wave": "=..x..", "data": ["3"]},
    {"name": "o_slot_last", "wave": "=..x..", "data": ["3"]},
    {"name": "o_beat_last", "wave": "0.10.."}
  ]
 ],
 "head": {"text": "MWF-03 FIXED, 3 beats of 8 bytes at offset 0xC"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

## 9. Registers used

None. The IP has no software-visible register.

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-AXI | 1 GHz | Fewer than 10 levels | 7: 7-bit increment, wrap mask and slot decode in the parent (DP-006) | Within the target |

Area and power estimate: about 85 flops in the default configuration, 68 of them in the queue.

## 11. Reset, errors and corner cases

- **Reset.** Queue empty, counter 0. The address register is not reset; it is used only when the counter is not 0.
- **Error case.** The module detects no error; a request that violates REF-001 gives slots that are not specified.
- **Last beat and push in one cycle.** The queue accepts both.
- **S-side size equal to one slot.** First and last slot are equal.

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-02 | Formal, SVA-003 | Slots equal the reference address of REF-001 A3.4.2 |
| MFN-03 | Simulation, COV-001 | Every size, burst type and start slot |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| None | No open item of this module; see TOP section 20 | Not applicable | Closed |
