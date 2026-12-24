# FSM: burst splitter

Initial state: `ENUM_ST_IDLE`

Reset entry: `i_rst_n_axi` active-low.

![FSM: burst splitter](<dns_burst_split_fsm.svg>)

Sources: [dns_burst_split_fsm.drawio](<dns_burst_split_fsm.drawio>) | [dns_burst_split_fsm.json](<dns_burst_split_fsm.json>) | [dns_burst_split_fsm_layout_report.txt](<dns_burst_split_fsm_layout_report.txt>)

## Transition and global state control mapping

| Kind | Label / effect | Boolean expression |
|---|---|---|
| Transition | no request | `!w_load` |
| Transition | request loaded | `w_load` |
| Transition | segment continues or next request loaded | `!w_seg_done \|\| (!w_two_seg && w_load)` |
| Transition | second segment | `w_seg_done && w_two_seg` |
| Transition | request finished | `w_seg_done && !w_two_seg && !w_load` |
| Transition | segment continues | `!w_seg_done` |
| Transition | last segment finished | `w_seg_done && !w_load` |
| Transition | finished and next loaded | `w_seg_done && w_load` |
