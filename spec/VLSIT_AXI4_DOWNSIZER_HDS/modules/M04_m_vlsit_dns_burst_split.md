---
module: "m_vlsit_dns_burst_split"
top_specification: "../VLSIT_AXI4_DOWNSIZER_HDS.md"
revision: "0.4"
---

# M04. m_vlsit_dns_burst_split module specification

The TOP specification is [VLSIT_AXI4_DOWNSIZER_HDS.md](../VLSIT_AXI4_DOWNSIZER_HDS.md). It defines the requirements, the conversion rules and the terms slot, segment and lane. This file adds what this module needs.

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_vlsit_dns_burst_split` |
| Parent and instance names | m_vlsit_dns_wr_lane / u_split; m_vlsit_dns_rd_path / u_split |
| Purpose | Turns one request into its M-side bursts, one burst for each cycle |
| TOP requirements implemented | REQ-FUNC-002 to REQ-FUNC-011, REQ-RTL-004 |
| Clock and reset domains | CLK-AXI (i_clk_axi), RST-AXI (i_rst_n_axi) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | Conversion of INCR, WRAP and FIXED | AxSIZE above `lm` | REQ-FUNC-004 to REQ-FUNC-007 |
| MF-02 | Pass-through | AxSIZE up to `lm` | REQ-FUNC-003 |
| MF-03 | Split at LMAX | 256 or 16 beats, from PARA_AXI_LEN_W | REQ-FUNC-008 |
| MF-04 | Lock rule | Always | REQ-FUNC-011 |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | Decode a request | i_req_valid and o_req_ready | Decode stage valid | 1 | REQ-FUNC-002, REQ-FUNC-011 |
| MFN-02 | Load the segments | Decode stage valid and loop free | First burst offered | 1 | REQ-FUNC-004 to REQ-FUNC-007 |
| MFN-03 | Issue the bursts | o_bst_valid and i_bst_ready | Next burst in the next cycle | 1 | REQ-FUNC-008, REQ-FUNC-009 |
| MFN-04 | Mark the last burst | Last burst offered | o_bst_last is 1 | 0 | REQ-FUNC-018 |

## 4. Architecture

### 4.1 Function blocks and child instances

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| Decode | function | Computes conv, rs, span and off of TOP section 10.2 and the output lock, and stores them | Valid flag, request, span, off, conv, short WRAP | Request | Segment load |
| Segment load | function | Builds the start and the length minus 1 of both segments with XOR and a decrement; loads when the loop is free | None | Decode | Splitter FSM, Chunk loop |
| Splitter FSM | function | States of section 7 and the repeat counter for FIXED | 2-bit state, repeat counter | Segment load, Chunk loop | Chunk loop |
| Chunk loop | function | Holds the address, the beats left and the second segment. Steps the upper bits by LMAX. Reloads the first segment for a FIXED repeat | Address, beats left, second segment, attributes | Segment load, Splitter FSM | Burst |

### 4.2 Block diagram

![Block diagram of m_vlsit_dns_burst_split](figures/m04_block_diagram.svg)

```json
{
 "page_name": "BLOCK_DIAGRAM",
 "out_name": "m04_block_diagram.drawio",
 "table_suffix": "M_VLSIT_DNS_BURST_SPLIT",
 "layout": {
  "gap_h": 150,
  "gap_v": 110,
  "margin": 40,
  "block_h": 60
 },
 "top": {
  "frame_label": [
   "u_split",
   "(m_vlsit_dns_burst_split)"
  ],
  "block_label": [
   "u_split",
   "(m_vlsit_dns_burst_split)"
  ],
  "block_row": [
   "u_split (m_vlsit_dns_burst_split)",
   "Burst splitter.",
   "Section 1"
  ]
 },
 "frame_row": [
  "u_split (m_vlsit_dns_burst_split) frame",
  "Burst splitter.",
  "Section 1"
 ],
 "frame_interfaces": [
  "REQ",
  "BST"
 ],
 "blocks": [
  {
   "key": "DE",
   "label": [
    "Decode",
    "(function)"
   ],
   "width": 120,
   "row": 0,
   "col": 0,
   "row_name": "Decode (function)",
   "function": "Finds the kind of the request, the number of narrow beats, the position of the start inside the burst, and the lock rule. Results are stored in the decode stage.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "SG",
   "label": [
    "Segment load",
    "(function)"
   ],
   "width": 140,
   "row": 0,
   "col": 1,
   "row_name": "Segment load (function)",
   "function": "Builds the first and the second segment without a subtraction and loads them when the loop is free.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "FS",
   "label": [
    "Splitter FSM",
    "(function)"
   ],
   "width": 140,
   "row": 1,
   "col": 1,
   "row_name": "Splitter FSM (function)",
   "function": "Steps through the segments and the repeats of a FIXED burst.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "CH",
   "label": [
    "Chunk loop",
    "(function)"
   ],
   "width": 120,
   "row": 0,
   "col": 2,
   "row_name": "Chunk loop (function)",
   "function": "Cuts a segment into bursts of the largest legal length and steps the address.",
   "source": "Section 4.1",
   "block_type": "function"
  }
 ],
 "connectors": [
  {
   "id": "DEC",
   "src": "DE",
   "src_side": "R",
   "dst": "SG",
   "dst_side": "L"
  },
  {
   "id": "LD",
   "src": "SG",
   "src_side": "B",
   "dst": "FS",
   "dst_side": "T"
  },
  {
   "id": "SEG",
   "src": "SG",
   "src_side": "R",
   "dst": "CH",
   "dst_side": "L"
  },
  {
   "id": "STEP",
   "src": "FS",
   "src_side": "R",
   "dst": "CH",
   "dst_side": "B"
  }
 ],
 "externals": [
  {
   "id": "REQ",
   "block": "DE",
   "side": "L",
   "dir": "in",
   "pos": 0,
   "text": [
    "REQ",
    "request"
   ]
  },
  {
   "id": "BST",
   "block": "CH",
   "side": "R",
   "dir": "out",
   "pos": 0,
   "text": [
    "BST",
    "burst"
   ]
  }
 ],
 "nets": [],
 "interfaces": [
  {
   "id": "DEC",
   "name": "Decoded request",
   "category": "custom",
   "active": "Decode -> Segment load",
   "signals": "reg_dec_valid, reg_dec_span, reg_dec_off, reg_dec_lock, reg_dec fields"
  },
  {
   "id": "LD",
   "name": "Load of a new request",
   "category": "custom",
   "active": "Segment load -> Splitter FSM",
   "signals": "w_load, w_two_seg, reg_rep_cnt"
  },
  {
   "id": "SEG",
   "name": "Segment address and length",
   "category": "custom",
   "active": "Segment load -> Chunk loop",
   "signals": "w_load_rem, w_wrap_rem, w_wrap_addr, reg_dec_addr"
  },
  {
   "id": "STEP",
   "name": "Next segment or repeat",
   "category": "custom",
   "active": "Splitter FSM -> Chunk loop",
   "signals": "reg_fsm_split_current_state, w_two_seg, w_reload; back: w_chunk_last"
  },
  {
   "id": "REQ",
   "name": "Request",
   "category": "custom",
   "active": "parent -> u_split",
   "signals": "i_req_valid, o_req_ready, request fields"
  },
  {
   "id": "BST",
   "name": "M-side burst",
   "category": "custom",
   "active": "u_split -> parent",
   "signals": "o_bst_valid, i_bst_ready, burst fields, o_bst_last"
  }
 ],
 "legend_note": "Solid block: module instance. Dashed block: function written in the RTL of the framed module.",
 "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-1. Block diagram of `m_vlsit_dns_burst_split`. Dashed blocks are functions written in this module, solid blocks are instances. Source: `figures/m04_block_diagram.drawio` (draw.io, VLSIT library, generated by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| i_clk_axi | input | 1 | clock | CLK-AXI | Not applicable | Clock | Parent i_clk_axi |
| i_rst_n_axi | input | 1 | reset | CLK-AXI | Not applicable | Reset, active low | Parent i_rst_n_axi |
| i_req_valid | input | 1 | level | CLK-AXI | Driven by the parent | Request offered | Parent |
| o_req_ready | output | 1 | level | CLK-AXI | 0 | Decode stage empty, or its request is loaded in this cycle | Parent |
| i_req_addr | input | PARA_AXI_ADDR_W | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxADDR | Request stage |
| i_req_len | input | PARA_AXI_LEN_W | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxLEN | Request stage |
| i_req_size | input | 3 | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxSIZE | Request stage |
| i_req_burst | input | 2 | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxBURST | Request stage |
| i_req_lock | input | PARA_AXI_LOCK_W | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxLOCK | Request stage |
| i_req_side | input | PARA_SIDE_W | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | ID, CACHE, PROT, QOS and REGION, not interpreted | Request stage |
| o_bst_valid | output | 1 | level | CLK-AXI | 0 | Burst offered | Parent |
| i_bst_ready | input | 1 | level | CLK-AXI | Driven by the parent | Burst taken | Parent |
| o_bst_addr | output | PARA_AXI_ADDR_W | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxADDR | Parent |
| o_bst_len | output | PARA_AXI_LEN_W | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxLEN | Parent |
| o_bst_size | output | 3 | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxSIZE | Parent |
| o_bst_burst | output | 2 | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxBURST | Parent |
| o_bst_lock | output | PARA_AXI_LOCK_W | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxLOCK | Parent |
| o_bst_side | output | PARA_SIDE_W | data (valid with o_bst_valid) | CLK-AXI | No reset | Unchanged attributes | Parent |
| o_bst_last | output | 1 | data (valid with o_bst_valid) | CLK-AXI | No reset | Last burst of the request | Parent |

### 5.2 Interface groups and protocol

- **Request.** Valid and ready; o_req_ready does not depend on i_req_valid.
- **Burst.** Valid and ready; payload stable until taken. o_bst_valid does not depend on i_bst_ready. o_req_ready depends on i_bst_ready, so that requests follow without a gap.

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| PARA_AXI_S_DATA_W | 128 | TOP section 8 | Slot count and data widths |
| PARA_AXI_M_DATA_W | 32 | TOP section 8 | Slot width |
| PARA_AXI_ADDR_W | 32 | 12 to 64 | Address width |
| PARA_AXI_LEN_W | 8 | 8 (AXI4), 4 (AXI3) | AxLEN width; also sets LMAX |
| PARA_AXI_LOCK_W | 1 | 1 (AXI4), 2 (AXI3) | AxLOCK width |
| PARA_SIDE_W | 19 | 1 or more | Width of the attributes that are not interpreted |

## 7. FSMs

Purpose: steps through the segments of the request in the loop stage. TOP section 10.1 has the same FSM with the conditions explained.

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

*Figure 7-1. FSM of the burst splitter. Source: `figures/dns_burst_split_fsm.drawio` (draw.io, VLSIT library, generated by `vlsit_fsm_diagram.py`).*

| State | Function | Outputs | Exits |
|---|---|---|---|
| ENUM_ST_IDLE | No burst | o_bst_valid 0 | To ENUM_ST_SEG0 when a request is loaded |
| ENUM_ST_SEG0 | First segment, or repeats of a FIXED request | o_bst_valid 1 | To ENUM_ST_SEG1 when a second segment exists; to ENUM_ST_IDLE when nothing follows; stays when the next request is loaded |
| ENUM_ST_SEG1 | Second WRAP segment | o_bst_valid 1 | To ENUM_ST_SEG0 when the next request is loaded, else to ENUM_ST_IDLE |

| Source | Destination | Event | Condition |
|---|---|---|---|
| ENUM_ST_IDLE | ENUM_ST_IDLE | no request | `!w_load` |
| ENUM_ST_IDLE | ENUM_ST_SEG0 | request loaded | `w_load` |
| ENUM_ST_SEG0 | ENUM_ST_SEG0 | segment continues or next request loaded | `!w_seg_done or (!w_two_seg and w_load)` |
| ENUM_ST_SEG0 | ENUM_ST_SEG1 | second segment | `w_seg_done and w_two_seg` |
| ENUM_ST_SEG0 | ENUM_ST_IDLE | request finished | `w_seg_done and !w_two_seg and !w_load` |
| ENUM_ST_SEG1 | ENUM_ST_SEG1 | segment continues | `!w_seg_done` |
| ENUM_ST_SEG1 | ENUM_ST_IDLE | last segment finished | `w_seg_done and !w_load` |
| ENUM_ST_SEG1 | ENUM_ST_SEG0 | finished and next loaded | `w_seg_done and w_load` |

## 8. Waveforms

The waveforms come from the cycle model (`verification/models/gen_module_waveforms.py`), with S 128 and M 32.

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| MWF-01 | MFN-01, MFN-02, MFN-03, MFN-04 | Success: INCR and long WRAP back to back | Request, state, burst | ![MWF-01](figures/dns_m04_incr_wrap.svg) |
| MWF-02 | MFN-03 | Corner: FIXED repeats with a stall | Request, state, burst | ![MWF-02](figures/dns_m04_fixed_stall.svg) |
| MWF-03 | MFN-01 | Success and corner: lock kept, cleared, passed | Request, state, burst | ![MWF-03](figures/dns_m04_lock_pass.svg) |
| MWF-04 | MFN-03, MFN-04 | Corner: split at 16 beats in AXI3 | Request, state, burst | ![MWF-04](figures/dns_m04_axi3_chunk.svg) |

![MWF-01](figures/dns_m04_incr_wrap.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p........"},
  {"name": "cycle", "wave": "=========", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8"]},
  ["request in",
    {"name": "i_req_valid", "wave": "1.0......"},
    {"name": "o_req_ready", "wave": "1........"},
    {"name": "i_req_addr", "wave": "==x......", "data": ["1000", "1060"]},
    {"name": "i_req_len", "wave": "==x......", "data": ["1", "7"]},
    {"name": "i_req_size", "wave": "=.x......", "data": ["4"]},
    {"name": "i_req_burst", "wave": "==x......", "data": ["INCR", "WRAP"]},
    {"name": "i_req_lock", "wave": "=.x......", "data": ["0"]}
  ],
  ["state",
    {"name": "reg_dec_valid", "wave": "01.0....."},
    {"name": "reg_fsm_split_current_state", "wave": "=.=.==...", "data": ["IDLE", "SEG0", "SEG1", "IDLE"]}
  ],
  ["burst out",
    {"name": "o_bst_valid", "wave": "0.1..0..."},
    {"name": "i_bst_ready", "wave": "1........"},
    {"name": "o_bst_addr", "wave": "x.===x...", "data": ["1000", "1060", "1000"]},
    {"name": "o_bst_len", "wave": "x.=.=x...", "data": ["7", "23"]},
    {"name": "o_bst_burst", "wave": "x.=..x...", "data": ["INCR"]},
    {"name": "o_bst_lock", "wave": "x.=..x...", "data": ["0"]},
    {"name": "o_bst_last", "wave": "0.1010..."}
  ]
 ],
 "head": {"text": "MWF-01 INCR of 8 beats, then WRAP of 8 beats at 0x1060 (two segments), back to back"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-02](figures/dns_m04_fixed_stall.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p.........."},
  {"name": "cycle", "wave": "===========", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"]},
  ["request in",
    {"name": "i_req_valid", "wave": "10........."},
    {"name": "o_req_ready", "wave": "1.........."},
    {"name": "i_req_addr", "wave": "=x.........", "data": ["1004"]},
    {"name": "i_req_len", "wave": "=x.........", "data": ["2"]},
    {"name": "i_req_size", "wave": "=x.........", "data": ["4"]},
    {"name": "i_req_burst", "wave": "=x.........", "data": ["FIXED"]},
    {"name": "i_req_lock", "wave": "=x.........", "data": ["0"]}
  ],
  ["state",
    {"name": "reg_dec_valid", "wave": "010........"},
    {"name": "reg_fsm_split_current_state", "wave": "=.=....=...", "data": ["IDLE", "SEG0", "IDLE"]}
  ],
  ["burst out",
    {"name": "o_bst_valid", "wave": "0.1....0..."},
    {"name": "i_bst_ready", "wave": "1..0.1....."},
    {"name": "o_bst_addr", "wave": "x.=....x...", "data": ["1004"]},
    {"name": "o_bst_len", "wave": "x.=....x...", "data": ["2"]},
    {"name": "o_bst_burst", "wave": "x.=....x...", "data": ["INCR"]},
    {"name": "o_bst_lock", "wave": "x.=....x...", "data": ["0"]},
    {"name": "o_bst_last", "wave": "0.....10..."}
  ]
 ],
 "head": {"text": "MWF-02 FIXED of 3 beats at 0x1004; the receiver stalls in cycles 3 and 4"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-03](figures/dns_m04_lock_pass.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p........"},
  {"name": "cycle", "wave": "=========", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8"]},
  ["request in",
    {"name": "i_req_valid", "wave": "1..0....."},
    {"name": "o_req_ready", "wave": "1........"},
    {"name": "i_req_addr", "wave": "===x.....", "data": ["1000", "1080", "1004"]},
    {"name": "i_req_len", "wave": "===x.....", "data": ["0", "7", "0"]},
    {"name": "i_req_size", "wave": "=.=x.....", "data": ["4", "2"]},
    {"name": "i_req_burst", "wave": "=..x.....", "data": ["INCR"]},
    {"name": "i_req_lock", "wave": "=..x.....", "data": ["1"]}
  ],
  ["state",
    {"name": "reg_dec_valid", "wave": "01..0...."},
    {"name": "reg_fsm_split_current_state", "wave": "=.=..=...", "data": ["IDLE", "SEG0", "IDLE"]}
  ],
  ["burst out",
    {"name": "o_bst_valid", "wave": "0.1..0..."},
    {"name": "i_bst_ready", "wave": "1........"},
    {"name": "o_bst_addr", "wave": "x.===x...", "data": ["1000", "1080", "1004"]},
    {"name": "o_bst_len", "wave": "x.===x...", "data": ["3", "31", "0"]},
    {"name": "o_bst_burst", "wave": "x.=..x...", "data": ["INCR"]},
    {"name": "o_bst_lock", "wave": "x.===x...", "data": ["1", "0", "1"]},
    {"name": "o_bst_last", "wave": "0.1..0..."}
  ]
 ],
 "head": {"text": "MWF-03 Lock kept (4 beats), lock cleared (32 beats), pass-through with lock"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-04](figures/dns_m04_axi3_chunk.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p......."},
  {"name": "cycle", "wave": "========", "data": ["0", "1", "2", "3", "4", "5", "6", "7"]},
  ["request in",
    {"name": "i_req_valid", "wave": "10......"},
    {"name": "o_req_ready", "wave": "1......."},
    {"name": "i_req_addr", "wave": "=x......", "data": ["1000"]},
    {"name": "i_req_len", "wave": "=x......", "data": ["10"]},
    {"name": "i_req_size", "wave": "=x......", "data": ["4"]},
    {"name": "i_req_burst", "wave": "=x......", "data": ["INCR"]},
    {"name": "i_req_lock", "wave": "=x......", "data": ["0"]}
  ],
  ["state",
    {"name": "reg_dec_valid", "wave": "010....."},
    {"name": "reg_fsm_split_current_state", "wave": "=.=..=..", "data": ["IDLE", "SEG0", "IDLE"]}
  ],
  ["burst out",
    {"name": "o_bst_valid", "wave": "0.1..0.."},
    {"name": "i_bst_ready", "wave": "1......."},
    {"name": "o_bst_addr", "wave": "x.===x..", "data": ["1000", "1040", "1080"]},
    {"name": "o_bst_len", "wave": "x.=.=x..", "data": ["15", "11"]},
    {"name": "o_bst_burst", "wave": "x.=..x..", "data": ["INCR"]},
    {"name": "o_bst_lock", "wave": "x.=..x..", "data": ["0"]},
    {"name": "o_bst_last", "wave": "0...10.."}
  ]
 ],
 "head": {"text": "MWF-04 AXI3: INCR of 11 beats of 16 bytes, 44 beats in bursts of 16, 16 and 12"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

## 9. Registers used

None. The IP has no software-visible register.

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-AXI | 1 GHz | Fewer than 10 levels | 7: last-burst test, 8-bit step and select in the chunk loop (DP-004) | Within the target |

Area and power estimate: about 185 flops in the default configuration. The address bits above 11 never change after the load.

## 11. Reset, errors and corner cases

- **Reset.** Decode valid flag 0, state ENUM_ST_IDLE.
- **Error case.** The module detects no error. A reserved AxBURST is handled as INCR, which is not a specified behavior (REQ-ERR-004).
- **WRAP that starts at the container.** off is 0, so there is no second segment.
- **FIXED, wide ratio, AXI3.** One beat can need up to 128 M-side beats; each repeat is then cut into bursts of 16.
- **Largest number of bursts.** 128, for an AXI3 request of 16 beats of 128 bytes with M = 8: 2048 M-side beats in bursts of 16.

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-01 to MFN-04 | Simulation against the model, TEST-020 | Same list of bursts for every size, length, burst type and start word |
| Handshake | Formal, SVA-010 | Payload stable until taken |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| None | No open item of this module; see TOP section 20 | Not applicable | Closed |
