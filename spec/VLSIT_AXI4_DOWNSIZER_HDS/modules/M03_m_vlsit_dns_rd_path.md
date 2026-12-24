---
module: "m_vlsit_dns_rd_path"
top_specification: "../VLSIT_AXI4_DOWNSIZER_HDS.md"
revision: "0.2"
---

# M03. m_vlsit_dns_rd_path module specification

The TOP specification is [VLSIT_AXI4_DOWNSIZER_HDS.md](../VLSIT_AXI4_DOWNSIZER_HDS.md). It defines the requirements, the conversion rules and the terms slot, segment and lane. This file adds what this module needs.

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_vlsit_dns_rd_path` |
| Parent and instance names | m_vlsit_axi4_downsizer / u_rd_path; m_vlsit_axi3_downsizer / u_rd_path |
| Purpose | Accepts read requests, issues their bursts and packs the M-side beats into S-side beats |
| TOP requirements implemented | REQ-FUNC-016, REQ-FUNC-017, REQ-FUNC-019, REQ-ERR-001, REQ-IF-002, REQ-PERF-001 |
| Clock and reset domains | CLK-AXI (i_clk_axi), RST-AXI (i_rst_n_axi) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | Reads of one ID in flight | PARA_AXI_RD_OUTSTANDING_DEPTH | REQ-FUNC-019 |
| MF-02 | Packing with response merge | Always | REQ-FUNC-016 |
| MF-03 | Slices of AR and R | One enable parameter for each | REQ-IF-005 |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | Accept a request under the ID rule | AR handshake | The request goes to the splitter, or waits in the AR stage | 1 | REQ-FUNC-019 |
| MFN-02 | Collect the slots of a wide beat | M-side R handshake | Word register filled from the first to the last slot | 1 | REQ-FUNC-016 |
| MFN-03 | Merge the responses of a wide beat | M-side R handshake | RRESP of the wide beat | 1 | REQ-ERR-001 |
| MFN-04 | Send the wide beat | Last slot stored | S-side R beat, RLAST on the last | 2 with slice, 1 without | REQ-FUNC-016 |

## 4. Architecture

### 4.1 Function blocks and child instances

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| AR stage | function | Holds one request until it may go | Valid flag, 65 payload bits | SAR, ID rule | u_split |
| ID rule | function | Allows a request when the count is 0, or when the ID is equal and the count is below the depth. The count rises when a request goes and falls when the last slot of the last beat is stored | ID, count, zero and full flags | AR stage, Word register | AR stage, u_beat |
| Word register | function | Stores each M-side beat in its slot, starting with the first slot of the wide beat. Slots that are not written read as 0. After the last slot the word is full and is offered to the R slice | S data bits, slot flags, response, ID, last, full, slot | MR, u_beat | u_r_slice, u_beat |
| u_split | instance (`m_vlsit_dns_burst_split`) | Makes the bursts | See M04 | AR stage | u_ar_slice |
| u_beat | instance (`m_vlsit_dns_beat_addr`) | Gives the slots | See M05 | ID rule | Word register |
| u_ar_slice | instance (`m_vlsit_dns_slice`) | AR register slice | See M06 | u_split | MAR |
| u_r_slice | instance (`m_vlsit_dns_slice`) | R register slice | See M06 | Word register | SR |

### 4.2 Block diagram

![Block diagram of m_vlsit_dns_rd_path](figures/m03_block_diagram.svg)

```json
{
 "page_name": "BLOCK_DIAGRAM",
 "out_name": "m03_block_diagram.drawio",
 "table_suffix": "M_VLSIT_DNS_RD_PATH",
 "layout": {
  "gap_h": 150,
  "gap_v": 110,
  "margin": 40,
  "block_h": 60
 },
 "top": {
  "frame_label": [
   "u_rd_path",
   "(m_vlsit_dns_rd_path)"
  ],
  "block_label": [
   "u_rd_path",
   "(m_vlsit_dns_rd_path)"
  ],
  "block_row": [
   "u_rd_path (m_vlsit_dns_rd_path)",
   "Read path of the downsizer.",
   "Section 1"
  ]
 },
 "frame_row": [
  "u_rd_path (m_vlsit_dns_rd_path) frame",
  "Read path of the downsizer.",
  "Section 1"
 ],
 "frame_interfaces": [
  "SAR",
  "SR",
  "MAR",
  "MR"
 ],
 "blocks": [
  {
   "key": "ARS",
   "label": [
    "AR stage",
    "(function)"
   ],
   "width": 120,
   "row": 0,
   "col": 0,
   "row_name": "AR stage (function)",
   "function": "Holds one read request until the ID rule and the depth allow it.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "IDR",
   "label": [
    "ID rule",
    "(function)"
   ],
   "width": 120,
   "row": 1,
   "col": 0,
   "row_name": "ID rule (function)",
   "function": "Stores the ID in flight and the number of transactions. Another ID waits until the number is zero.",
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
   "row": 0,
   "col": 1,
   "row_name": "u_split (m_vlsit_dns_burst_split)",
   "function": "Makes the bursts of the narrow side.",
   "source": "Section 4.1"
  },
  {
   "key": "SLA",
   "label": [
    "u_ar_slice",
    "(m_vlsit_dns_slice)"
   ],
   "width": 220,
   "row": 0,
   "col": 2,
   "row_name": "u_ar_slice (m_vlsit_dns_slice)",
   "function": "Optional register slice of the address channel.",
   "source": "Section 4.1"
  },
  {
   "key": "BA",
   "label": [
    "u_beat",
    "(m_vlsit_dns_beat_addr)"
   ],
   "width": 260,
   "row": 1,
   "col": 1,
   "row_name": "u_beat (m_vlsit_dns_beat_addr)",
   "function": "Gives the first and last slot of each wide beat from a queue of accepted requests.",
   "source": "Section 4.1"
  },
  {
   "key": "WR",
   "label": [
    "Word register",
    "(function)"
   ],
   "width": 160,
   "row": 2,
   "col": 1,
   "row_name": "Word register (function)",
   "function": "Collects the narrow beats of one wide beat and merges their responses.",
   "source": "Section 4.1",
   "block_type": "function"
  },
  {
   "key": "SLR",
   "label": [
    "u_r_slice",
    "(m_vlsit_dns_slice)"
   ],
   "width": 220,
   "row": 2,
   "col": 0,
   "row_name": "u_r_slice (m_vlsit_dns_slice)",
   "function": "Optional register slice of the data channel.",
   "source": "Section 4.1"
  }
 ],
 "connectors": [
  {
   "id": "ACC",
   "src": "ARS",
   "src_side": "R",
   "dst": "SP",
   "dst_side": "L"
  },
  {
   "id": "GO",
   "src": "IDR",
   "src_side": "T",
   "dst": "ARS",
   "dst_side": "B"
  },
  {
   "id": "ATT",
   "src": "IDR",
   "src_side": "R",
   "dst": "BA",
   "dst_side": "L"
  },
  {
   "id": "BST",
   "src": "SP",
   "src_side": "R",
   "dst": "SLA",
   "dst_side": "L"
  },
  {
   "id": "SLOT",
   "src": "BA",
   "src_side": "B",
   "dst": "WR",
   "dst_side": "T"
  },
  {
   "id": "RUP",
   "src": "WR",
   "src_side": "L",
   "dst": "SLR",
   "dst_side": "R"
  }
 ],
 "externals": [
  {
   "id": "SAR",
   "block": "ARS",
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
   "block": "SLR",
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
   "block": "SLA",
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
   "block": "WR",
   "side": "R",
   "dir": "in",
   "pos": 0,
   "text": [
    "MR",
    "R (mgr)"
   ]
  }
 ],
 "nets": [],
 "interfaces": [
  {
   "id": "ACC",
   "name": "Accepted request",
   "category": "custom",
   "active": "AR stage -> u_split",
   "signals": "w_ar_go, w_split_ready, reg_ar fields"
  },
  {
   "id": "GO",
   "name": "Permission",
   "category": "custom",
   "active": "ID rule -> AR stage",
   "signals": "w_ar_ok, reg_rd_busy, reg_rd_full, reg_rd_id"
  },
  {
   "id": "ATT",
   "name": "Attributes of the accepted request",
   "category": "custom",
   "active": "ID rule -> u_beat",
   "signals": "w_ar_go, reg_ar_addr low bits, reg_ar_len, reg_ar_size, reg_ar_burst"
  },
  {
   "id": "BST",
   "name": "M-side burst",
   "category": "custom",
   "active": "u_split -> u_ar_slice",
   "signals": "w_up_arvalid, w_up_arready, burst fields"
  },
  {
   "id": "SLOT",
   "name": "Slots of the wide beat",
   "category": "custom",
   "active": "u_beat -> Word register",
   "signals": "w_slot_first, w_slot_last, w_beat_last; back: w_word_done"
  },
  {
   "id": "RUP",
   "name": "Wide read beat",
   "category": "custom",
   "active": "Word register -> u_r_slice",
   "signals": "reg_word_full, w_up_rready, reg_word_id, w_up_rdata, reg_word_resp, reg_word_last"
  },
  {
   "id": "SAR",
   "name": "Read address channel, S side",
   "category": "AXI4 or AXI3",
   "active": "TOP -> u_rd_path",
   "signals": "Section 5.1"
  },
  {
   "id": "SR",
   "name": "Read data channel, S side",
   "category": "AXI4 or AXI3",
   "active": "u_rd_path -> TOP",
   "signals": "Section 5.1"
  },
  {
   "id": "MAR",
   "name": "Read address channel, M side",
   "category": "AXI4 or AXI3",
   "active": "u_rd_path -> TOP",
   "signals": "Section 5.1"
  },
  {
   "id": "MR",
   "name": "Read data channel, M side",
   "category": "AXI4 or AXI3",
   "active": "TOP -> u_rd_path",
   "signals": "Section 5.1"
  }
 ],
 "legend_note": "Solid block: module instance. Dashed block: function written in the RTL of the framed module.",
 "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-1. Block diagram of `m_vlsit_dns_rd_path`. Dashed blocks are functions written in this module, solid blocks are instances. Source: `figures/m03_block_diagram.drawio` (draw.io, VLSIT library, generated by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| i_clk_axi | input | 1 | clock | CLK-AXI | Not applicable | Clock | Parent i_clk_axi |
| i_rst_n_axi | input | 1 | reset | CLK-AXI | Not applicable | Reset, active low | Parent i_rst_n_axi |
| i_run | input | 1 | level | CLK-AXI | Driven by the parent | Run flag of the top; 0 keeps every READY at 0 | Run flag |
| i_axi_arid | input | PARA_AXI_ID_W | data (valid with ARVALID) | CLK-AXI | Driven by the parent | ID | Top port, S side |
| i_axi_araddr | input | PARA_AXI_ADDR_W | data (valid with ARVALID) | CLK-AXI | Driven by the parent | Start address | Top port, S side |
| i_axi_arlen | input | PARA_AXI_LEN_W | data (valid with ARVALID) | CLK-AXI | Driven by the parent | Beats minus 1 | Top port, S side |
| i_axi_arsize | input | 3 | data (valid with ARVALID) | CLK-AXI | Driven by the parent | Size | Top port, S side |
| i_axi_arburst | input | 2 | data (valid with ARVALID) | CLK-AXI | Driven by the parent | Burst type | Top port, S side |
| i_axi_arlock | input | PARA_AXI_LOCK_W | data (valid with ARVALID) | CLK-AXI | Driven by the parent | Lock | Top port, S side |
| i_axi_arcache | input | 4 | data (valid with ARVALID) | CLK-AXI | Driven by the parent | Memory attributes | Top port, S side |
| i_axi_arprot | input | 3 | data (valid with ARVALID) | CLK-AXI | Driven by the parent | Protection | Top port, S side |
| i_axi_arqos | input | 4 | data (valid with ARVALID) | CLK-AXI | Driven by the parent | Quality of service; tied to 0 by the AXI3 top | Top port, S side |
| i_axi_arregion | input | 4 | data (valid with ARVALID) | CLK-AXI | Driven by the parent | Region; tied to 0 by the AXI3 top | Top port, S side |
| i_axi_arvalid | input | 1 | level | CLK-AXI | Driven by the parent | ARVALID | Top port, S side |
| o_axi_arready | output | 1 | level | CLK-AXI | 0 | ARREADY | Top port, S side |
| o_axi_rid | output | PARA_AXI_ID_W | data (valid with RVALID) | CLK-AXI | No reset | RID | Top port, S side |
| o_axi_rdata | output | PARA_AXI_S_DATA_W | data (valid with RVALID) | CLK-AXI | No reset | RDATA | Top port, S side |
| o_axi_rresp | output | 2 | data (valid with RVALID) | CLK-AXI | No reset | RRESP | Top port, S side |
| o_axi_rlast | output | 1 | data (valid with RVALID) | CLK-AXI | No reset | RLAST | Top port, S side |
| o_axi_rvalid | output | 1 | level | CLK-AXI | 0 | RVALID | Top port, S side |
| i_axi_rready | input | 1 | level | CLK-AXI | Driven by the parent | RREADY | Top port, S side |
| o_axi_arid | output | PARA_AXI_ID_W | data (valid with ARVALID) | CLK-AXI | No reset | ID | Top port, M side |
| o_axi_araddr | output | PARA_AXI_ADDR_W | data (valid with ARVALID) | CLK-AXI | No reset | Start address | Top port, M side |
| o_axi_arlen | output | PARA_AXI_LEN_W | data (valid with ARVALID) | CLK-AXI | No reset | Beats minus 1 | Top port, M side |
| o_axi_arsize | output | 3 | data (valid with ARVALID) | CLK-AXI | No reset | Size | Top port, M side |
| o_axi_arburst | output | 2 | data (valid with ARVALID) | CLK-AXI | No reset | Burst type | Top port, M side |
| o_axi_arlock | output | PARA_AXI_LOCK_W | data (valid with ARVALID) | CLK-AXI | No reset | Lock | Top port, M side |
| o_axi_arcache | output | 4 | data (valid with ARVALID) | CLK-AXI | No reset | Memory attributes | Top port, M side |
| o_axi_arprot | output | 3 | data (valid with ARVALID) | CLK-AXI | No reset | Protection | Top port, M side |
| o_axi_arqos | output | 4 | data (valid with ARVALID) | CLK-AXI | No reset | Quality of service; tied to 0 by the AXI3 top | Top port, M side |
| o_axi_arregion | output | 4 | data (valid with ARVALID) | CLK-AXI | No reset | Region; tied to 0 by the AXI3 top | Top port, M side |
| o_axi_arvalid | output | 1 | level | CLK-AXI | 0 | ARVALID | Top port, M side |
| i_axi_arready | input | 1 | level | CLK-AXI | Driven by the parent | ARREADY | Top port, M side |
| i_axi_rid | input | PARA_AXI_ID_W | data (valid with RVALID) | CLK-AXI | Driven by the parent | RID | Top port, M side |
| i_axi_rdata | input | PARA_AXI_M_DATA_W | data (valid with RVALID) | CLK-AXI | Driven by the parent | RDATA | Top port, M side |
| i_axi_rresp | input | 2 | data (valid with RVALID) | CLK-AXI | Driven by the parent | RRESP | Top port, M side |
| i_axi_rlast | input | 1 | data (valid with RVALID) | CLK-AXI | Driven by the parent | RLAST; not used | Top port, M side |
| i_axi_rvalid | input | 1 | level | CLK-AXI | Driven by the parent | RVALID | Top port, M side |
| o_axi_rready | output | 1 | level | CLK-AXI | 0 | RREADY | Top port, M side |

### 5.2 Interface groups and protocol

- **AXI channels.** Valid and ready handshake of TOP section 6.3.
- **ARREADY** is 1 when the AR stage is empty or gives its request away in this cycle.
- **RREADY on the M side** is 1 when the word is not full or is taken by the R slice in this cycle, so a new word can start without a lost cycle.

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| PARA_AXI_S_DATA_W | 128 | TOP section 8 | Slot count and data widths |
| PARA_AXI_M_DATA_W | 32 | TOP section 8 | Slot width |
| PARA_AXI_ADDR_W | 32 | 12 to 64 | Address width |
| PARA_AXI_ID_W | 4 | 1 to 32 | ID width |
| PARA_AXI_LEN_W | 8 | 8 (AXI4), 4 (AXI3) | AxLEN width; also sets LMAX |
| PARA_AXI_LOCK_W | 1 | 1 (AXI4), 2 (AXI3) | AxLOCK width |
| PARA_AXI_RD_OUTSTANDING_DEPTH | 4 | Power of 2, 2 or more | Attribute queue and count |
| PARA_AXI_AR_SLICE_EN, PARA_AXI_R_SLICE_EN | 1 | 0 or 1 | One cycle and two entries for each channel |

## 7. FSMs

None: the state of this module is made of flags, a count and a slot number. The splitter FSM is in M04.

## 8. Waveforms

The waveforms come from the cycle model (`verification/models/gen_module_waveforms.py`), with S 128 and M 32.

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| MWF-01 | MFN-01 | Corner: another ID waits | AR stage, ID rule, M-side R | ![MWF-01](figures/dns_m03_id_wait.svg) |
| MWF-02 | MFN-02, MFN-03, MFN-04 | Error: SLVERR in one beat; stall of the S side | M-side R, word register, R slice input | ![MWF-02](figures/dns_m03_pack_error.svg) |
| MWF-03 | MFN-01, MFN-04 | Corner: depth reached | AR stage, count, word register | ![MWF-03](figures/dns_m03_full.svg) |

![MWF-01](figures/dns_m03_id_wait.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p..........................."},
  {"name": "cycle", "wave": "============================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24", "25", "26", "27"]},
  ["S side AR",
    {"name": "i_axi_arvalid", "wave": "01..0......................."},
    {"name": "o_axi_arready", "wave": "01..0...........1..........."},
    {"name": "i_axi_arid", "wave": "x=.=x.......................", "data": ["1", "2"]}
  ],
  ["AR stage",
    {"name": "reg_ar_valid", "wave": "0.1..............0.........."},
    {"name": "reg_ar_id", "wave": "x.=.=............x..........", "data": ["1", "2"]},
    {"name": "w_ar_go", "wave": "0.1.0...........10.........."}
  ],
  ["ID rule",
    {"name": "reg_rd_id", "wave": "x..=............x=........x.", "data": ["1", "2"]},
    {"name": "reg_rd_cnt", "wave": "=..==.......=...==........=.", "data": ["0", "1", "2", "1", "0", "1", "0"]}
  ],
  ["M side R",
    {"name": "i_axi_rvalid", "wave": "0.......1.......0.....1...0."},
    {"name": "i_axi_rdata", "wave": "x.......========x.....====x.", "data": ["A0.0", "A0.1", "A0.2", "A0.3", "B0.0", "B0.1", "B0.2", "B0.3", "C0.0", "C0.1", "C0.2", "C0.3"]}
  ]
 ],
 "head": {"text": "MWF-01 Two requests of ID 1 are in flight; ID 2 waits until both are finished"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-02](figures/dns_m03_pack_error.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p............................."},
  {"name": "cycle", "wave": "==============================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24", "25", "26", "27", "28", "29"]},
  ["M side R",
    {"name": "i_axi_rvalid", "wave": "0.......1..................0.."},
    {"name": "o_axi_rready", "wave": "01................0....1......"},
    {"name": "i_axi_rdata", "wave": "x.......===========.....===x..", "data": ["A0.2", "A0.3", "A1.0", "A1.1", "A1.2", "A1.3", "A2.0", "A2.1", "A2.2", "A2.3", "A3.0", "A3.1", "A3.2", "A3.3"]},
    {"name": "i_axi_rresp", "wave": "x.......=..==..............x..", "data": ["OKAY", "SLVERR", "OKAY"]}
  ],
  ["word register",
    {"name": "reg_word_slot", "wave": "x........=x===x===x.....===x..", "data": ["3", "1", "2", "3", "1", "2", "3", "1", "2", "3"]},
    {"name": "reg_word_full", "wave": "0.........10..10..1.....0..10."},
    {"name": "reg_word_resp", "wave": "x........=..=..=............x.", "data": ["OKAY", "SLVERR", "OKAY"]}
  ],
  ["to R slice",
    {"name": "reg_word_full", "wave": "0.........10..10..1.....0..10."},
    {"name": "w_up_rready", "wave": "01.............0.......1......"},
    {"name": "full & reg_word_last", "wave": "0..........................10."}
  ]
 ],
 "head": {"text": "MWF-02 Unaligned read: slots 2 and 3, then 0 to 3; SLVERR in the second beat; S side stall to cycle 21"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

![MWF-03](figures/dns_m03_full.svg)

```wavedrom
{ "signal": [
  {"name": "i_clk_axi", "wave": "p........................."},
  {"name": "cycle", "wave": "==========================", "data": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24", "25"]},
  ["S side AR",
    {"name": "i_axi_arvalid", "wave": "01.....................0.."},
    {"name": "o_axi_arready", "wave": "01..0.......10..10....10.."}
  ],
  ["AR stage",
    {"name": "reg_ar_valid", "wave": "0.1......................."},
    {"name": "w_ar_go", "wave": "0.1.0.......10..10....10.."},
    {"name": "reg_rd_cnt", "wave": "=..==.......==..==....==..", "data": ["0", "1", "2", "1", "2", "1", "2", "1", "2", "1", "2", "1"]}
  ],
  ["word register",
    {"name": "reg_word_full", "wave": "0...........10..10....10.."},
    {"name": "full & reg_word_last", "wave": "0...........10..10....10.."}
  ]
 ],
 "head": {"text": "MWF-03 Read depth 2: the queue is full and the AR stage holds the next request"},
 "foot": {"text": "S 128 bit, M 32 bit. Internal names are those of the function blocks of section 4.1."}
}
```

## 9. Registers used

None. The IP has no software-visible register.

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-AXI | 1 GHz | Fewer than 10 levels | 8: 32-bit ID compare, permission, splitter ready, ARREADY (DP-001) | Within the target |

Area and power estimate: about 870 flops in the default configuration, of which 400 are in the slices and 140 in the word register. Data registers switch only with a beat.

## 11. Reset, errors and corner cases

- **Reset.** Valid, full and slot flags 0, count 0.
- **Last slot and first slot of the next word in one cycle.** Allowed: the full word leaves while the new one starts.
- **Count.** It falls when the last slot is stored, not when the S side takes the beat. A request with another ID can then go. Its data come later than the stored word, so the order is kept.
- **Error response.** Only RRESP changes; the word is filled as usual.
- **M-side RLAST and RID.** RLAST is not used. RID equals the stored ID by the ID rule.

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-01 | Simulation, assertion SVA-008 | One ID in flight, depth respected |
| MFN-02 | Simulation, assertion SVA-006 | Every slot at its place, the others 0 |
| MFN-03 | Simulation, COV-003 | All 16 pairs of responses |
| MFN-04 | Simulation | RLAST only on the last beat; one M-side beat per cycle |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| None | No open item of this module; see TOP section 20 | Not applicable | Closed |
