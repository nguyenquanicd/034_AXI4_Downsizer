---
module: "m_vlsit_dns_wr_path"
top_specification: "../VLSIT_AXI4_DOWNSIZER_HDS.md"
revision: "0.3"
---

# M01. m_vlsit_dns_wr_path module specification

The TOP specification is [VLSIT_AXI4_DOWNSIZER_HDS.md](../VLSIT_AXI4_DOWNSIZER_HDS.md). It defines the requirements, the conversion rules and the terms slot, segment and lane. This file adds what this module needs.

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_vlsit_dns_wr_path` |
| Parent and instance names | m_vlsit_axi4_downsizer / u_wr_path; m_vlsit_axi3_downsizer / u_wr_path |
| Purpose | Accepts write requests and data, cuts each S-side beat into its slots, and returns one response for each request |
| TOP requirements implemented | REQ-FUNC-013 to REQ-FUNC-015, REQ-FUNC-017, REQ-FUNC-018, REQ-FUNC-020 to REQ-FUNC-023, REQ-IF-002, REQ-PERF-001, REQ-PERF-002 |
| Clock and reset domains | CLK-AXI (i_clk_axi), RST-AXI (i_rst_n_axi) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | One lane | PARA_AXI3_EN = 0 | REQ-FUNC-020 |
| MF-02 | PARA_AXI_WR_INTERLEAVE_DEPTH lanes and a W input stage | PARA_AXI3_EN = 1 | REQ-FUNC-021, REQ-FUNC-022 |
| MF-03 | Lane buffers: a burst is sent when it is complete (DEC-018) | PARA_AXI3_EN = 1 and PARA_LANE_NUM above 1 | REQ-FUNC-022 |
| MF-04 | Slices of AW, W and B | One enable parameter for each | REQ-IF-005 |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | Accept a request and choose its lane | AW handshake | The request enters a lane, or waits in the AW stage | 1 (AXI4), 2 (AXI3) | REQ-FUNC-020, REQ-FUNC-021 |
| MFN-02 | Serialise a write beat | W handshake | One M-side beat for each slot | 2 with slice; AXI3: TOP section 10.3 | REQ-FUNC-013 |
| MFN-03 | Choose the burst for the AW channel | A lane has a burst ready | AWVALID with the converted request | 1 with slice | REQ-FUNC-015, REQ-FUNC-022 |
| MFN-04 | Route a response | M-side B handshake | S-side B after the last burst of the request | 1 with slice | REQ-FUNC-018 |

## 4. Architecture

### 4.1 Function blocks and child instances

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| AW stage | function | Holds one request. AXI4: gives it to the lane when no write is in flight or the ID is equal, and the depth allows it. AXI3: stores the lane compare first, then uses the matching lane or a free one | Valid flag, 65 payload bits, stored compare (AXI3) | SAW, lane ID and busy flags | Lanes |
| W stages | function | Holds one S-side beat, a one-hot slot, the last slot and the lane number. The slot moves by one when a beat leaves, to the W slice or to a lane buffer. AXI3: the input stage finds the lane by WID | Valid flags, S + S/8 bits for each stage, slot, lane | SW, slots and beat count of the lane | Lane buffers, u_w_slice |
| Lane buffers | function | AXI3 with two or more lanes: one queue of 16 M-side beats for each lane (m_vlsit_sfifo_1clk). A flag for each lane tells that all beats of the waiting burst are stored, or that only the last one is still in the W stage. The beats of the open burst go to the W slice with the ID of the lane | 16 x (M + M/8) bits, one flag for each lane | W stages, lanes | u_w_slice, AW select |
| AW select | function | AXI4: passes the burst of the only lane. AXI3 with one lane: opens a burst for the beat in the W stage. AXI3 with two or more lanes: selects a lane with a complete burst by round robin, when no burst is being sent and the AW output is empty. The choice is held until the slice takes it | Offered flag, round-robin mask (AXI3) | Lanes, W stage, lane buffers | u_aw_slice |
| B routing | function | Finds the lane by BID and offers its merged response when the response is the last of the request | None | MB, lane ID and response | Lanes, u_b_slice |
| gen_lane[n].u_lane | instance (`m_vlsit_dns_wr_lane`) | State of one write ID | See M02 | AW stage, W stages, B routing | AW select, W stages, B routing |
| u_aw_slice | instance (`m_vlsit_dns_slice`) | AW register slice | See M06 | AW select | MAW |
| u_w_slice | instance (`m_vlsit_dns_slice`) | W register slice | See M06 | W stages | MW |
| u_b_slice | instance (`m_vlsit_dns_slice`) | B register slice | See M06 | B routing | SB |

### 4.2 Block diagram

![Block diagram of m_vlsit_dns_wr_path](figures/m01_block_diagram.svg)

```json
{
 "page_name": "BLOCK_DIAGRAM",
 "out_name": "m01_block_diagram.drawio",
 "table_suffix": "M_VLSIT_DNS_WR_PATH",
 "layout": {
  "gap_h": 150,
  "gap_v": 110,
  "margin": 40,
  "block_h": 60
 },
 "top": {
  "frame_label": [
   "u_wr_path",
   "(m_vlsit_dns_wr_path)"
  ],
  "block_label": [
   "u_wr_path",
   "(m_vlsit_dns_wr_path)"
  ],
  "block_row": [
   "u_wr_path (m_vlsit_dns_wr_path)",
   "Write path of the downsizer.",
   "Section 1"
  ]
 },
 "frame_row": [
  "u_wr_path (m_vlsit_dns_wr_path) frame",
  "Write path of the downsizer.",
  "Section 1"
 ],
 "frame_interfaces": [
  "SAW",
  "SW",
  "MB",
  "MAW",
  "MW",
  "SB"
 ],
 "blocks": [
  {
   "key": "AWS",
   "label": [
    "AW stage",
    "(function)"
   ],
   "width": 120,
   "row": 1,
   "col": 0,
   "row_name": "AW stage (function)",
   "function": "Holds one write request, finds its lane by the ID, and gives the request to the lane when the lane has room.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "WS",
   "label": [
    "W stages",
    "(function)"
   ],
   "width": 120,
   "row": 2,
   "col": 1,
   "row_name": "W stages (function)",
   "function": "Holds one wide write beat and offers its slots one after the other. The AXI3 profile has one more stage that finds the lane of the write data ID.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "BM",
   "label": [
    "B routing",
    "(function)"
   ],
   "width": 120,
   "row": 0,
   "col": 1,
   "row_name": "B routing (function)",
   "function": "Finds the lane of a response and offers the merged response when the lane reports the last one.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "LN",
   "label": [
    "gen_lane[n].u_lane",
    "(m_vlsit_dns_wr_lane)"
   ],
   "width": 240,
   "row": 1,
   "col": 1,
   "row_name": "gen_lane[n].u_lane (m_vlsit_dns_wr_lane)",
   "function": "One lane for each write ID in flight. It holds the splitter, the beat counters and the merged response.",
   "source": "Section 4.1"
  },
  {
   "key": "AS",
   "label": [
    "AW select",
    "(function)"
   ],
   "width": 120,
   "row": 1,
   "col": 2,
   "row_name": "AW select (function)",
   "function": "Chooses the lane that drives the address channel. In the AXI3 profile it opens a burst when all its beats are stored, with round robin between the lanes.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "BUF",
   "label": [
    "Lane buffers",
    "(function)"
   ],
   "width": 140,
   "row": 2,
   "col": 2,
   "row_name": "Lane buffers (function)",
   "function": "AXI3 profile with two or more lanes: one queue of 16 narrow beats for each lane, and a flag for a complete burst. In the other configurations the beats pass directly.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "SLA",
   "label": [
    "u_aw_slice",
    "(m_vlsit_dns_slice)"
   ],
   "width": 220,
   "row": 1,
   "col": 3,
   "row_name": "u_aw_slice (m_vlsit_dns_slice)",
   "function": "Optional register slice of the address channel.",
   "source": "Section 4.1"
  },
  {
   "key": "SLW",
   "label": [
    "u_w_slice",
    "(m_vlsit_dns_slice)"
   ],
   "width": 220,
   "row": 2,
   "col": 3,
   "row_name": "u_w_slice (m_vlsit_dns_slice)",
   "function": "Optional register slice of the data channel.",
   "source": "Section 4.1"
  },
  {
   "key": "SLB",
   "label": [
    "u_b_slice",
    "(m_vlsit_dns_slice)"
   ],
   "width": 220,
   "row": 0,
   "col": 0,
   "row_name": "u_b_slice (m_vlsit_dns_slice)",
   "function": "Optional register slice of the response channel.",
   "source": "Section 4.1"
  }
 ],
 "connectors": [
  {
   "id": "REQ",
   "src": "AWS",
   "src_side": "R",
   "dst": "LN",
   "dst_side": "L"
  },
  {
   "id": "BEAT",
   "src": "LN",
   "src_side": "B",
   "dst": "WS",
   "dst_side": "T"
  },
  {
   "id": "BST",
   "src": "LN",
   "src_side": "R",
   "dst": "AS",
   "dst_side": "L"
  },
  {
   "id": "AWU",
   "src": "AS",
   "src_side": "R",
   "dst": "SLA",
   "dst_side": "L"
  },
  {
   "id": "SER",
   "src": "WS",
   "src_side": "R",
   "dst": "BUF",
   "dst_side": "L"
  },
  {
   "id": "FULL",
   "src": "BUF",
   "src_side": "T",
   "dst": "AS",
   "dst_side": "B"
  },
  {
   "id": "WUP",
   "src": "BUF",
   "src_side": "R",
   "dst": "SLW",
   "dst_side": "L"
  },
  {
   "id": "RSP",
   "src": "BM",
   "src_side": "B",
   "dst": "LN",
   "dst_side": "T"
  },
  {
   "id": "BUP",
   "src": "BM",
   "src_side": "L",
   "dst": "SLB",
   "dst_side": "R"
  }
 ],
 "externals": [
  {
   "id": "SAW",
   "block": "AWS",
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
   "block": "WS",
   "side": "L",
   "dir": "in",
   "pos": 0,
   "text": [
    "SW",
    "W (sub)"
   ]
  },
  {
   "id": "MB",
   "block": "BM",
   "side": "R",
   "dir": "in",
   "pos": 0,
   "text": [
    "MB",
    "B (mgr)"
   ]
  },
  {
   "id": "MAW",
   "block": "SLA",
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
   "block": "SLW",
   "side": "R",
   "dir": "out",
   "pos": 0,
   "text": [
    "MW",
    "W (mgr)"
   ]
  },
  {
   "id": "SB",
   "block": "SLB",
   "side": "L",
   "dir": "out",
   "pos": 0,
   "text": [
    "SB",
    "B (sub)"
   ]
  }
 ],
 "nets": [],
 "interfaces": [
  {
   "id": "REQ",
   "name": "Accepted request with lane number",
   "category": "custom",
   "active": "AW stage -> lane",
   "signals": "w_aw_lane, w_lane_ready, reg_aw fields"
  },
  {
   "id": "BEAT",
   "name": "Slots of the next beat and M-side beat count",
   "category": "custom",
   "active": "lane -> W stages",
   "signals": "w_lane_ent, w_lane_more, w_lane_first, w_lane_last, w_lane_beat_ok, w_lane_beat_last; back: w_ws_load, w_ws_lane, w_lane_fire"
  },
  {
   "id": "BST",
   "name": "M-side burst",
   "category": "custom",
   "active": "lane -> AW select",
   "signals": "w_lane_bst_valid, w_lane_bst; w_lane_pend; back: w_lane_open, w_up_awready"
  },
  {
   "id": "AWU",
   "name": "Selected burst",
   "category": "custom",
   "active": "AW select -> u_aw_slice",
   "signals": "w_up_awvalid, w_up_awready, w_up_aw"
  },
  {
   "id": "SER",
   "name": "Narrow write beat of the W stage",
   "category": "custom",
   "active": "W stages -> Lane buffers",
   "signals": "w_ser_fire, w_ser_data, w_ser_strb, reg_ws_lane; back: w_buf_full"
  },
  {
   "id": "FULL",
   "name": "Complete burst of a lane",
   "category": "custom",
   "active": "Lane buffers -> AW select",
   "signals": "reg_bst_full"
  },
  {
   "id": "WUP",
   "name": "Narrow write beat",
   "category": "custom",
   "active": "Lane buffers -> u_w_slice",
   "signals": "w_up_wvalid, w_up_wready, w_up_wdata, w_up_wstrb, w_up_wlast, w_up_wid"
  },
  {
   "id": "RSP",
   "name": "Response of one M-side burst",
   "category": "custom",
   "active": "B routing -> lane",
   "signals": "w_lane_resp; back: w_lane_resp_last, w_lane_resp_code, w_lane_id, w_lane_busy"
  },
  {
   "id": "BUP",
   "name": "Merged response",
   "category": "custom",
   "active": "B routing -> u_b_slice",
   "signals": "w_up_bvalid, w_up_bresp"
  },
  {
   "id": "SAW",
   "name": "Write address channel, S side",
   "category": "AXI4 or AXI3",
   "active": "TOP -> u_wr_path",
   "signals": "Section 5.1"
  },
  {
   "id": "SW",
   "name": "Write data channel, S side",
   "category": "AXI4 or AXI3",
   "active": "TOP -> u_wr_path",
   "signals": "Section 5.1"
  },
  {
   "id": "MB",
   "name": "Write response channel, M side",
   "category": "AXI4 or AXI3",
   "active": "TOP -> u_wr_path",
   "signals": "Section 5.1"
  },
  {
   "id": "MAW",
   "name": "Write address channel, M side",
   "category": "AXI4 or AXI3",
   "active": "u_wr_path -> TOP",
   "signals": "Section 5.1"
  },
  {
   "id": "MW",
   "name": "Write data channel, M side",
   "category": "AXI4 or AXI3",
   "active": "u_wr_path -> TOP",
   "signals": "Section 5.1"
  },
  {
   "id": "SB",
   "name": "Write response channel, S side",
   "category": "AXI4 or AXI3",
   "active": "u_wr_path -> TOP",
   "signals": "Section 5.1"
  }
 ],
 "legend_note": "Solid block: module instance. Dashed block: function written in the RTL of the framed module.",
 "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-1. Block diagram of `m_vlsit_dns_wr_path`. Dashed blocks are functions written in this module, solid blocks are instances. Source: `figures/m01_block_diagram.drawio` (draw.io, VLSIT library, generated by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| i_clk_axi | input | 1 | clock | CLK-AXI | Not applicable | Clock | Parent i_clk_axi |
| i_rst_n_axi | input | 1 | reset | CLK-AXI | Not applicable | Reset, active low | Parent i_rst_n_axi |
| i_run | input | 1 | level | CLK-AXI | Driven by the parent | Run flag of the top; 0 keeps every READY at 0 | Run flag |
| i_axi_awid | input | PARA_AXI_ID_W | data (valid with AWVALID) | CLK-AXI | Driven by the parent | ID | Top port, S side |
| i_axi_awaddr | input | PARA_AXI_ADDR_W | data (valid with AWVALID) | CLK-AXI | Driven by the parent | Start address | Top port, S side |
| i_axi_awlen | input | PARA_AXI_LEN_W | data (valid with AWVALID) | CLK-AXI | Driven by the parent | Beats minus 1 | Top port, S side |
| i_axi_awsize | input | 3 | data (valid with AWVALID) | CLK-AXI | Driven by the parent | Size | Top port, S side |
| i_axi_awburst | input | 2 | data (valid with AWVALID) | CLK-AXI | Driven by the parent | Burst type | Top port, S side |
| i_axi_awlock | input | PARA_AXI_LOCK_W | data (valid with AWVALID) | CLK-AXI | Driven by the parent | Lock | Top port, S side |
| i_axi_awcache | input | 4 | data (valid with AWVALID) | CLK-AXI | Driven by the parent | Memory attributes | Top port, S side |
| i_axi_awprot | input | 3 | data (valid with AWVALID) | CLK-AXI | Driven by the parent | Protection | Top port, S side |
| i_axi_awqos | input | 4 | data (valid with AWVALID) | CLK-AXI | Driven by the parent | Quality of service; tied to 0 by the AXI3 top | Top port, S side |
| i_axi_awregion | input | 4 | data (valid with AWVALID) | CLK-AXI | Driven by the parent | Region; tied to 0 by the AXI3 top | Top port, S side |
| i_axi_awvalid | input | 1 | level | CLK-AXI | Driven by the parent | AWVALID | Top port, S side |
| o_axi_awready | output | 1 | level | CLK-AXI | 0 | AWREADY | Top port, S side |
| i_axi_wid | input | PARA_AXI_ID_W | data (valid with WVALID) | CLK-AXI | Driven by the parent | WID; tied to 0 by the AXI4 top | Top port, S side |
| i_axi_wdata | input | PARA_AXI_S_DATA_W | data (valid with WVALID) | CLK-AXI | Driven by the parent | WDATA | Top port, S side |
| i_axi_wstrb | input | PARA_AXI_S_DATA_W / 8 | data (valid with WVALID) | CLK-AXI | Driven by the parent | WSTRB | Top port, S side |
| i_axi_wlast | input | 1 | data (valid with WVALID) | CLK-AXI | Driven by the parent | WLAST; not used | Top port, S side |
| i_axi_wvalid | input | 1 | level | CLK-AXI | Driven by the parent | WVALID | Top port, S side |
| o_axi_wready | output | 1 | level | CLK-AXI | 0 | WREADY | Top port, S side |
| o_axi_bid | output | PARA_AXI_ID_W | data (valid with BVALID) | CLK-AXI | No reset | BID | Top port, S side |
| o_axi_bresp | output | 2 | data (valid with BVALID) | CLK-AXI | No reset | BRESP | Top port, S side |
| o_axi_bvalid | output | 1 | level | CLK-AXI | 0 | BVALID | Top port, S side |
| i_axi_bready | input | 1 | level | CLK-AXI | Driven by the parent | BREADY | Top port, S side |
| o_axi_awid | output | PARA_AXI_ID_W | data (valid with AWVALID) | CLK-AXI | No reset | ID | Top port, M side |
| o_axi_awaddr | output | PARA_AXI_ADDR_W | data (valid with AWVALID) | CLK-AXI | No reset | Start address | Top port, M side |
| o_axi_awlen | output | PARA_AXI_LEN_W | data (valid with AWVALID) | CLK-AXI | No reset | Beats minus 1 | Top port, M side |
| o_axi_awsize | output | 3 | data (valid with AWVALID) | CLK-AXI | No reset | Size | Top port, M side |
| o_axi_awburst | output | 2 | data (valid with AWVALID) | CLK-AXI | No reset | Burst type | Top port, M side |
| o_axi_awlock | output | PARA_AXI_LOCK_W | data (valid with AWVALID) | CLK-AXI | No reset | Lock | Top port, M side |
| o_axi_awcache | output | 4 | data (valid with AWVALID) | CLK-AXI | No reset | Memory attributes | Top port, M side |
| o_axi_awprot | output | 3 | data (valid with AWVALID) | CLK-AXI | No reset | Protection | Top port, M side |
| o_axi_awqos | output | 4 | data (valid with AWVALID) | CLK-AXI | No reset | Quality of service; tied to 0 by the AXI3 top | Top port, M side |
| o_axi_awregion | output | 4 | data (valid with AWVALID) | CLK-AXI | No reset | Region; tied to 0 by the AXI3 top | Top port, M side |
| o_axi_awvalid | output | 1 | level | CLK-AXI | 0 | AWVALID | Top port, M side |
| i_axi_awready | input | 1 | level | CLK-AXI | Driven by the parent | AWREADY | Top port, M side |
| o_axi_wid | output | PARA_AXI_ID_W | data (valid with WVALID) | CLK-AXI | No reset | WID; tied to 0 by the AXI4 top | Top port, M side |
| o_axi_wdata | output | PARA_AXI_M_DATA_W | data (valid with WVALID) | CLK-AXI | No reset | WDATA | Top port, M side |
| o_axi_wstrb | output | PARA_AXI_M_DATA_W / 8 | data (valid with WVALID) | CLK-AXI | No reset | WSTRB | Top port, M side |
| o_axi_wlast | output | 1 | data (valid with WVALID) | CLK-AXI | No reset | WLAST | Top port, M side |
| o_axi_wvalid | output | 1 | level | CLK-AXI | 0 | WVALID | Top port, M side |
| i_axi_wready | input | 1 | level | CLK-AXI | Driven by the parent | WREADY | Top port, M side |
| i_axi_bid | input | PARA_AXI_ID_W | data (valid with BVALID) | CLK-AXI | Driven by the parent | BID | Top port, M side |
| i_axi_bresp | input | 2 | data (valid with BVALID) | CLK-AXI | Driven by the parent | BRESP | Top port, M side |
| i_axi_bvalid | input | 1 | level | CLK-AXI | Driven by the parent | BVALID | Top port, M side |
| o_axi_bready | output | 1 | level | CLK-AXI | 0 | BREADY | Top port, M side |

### 5.2 Interface groups and protocol

- **AXI channels.** Valid and ready handshake of TOP section 6.3.
- **AWREADY** is 1 when the AW stage is empty or gives its request away in this cycle.
- **WREADY** is 1 when a lane has S-side beats to take and the first W stage is empty or gives its beat away in this cycle. The beat that is given away does not count as a beat to take (DEC-016).
- **BREADY** follows the B slice only.
- **Lane signals.** Defined in M02. In the AXI3 top a lane is selected by a one-hot value.

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| PARA_AXI_S_DATA_W | 128 | TOP section 8 | Slot count and data widths |
| PARA_AXI_M_DATA_W | 32 | TOP section 8 | Slot width |
| PARA_AXI_ADDR_W | 32 | 12 to 64 | Address width |
| PARA_AXI_ID_W | 4 | 1 to 32 | ID width |
| PARA_AXI_LEN_W | 8 | 8 (AXI4), 4 (AXI3) | AxLEN width; also sets LMAX |
| PARA_AXI_LOCK_W | 1 | 1 (AXI4), 2 (AXI3) | AxLOCK width |
| PARA_AXI3_EN | 0 | 0 or 1 | 1 adds the W input stage, the stored compare and the lane loop |
| PARA_LANE_NUM | 1 | 1 (AXI4), 1 to 8 (AXI3) | Number of lanes; the AXI3 top connects PARA_AXI_WR_INTERLEAVE_DEPTH |
| PARA_AXI_WR_OUTSTANDING_DEPTH | 4 | Power of 2, 2 or more | Depth of each lane |
| PARA_AXI_WR_BURST_DEPTH | 8 | Power of 2, 2 or more | Bursts in flight of each lane |
| PARA_AXI_AW_SLICE_EN, PARA_AXI_W_SLICE_EN, PARA_AXI_B_SLICE_EN | 1 | 0 or 1 | One cycle and two entries for each channel |

## 7. FSMs

None: the state of this module is made of valid flags, a slot register and a lane number. The splitter FSM is in M04.

## 8. Waveforms

The waveforms come from the cycle model (`verification/models/gen_module_waveforms.py`), with S 128 and M 32.

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| MWF-01 | MFN-02 | Success, with a stall on the M side | S-side W, W stage, W slice input | ![MWF-01](figures/dns_m01_serialize.svg) |
| MWF-02 | MFN-01, MFN-02, MFN-03 | Success: two AXI3 streams | W stages, lane buffers, AW select | ![MWF-02](figures/dns_m01_lane_select.svg) |
| MWF-03 | MFN-04 | Error: SLVERR in one of three bursts | M-side B, merged response | ![MWF-03](figures/dns_m01_resp_error.svg) |

![MWF-01](figures/dns_m01_serialize.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p..................."},
  {"name": "cycle", "wave": "====================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19"]},
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1......0.........."},
    {"name": "o_axi_wready", "wave": "0..10...10.........."},
    {"name": "i_axi_wdata", "wave": "x.=.=....x..........", "data": ["A0", "A1"]}
  ],
  ["W stage",
    {"name": "reg_ws_valid", "wave": "0...1...........0..."},
    {"name": "reg_ws_slot", "wave": "x...=.====...===x...", "data": ["0", "1", "2", "3", "0", "1", "2", "3"]},
    {"name": "reg_ws_slot_last", "wave": "x...=...........x...", "data": ["3"]}
  ],
  ["to W slice",
    {"name": "w_up_wdata", "wave": "x....=====...===x...", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3"]},
    {"name": "w_lane_beat_last", "wave": "0..............10..."},
    {"name": "w_up_wready", "wave": "01.......0..1......."}
  ]
 ],
 "head": {"text": "MWF-01 Write beats are cut into slots; the W slice fills when the M side stalls"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-02](figures/dns_m01_lane_select.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p..................................."},
  {"name": "cycle", "wave": "====================================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24", "25", "26", "27", "28", "29", "30", "31", "32", "33", "34", "35"]},
  ["S side W",
    {"name": "i_axi_wvalid", "wave": "0.1...........0....................."},
    {"name": "o_axi_wready", "wave": "0...1.0..10..10....................."},
    {"name": "i_axi_wid", "wave": "x.=..==...=...x.....................", "data": ["1", "2", "1", "2"]}
  ],
  ["stages",
    {"name": "reg_wa_data", "wave": "x....==...=...=...x.................", "data": ["A0", "B0", "A1", "B1"]},
    {"name": "reg_ws_valid", "wave": "0.....1...............0............."},
    {"name": "reg_ws_lane", "wave": "x.....=...=...=...=...x.............", "data": ["0", "1", "0", "1"]},
    {"name": "reg_ws_slot", "wave": "x.....================x.............", "data": ["0", "1", "2", "3", "0", "1", "2", "3", "0", "1", "2", "3", "0", "1", "2", "3"]}
  ],
  ["lane buffers",
    {"name": "gen_buf[0].w_buf_cnt", "wave": "=......====....============.........", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "7", "6", "5", "4", "3", "2", "1", "0"]},
    {"name": "gen_buf[1].w_buf_cnt", "wave": "=..........====....====.....========", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "7", "6", "5", "4", "3", "2", "1", "0"]},
    {"name": "reg_bst_full[0]", "wave": "0................1.0................"},
    {"name": "reg_bst_full[1]", "wave": "0....................1......0......."}
  ],
  ["AW select",
    {"name": "u_lane.w_len_push", "wave": "0................10.......10........"},
    {"name": "w_up_awvalid", "wave": "0................10.......10........"},
    {"name": "w_up_aw (address)", "wave": "x................=x.......=x........", "data": ["1000", "2000"]}
  ],
  ["to W slice",
    {"name": "w_up_wfire", "wave": "0.................1.......01.......0"},
    {"name": "w_up_wid", "wave": "x.................=.......x=.......x", "data": ["1", "2"]}
  ]
 ],
 "head": {"text": "MWF-02 AXI3: each beat goes to the buffer of its lane; a burst opens when all its beats are stored"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-03](figures/dns_m01_resp_error.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p.........................."},
  {"name": "cycle", "wave": "===========================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24", "25", "26"]},
  ["M side B",
    {"name": "i_axi_bvalid", "wave": "0..........10..10..10......"},
    {"name": "o_axi_bready", "wave": "01........................."},
    {"name": "i_axi_bresp", "wave": "x..........=x..=x..=x......", "data": ["OKAY", "SLVERR", "OKAY"]}
  ],
  ["lane",
    {"name": "u_lane.reg_resp_merged", "wave": "=...........=...=...=......", "data": ["EXOKAY", "OKAY", "SLVERR", "EXOKAY"]},
    {"name": "u_lane.reg_txn_cnt", "wave": "=..=................=......", "data": ["0", "1", "0"]}
  ],
  ["to B slice",
    {"name": "w_up_bvalid", "wave": "0..................10......"},
    {"name": "w_up_bresp", "wave": "x..................=x......", "data": ["SLVERR"]}
  ]
 ],
 "head": {"text": "MWF-03 Error: SLVERR of the second of three bursts is kept until the last response"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

## 9. Registers used

None. The IP has no software-visible register.

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-AXI | 1 GHz | Fewer than 10 levels | 9: BID compare, lane select and merge from an input port (DP-009). Between registers: 8 (DP-007) | Within the target |

Area and power estimate: about 380 flops in the default AXI4 configuration without the lane, of which about 215 are in the slices. In the AXI3 top with two or more lanes, each lane buffer adds 576 data flops and its pointers (TOP MEM-009). The W stage and its multiplexer switch with every M-side beat and take most of the power.

## 11. Reset, errors and corner cases

- **Reset.** All valid flags are 0. Payload is not reset.
- **W before AW.** The beat waits outside, because WREADY is 0.
- **Stall of AW only.** W goes on for the bursts whose length is queued.
- **Slot without strobes.** It is sent as a normal beat.
- **AXI3, all lanes busy with other IDs.** The AW stage holds the request. A W beat of that request waits in the W input stage. It can be ahead of beats of another lane. When the manager keeps to the interleave depth, at least one busy lane then has all its data, so it ends and becomes free (ERR-005 otherwise).
- **AXI3, subordinate waits for the complete burst before AWREADY.** The burst opens only when its beats are inside the IP. The last beat may still be in the W stage; it needs only room in the buffer of its own lane, which is there. So the burst always ends (DEC-018, BUG-004).
- **AXI3, lane buffer full.** The W stage waits. The buffer holds at least one complete burst, which can be sent without the S side.
- **AXI3, two beats of one lane in both W stages.** The slots of the second are read after the first has left the input stage, so the order is kept.

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-01 | Simulation, assertion SVA-008 | No two busy lanes have one ID; depth respected |
| MFN-02 | Simulation, assertion SVA-004 | Slots leave in order, WLAST correct, one beat per cycle |
| MFN-03 | Simulation, assertions SVA-005 and SVA-009 | AWVALID before or with the first beat; AXI3 order |
| MFN-04 | Simulation, assertion SVA-007 | One B for each AW |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| MOI-01 | Budget of the M-side B input in the AXI3 top (TOP OPEN-003) | Integrator | Open |
