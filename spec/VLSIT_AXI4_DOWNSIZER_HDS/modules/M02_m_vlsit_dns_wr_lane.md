---
module: "m_vlsit_dns_wr_lane"
top_specification: "../VLSIT_AXI4_DOWNSIZER_HDS.md"
revision: "0.3"
---

# M02. m_vlsit_dns_wr_lane module specification

The TOP specification is [VLSIT_AXI4_DOWNSIZER_HDS.md](../VLSIT_AXI4_DOWNSIZER_HDS.md). It defines the requirements, the conversion rules and the terms slot, segment and lane. This file adds what this module needs.

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_vlsit_dns_wr_lane` |
| Parent and instance names | m_vlsit_dns_wr_path / gen_lane[n].u_lane |
| Purpose | Holds the state of the write transactions of one ID |
| TOP requirements implemented | REQ-FUNC-013, REQ-FUNC-015, REQ-FUNC-018, REQ-FUNC-020, REQ-FUNC-021, REQ-ERR-001, REQ-PARAM-004 |
| Clock and reset domains | CLK-AXI (i_clk_axi), RST-AXI (i_rst_n_axi) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | Several transactions of one ID | PARA_AXI_WR_OUTSTANDING_DEPTH | REQ-FUNC-021 |
| MF-02 | Several M-side bursts that wait for a response | PARA_AXI_WR_BURST_DEPTH | REQ-PARAM-004 |
| MF-03 | Response merge | Always | REQ-ERR-001 |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | Accept a request | i_req_valid and o_req_ready | Count rises, ID stored, attributes queued | 1 | REQ-FUNC-021 |
| MFN-02 | Queue length and last flag of a burst | Burst offered for the first time and both queues not full | The W beats of the burst may start in the next cycle | 1 | REQ-FUNC-015 |
| MFN-03 | Count the beats of a burst | i_beat_fire | o_beat_last on the last beat | 0 | REQ-FUNC-013 |
| MFN-04 | Merge responses | i_resp_valid | o_resp_last and the merged code with the last burst | 0 | REQ-FUNC-018, REQ-ERR-001 |

## 4. Architecture

### 4.1 Function blocks and child instances

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| Lane control | function | Counts transactions: up at accept, down at the last response, no change when both happen. Stores the ID at accept. Ready when the count is below the depth and the splitter can take a request | Count, ID, zero and full flags | Request | u_split, u_beat, parent |
| Push control | function | Writes the length and the last flag once for each burst. A flag remembers that the burst is already written while AWREADY is 0. The write waits for i_bst_open | Pushed flag | u_split, queue levels | u_len_fifo, u_resp_fifo, parent |
| Beat counter | function | Beats left in the current burst. When it is 0 the head of the length queue gives the value and is removed with the first beat | Beats left, AxLEN width + 1 | u_len_fifo, i_beat_fire | o_beat_ok, o_beat_last |
| Response merge | function | Merges each response into a register. At the last response it gives the merged code and sets the register to EXOKAY | 2 bits | Response, u_resp_fifo | o_resp_last, o_resp_code |
| u_split | instance (`m_vlsit_dns_burst_split`) | Makes the bursts | See M04 | Lane control | Push control |
| u_beat | instance (`m_vlsit_dns_beat_addr`) | Gives the slots | See M05 | Lane control | Parent |
| u_len_fifo | instance (`m_vlsit_sfifo_1clk`) | Burst lengths | TOP MEM-004 | Push control | Beat counter |
| u_resp_fifo | instance (`m_vlsit_sfifo_1clk`) | Last flags | TOP MEM-005 | Push control | Response merge |

### 4.2 Block diagram

![Block diagram of m_vlsit_dns_wr_lane](figures/m02_block_diagram.svg)

```json
{
 "page_name": "BLOCK_DIAGRAM",
 "out_name": "m02_block_diagram.drawio",
 "table_suffix": "M_VLSIT_DNS_WR_LANE",
 "layout": {
  "gap_h": 150,
  "gap_v": 110,
  "margin": 40,
  "block_h": 60
 },
 "top": {
  "frame_label": [
   "u_lane",
   "(m_vlsit_dns_wr_lane)"
  ],
  "block_label": [
   "u_lane",
   "(m_vlsit_dns_wr_lane)"
  ],
  "block_row": [
   "u_lane (m_vlsit_dns_wr_lane)",
   "State of one write ID.",
   "Section 1"
  ]
 },
 "frame_row": [
  "u_lane (m_vlsit_dns_wr_lane) frame",
  "State of one write ID.",
  "Section 1"
 ],
 "frame_interfaces": [
  "REQ",
  "BEAT",
  "BCNT",
  "BST",
  "RSP"
 ],
 "blocks": [
  {
   "key": "TC",
   "label": [
    "Lane control",
    "(function)"
   ],
   "width": 140,
   "row": 1,
   "col": 0,
   "row_name": "Lane control (function)",
   "function": "Counts the transactions of the lane and stores their ID. It accepts a request when the count is below the depth.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "SP",
   "label": [
    "u_split",
    "(m_vlsit_dns_burst_split)"
   ],
   "width": 280,
   "row": 1,
   "col": 1,
   "row_name": "u_split (m_vlsit_dns_burst_split)",
   "function": "Makes the bursts of the narrow side.",
   "source": "Section 4.1"
  },
  {
   "key": "PC",
   "label": [
    "Push control",
    "(function)"
   ],
   "width": 140,
   "row": 1,
   "col": 2,
   "row_name": "Push control (function)",
   "function": "Writes the length and the last flag of a burst once, when the burst is first offered.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "BA",
   "label": [
    "u_beat",
    "(m_vlsit_dns_beat_addr)"
   ],
   "width": 260,
   "row": 0,
   "col": 0,
   "row_name": "u_beat (m_vlsit_dns_beat_addr)",
   "function": "Gives the first and last slot of each wide beat from a queue of accepted requests.",
   "source": "Section 4.1"
  },
  {
   "key": "LF",
   "label": [
    "u_len_fifo",
    "(m_vlsit_sfifo_1clk)"
   ],
   "width": 220,
   "row": 0,
   "col": 2,
   "row_name": "u_len_fifo (m_vlsit_sfifo_1clk)",
   "function": "Queue of burst lengths.",
   "source": "Section 4.1"
  },
  {
   "key": "BC",
   "label": [
    "Beat counter",
    "(function)"
   ],
   "width": 140,
   "row": 0,
   "col": 1,
   "row_name": "Beat counter (function)",
   "function": "Counts the narrow beats of the current burst and marks the last one.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "RF",
   "label": [
    "u_resp_fifo",
    "(m_vlsit_sfifo_1clk)"
   ],
   "width": 220,
   "row": 2,
   "col": 2,
   "row_name": "u_resp_fifo (m_vlsit_sfifo_1clk)",
   "function": "Queue with one last flag for each burst that waits for its response.",
   "source": "Section 4.1"
  },
  {
   "key": "RM",
   "label": [
    "Response merge",
    "(function)"
   ],
   "width": 160,
   "row": 2,
   "col": 1,
   "row_name": "Response merge (function)",
   "function": "Merges the responses of one request and clears the merged value after the last.",
   "source": "Section 4.1",
   "block_type": "function"
  }
 ],
 "connectors": [
  {
   "id": "ACC",
   "src": "TC",
   "src_side": "R",
   "dst": "SP",
   "dst_side": "L"
  },
  {
   "id": "ATT",
   "src": "TC",
   "src_side": "T",
   "dst": "BA",
   "dst_side": "B"
  },
  {
   "id": "BPU",
   "src": "SP",
   "src_side": "R",
   "dst": "PC",
   "dst_side": "L"
  },
  {
   "id": "LPU",
   "src": "PC",
   "src_side": "T",
   "dst": "LF",
   "dst_side": "B"
  },
  {
   "id": "RPU",
   "src": "PC",
   "src_side": "B",
   "dst": "RF",
   "dst_side": "T"
  },
  {
   "id": "LEN",
   "src": "LF",
   "src_side": "L",
   "dst": "BC",
   "dst_side": "R"
  },
  {
   "id": "RLS",
   "src": "RF",
   "src_side": "L",
   "dst": "RM",
   "dst_side": "R"
  }
 ],
 "externals": [
  {
   "id": "REQ",
   "block": "TC",
   "side": "L",
   "dir": "in",
   "pos": 0,
   "text": [
    "REQ",
    "request"
   ]
  },
  {
   "id": "BEAT",
   "block": "BA",
   "side": "L",
   "dir": "out",
   "pos": 0,
   "text": [
    "BEAT",
    "slots"
   ]
  },
  {
   "id": "BCNT",
   "block": "BC",
   "side": "T",
   "dir": "out",
   "pos": 0,
   "text": [
    "BCNT",
    "beat count"
   ]
  },
  {
   "id": "BST",
   "block": "PC",
   "side": "R",
   "dir": "out",
   "pos": 0,
   "text": [
    "BST",
    "burst"
   ]
  },
  {
   "id": "RSP",
   "block": "RM",
   "side": "L",
   "dir": "in",
   "pos": 0,
   "text": [
    "RSP",
    "response"
   ]
  }
 ],
 "nets": [],
 "interfaces": [
  {
   "id": "ACC",
   "name": "Accepted request",
   "category": "custom",
   "active": "Lane control -> u_split",
   "signals": "w_req_fire, w_split_ready, i_req fields"
  },
  {
   "id": "ATT",
   "name": "Attributes of the accepted request",
   "category": "custom",
   "active": "Lane control -> u_beat",
   "signals": "w_req_fire, i_req_addr low bits, i_req_len, i_req_size, i_req_burst"
  },
  {
   "id": "BPU",
   "name": "Burst before the push rule",
   "category": "custom",
   "active": "u_split -> Push control",
   "signals": "w_split_valid, i_bst_ready, burst fields, w_split_last"
  },
  {
   "id": "LPU",
   "name": "Length push",
   "category": "custom",
   "active": "Push control -> u_len_fifo",
   "signals": "w_len_push, o_bst_len, w_len_full"
  },
  {
   "id": "RPU",
   "name": "Last-flag push",
   "category": "custom",
   "active": "Push control -> u_resp_fifo",
   "signals": "w_len_push, w_split_last, w_resp_full"
  },
  {
   "id": "LEN",
   "name": "Length of the next burst",
   "category": "custom",
   "active": "u_len_fifo -> Beat counter",
   "signals": "w_len_head, w_len_empty, w_len_cnt"
  },
  {
   "id": "RLS",
   "name": "Last flag of the oldest burst",
   "category": "custom",
   "active": "u_resp_fifo -> Response merge",
   "signals": "w_resp_head, w_resp_empty"
  },
  {
   "id": "REQ",
   "name": "Request",
   "category": "custom",
   "active": "u_wr_path -> lane",
   "signals": "i_req_valid, o_req_ready, request fields, o_lane_id, o_lane_busy"
  },
  {
   "id": "BEAT",
   "name": "Slots of the next wide beat",
   "category": "custom",
   "active": "lane -> u_wr_path",
   "signals": "o_ent_valid, o_ent_more, o_slot_first, o_slot_last, i_beat_nxt"
  },
  {
   "id": "BCNT",
   "name": "Beat count of the current burst",
   "category": "custom",
   "active": "lane -> u_wr_path",
   "signals": "o_beat_ok, o_beat_last, i_beat_fire"
  },
  {
   "id": "BST",
   "name": "M-side burst",
   "category": "custom",
   "active": "lane -> u_wr_path",
   "signals": "o_bst_valid, i_bst_ready, i_bst_open, i_bst_hidden, burst fields"
  },
  {
   "id": "RSP",
   "name": "Response",
   "category": "custom",
   "active": "u_wr_path -> lane",
   "signals": "i_resp_valid, i_resp_code, o_resp_last, o_resp_code"
  }
 ],
 "legend_note": "Solid block: module instance. Dashed block: function written in the RTL of the framed module.",
 "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-1. Block diagram of `m_vlsit_dns_wr_lane`. Dashed blocks are functions written in this module, solid blocks are instances. Source: `figures/m02_block_diagram.drawio` (draw.io, VLSIT library, generated by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| i_clk_axi | input | 1 | clock | CLK-AXI | Not applicable | Clock | Parent i_clk_axi |
| i_rst_n_axi | input | 1 | reset | CLK-AXI | Not applicable | Reset, active low | Parent i_rst_n_axi |
| i_req_valid | input | 1 | level | CLK-AXI | Driven by the parent | Request for this lane | AW stage |
| o_req_ready | output | 1 | level | CLK-AXI | 0 | The lane takes the request | AW stage |
| i_req_id | input | PARA_AXI_ID_W | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AWID | AW stage |
| i_req_addr | input | PARA_AXI_ADDR_W | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxADDR | Request stage |
| i_req_len | input | PARA_AXI_LEN_W | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxLEN | Request stage |
| i_req_size | input | 3 | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxSIZE | Request stage |
| i_req_burst | input | 2 | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxBURST | Request stage |
| i_req_lock | input | PARA_AXI_LOCK_W | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | AxLOCK | Request stage |
| i_req_side | input | PARA_SIDE_W | data (valid with i_req_valid) | CLK-AXI | Driven by the parent | ID, CACHE, PROT, QOS and REGION, not interpreted | Request stage |
| o_lane_busy | output | 1 | level | CLK-AXI | 0 | Count is not 0 | AW stage, W stages, B routing |
| o_lane_id | output | PARA_AXI_ID_W | data (valid with o_lane_busy) | CLK-AXI | No reset | ID of the lane | AW stage, W stages, B routing |
| o_ent_valid | output | 1 | level | CLK-AXI | 0 | S-side beats are still to be taken | W stages |
| o_ent_more | output | 1 | level | CLK-AXI | No reset | Another S-side beat follows the current one (DEC-016) | W stages |
| o_slot_first | output | log2(R) | data (valid with o_ent_valid) | CLK-AXI | No reset | First slot of the next S-side beat | W stages |
| o_slot_last | output | log2(R) | data (valid with o_ent_valid) | CLK-AXI | No reset | Last slot of the next S-side beat | W stages |
| i_beat_nxt | input | 1 | pulse (1 cycle) | CLK-AXI | Driven by the parent | The beat was loaded into the W stage | W stages |
| o_beat_ok | output | 1 | level | CLK-AXI | 0 | A burst is open for M-side beats | W stages |
| o_beat_last | output | 1 | level | CLK-AXI | 0 | The next M-side beat is the last of its burst | W stages |
| i_beat_fire | input | 1 | pulse (1 cycle) | CLK-AXI | Driven by the parent | An M-side beat went to the W slice | W stages |
| i_bst_open | input | 1 | level | CLK-AXI | Driven by the parent | Permission to offer a burst; given only while o_bst_pend is 1 | AW select |
| i_bst_hidden | input | 1 | level | CLK-AXI | Driven by the parent | The newest burst waits in the skid register of the AW slice, so its beats must wait (DEC-015) | AW select |
| o_bst_pend | output | 1 | level | CLK-AXI | No reset | A burst waits for the permission and both queues have room | AW select |
| o_bst_valid | output | 1 | level | CLK-AXI | 0 | Burst offered | AW select |
| i_bst_ready | input | 1 | level | CLK-AXI | Driven by the parent | Burst taken | AW select |
| o_bst_addr | output | PARA_AXI_ADDR_W | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxADDR | AW select |
| o_bst_len | output | PARA_AXI_LEN_W | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxLEN | AW select |
| o_bst_size | output | 3 | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxSIZE | AW select |
| o_bst_burst | output | 2 | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxBURST | AW select |
| o_bst_lock | output | PARA_AXI_LOCK_W | data (valid with o_bst_valid) | CLK-AXI | No reset | M-side AxLOCK | AW select |
| o_bst_side | output | PARA_SIDE_W | data (valid with o_bst_valid) | CLK-AXI | No reset | Unchanged attributes | AW select |
| i_resp_valid | input | 1 | pulse (1 cycle) | CLK-AXI | Driven by the parent | Response accepted for this lane | B routing |
| i_resp_code | input | 2 | data (valid with i_resp_valid) | CLK-AXI | Driven by the parent | BRESP | B routing |
| o_resp_last | output | 1 | level | CLK-AXI | 0 | The response is the last of its request | B routing |
| o_resp_code | output | 2 | data (valid with o_resp_last) | CLK-AXI | No reset | Merged BRESP | B routing |

### 5.2 Interface groups and protocol

- **Request.** Valid and ready. The parent offers a request only to the lane that it chose.
- **Slots.** `i_beat_nxt` moves to the next S-side beat at the clock edge.
- **Beats.** `i_beat_fire` is allowed only while `o_beat_ok` is 1.
- **Burst.** `o_bst_pend` asks for the permission, `i_bst_open` gives it. Then valid and ready; payload stable until taken.
- **Response.** The lane never refuses a response.

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| PARA_AXI_S_DATA_W | 128 | TOP section 8 | Slot count and data widths |
| PARA_AXI_M_DATA_W | 32 | TOP section 8 | Slot width |
| PARA_AXI_ADDR_W | 32 | 12 to 64 | Address width |
| PARA_AXI_ID_W | 4 | 1 to 32 | ID width |
| PARA_AXI_LEN_W | 8 | 8 (AXI4), 4 (AXI3) | AxLEN width; also sets LMAX |
| PARA_AXI_LOCK_W | 1 | 1 (AXI4), 2 (AXI3) | AxLOCK width |
| PARA_SIDE_W | 19 | 1 or more | Width of the attributes that are not interpreted: ID, CACHE, PROT, QOS, REGION |
| PARA_AXI_WR_OUTSTANDING_DEPTH | 4 | Power of 2, 2 or more | Attribute queue and count |
| PARA_AXI_WR_BURST_DEPTH | 8 | Power of 2, 2 or more | Length and response queue |

## 7. FSMs

None: this module has counters and flags only. The FSM of u_split is described in M04.

## 8. Waveforms

The waveforms come from the cycle model (`verification/models/gen_module_waveforms.py`), with S 128 and M 32.

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| MWF-01 | MFN-01, MFN-02, MFN-03 | Corner: AWREADY low, lengths queued early | Request, burst, beat counter, responses | ![MWF-01](figures/dns_m02_lane_track.svg) |
| MWF-02 | MFN-04 | Error: DECERR, then SLVERR | Response, merged register | ![MWF-02](figures/dns_m02_resp_priority.svg) |

![MWF-01](figures/dns_m02_lane_track.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p.........................."},
  {"name": "cycle", "wave": "===========================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24", "25", "26"]},
  ["request",
    {"name": "i_req_valid", "wave": "0.10......................."},
    {"name": "reg_txn_cnt", "wave": "=..=.................=.....", "data": ["0", "1", "0"]}
  ],
  ["burst out",
    {"name": "o_bst_valid", "wave": "0...1......0..............."},
    {"name": "i_bst_ready", "wave": "0.......1..0..............."},
    {"name": "w_len_push", "wave": "0...10...1.0..............."},
    {"name": "reg_pushed", "wave": "0....1...0................."}
  ],
  ["beats",
    {"name": "w_len_cnt", "wave": "=....==...=....=...........", "data": ["0", "1", "0", "1", "0"]},
    {"name": "reg_beat_rem", "wave": "=.....====.========........", "data": ["0", "3", "2", "1", "0", "3", "2", "1", "0", "3", "2", "1", "0"]},
    {"name": "i_beat_fire", "wave": "0....1...01.......0........"},
    {"name": "o_beat_last", "wave": "0.......10...10..10........"}
  ],
  ["response",
    {"name": "u_resp_fifo.o_count", "wave": "=....=....===....=...=.....", "data": ["0", "1", "2", "3", "2", "1", "0"]},
    {"name": "i_resp_valid", "wave": "0..........10...10..10....."},
    {"name": "o_resp_last", "wave": "0...................10....."}
  ]
 ],
 "head": {"text": "MWF-01 AW slice off: burst lengths are queued when AWVALID is first presented, even if AWREADY is low"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-02](figures/dns_m02_resp_priority.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p......................."},
  {"name": "cycle", "wave": "========================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23"]},
  ["response",
    {"name": "i_resp_valid", "wave": "0..........10..10......."},
    {"name": "i_resp_code", "wave": "x..........=x..=x.......", "data": ["DECERR", "SLVERR"]},
    {"name": "u_resp_fifo.o_count", "wave": "=....==.....=...=.......", "data": ["0", "1", "2", "1", "0"]},
    {"name": "reg_resp_merged", "wave": "=...........=...=.......", "data": ["EXOKAY", "DECERR", "EXOKAY"]},
    {"name": "o_resp_last", "wave": "0..............10......."},
    {"name": "o_resp_code", "wave": "x..............=x.......", "data": ["DECERR"]}
  ],
  ["lane",
    {"name": "reg_txn_cnt", "wave": "=..=............=.......", "data": ["0", "1", "0"]}
  ]
 ],
 "head": {"text": "MWF-02 Error: DECERR then SLVERR; the merged response is DECERR and the register is cleared"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

## 9. Registers used

None. The IP has no software-visible register.

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-AXI | 1 GHz | Fewer than 10 levels | 6: queue flags, push rule and burst valid | Within the target |

Area and power estimate: about 350 flops in the default configuration, with about 185 in u_split, 80 in u_beat and 85 in the queues and counters.

## 11. Reset, errors and corner cases

- **Reset.** Count 0, queues empty, pushed flag 0, merged register EXOKAY.
- **Accept and last response in one cycle.** The count does not change and the ID stays; a new ID cannot be accepted in that cycle, because the count is still not 0.
- **Queue full.** No new burst is offered. Bursts already offered are not withdrawn.
- **Response before the last W beat.** Not possible with a legal subordinate.

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-02 | Formal and simulation | Each burst is written exactly once |
| MFN-03 | Formal and simulation, SVA-004 | Beats of a burst equal length |
| MFN-04 | Simulation, SVA-007 | All 16 pairs of responses |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| None | No open item of this module; see TOP section 20 | Not applicable | Closed |
