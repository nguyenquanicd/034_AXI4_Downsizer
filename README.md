# 034_AXI4_Downsizer

AXI data-width downsizer: an AXI subordinate of S bits drives an AXI manager of M bits, with M smaller than S (8 to 1024 bits, ratio 2 to 128). One top for AXI4, one for AXI3 with write data interleaving.

**Status:** specification 0.4 (draft) and RTL. Simulation, lint and logic-depth checks are done. Synthesis with a library, timing analysis, formal proof and the engineer review are not done. The four bugs found are closed, see the [bug report](spec/VLSIT_AXI4_DOWNSIZER_BUG_REPORT.md).

| Topic | Choice |
|---|---|
| Tops | `m_vlsit_axi4_downsizer`, `m_vlsit_axi3_downsizer` |
| Bursts | INCR, WRAP and FIXED converted; split at 256 beats (AXI4) or 16 beats (AXI3); transfers that fit the M side pass unchanged |
| IDs | Reads and AXI4 writes: several transactions of one ID, another ID waits. AXI3 writes: one lane for each interleaved ID |
| Exclusive | Lock kept when the result is one burst of at most 16 beats |
| Responses | Merged, DECERR before SLVERR before OKAY before EXOKAY |
| Timing goal | 1 GHz, fewer than 10 logic levels between registers, with all register slices enabled |

## Measured results

| Check | Result |
|---|---|
| Regression | 54 of 54 runs passed: 18 configurations, 3 seeds, TEST-001 to TEST-019 |
| Splitter alone, TEST-020 | Passed in both builds |
| RTL against the cycle model | 42 of 42 vector files equal in every cycle, with the 18 waveforms of the specification |
| Fault detection | 25 of 25 faults found |
| Code coverage | Line 57 of 57, branch 128 of 128, all configurations merged. Toggle and expression are not measured |
| Functional coverage | Every reachable bin hit. 18 bins of the AXI3 write queues are listed as unreachable: 12 proved, 6 by analysis and a bounded check |
| Logic depth, cells of at most 4 inputs | 8 levels in the default configurations, 9 at the largest parameters without margin; limit 9 |
| Flops | 1,708 (AXI4 default), 3,099 (AXI3 default), 1,618 (AXI3 with interleave depth 1) |

**AXI3 writes:** with an interleave depth of 2 or more, each write burst is stored in the IP and sent when it is complete. The subordinate may wait for the complete burst before AWREADY and never sees interleaved write data. This costs flops and the time to collect one burst (DEC-018 of the specification). Set the interleave depth to 1 when the manager does not interleave.

## Folders

- `rtl/`: `filelist.f`, the two tops and the common modules. Needs `m_vlsit_tie` of `000_Common`
- `sdc/`: clock constraint and optional interface budgets
- [spec/README.md](spec/README.md): specification
- [verification/dv_spec.md](verification/dv_spec.md): testbench, tests and results
- `bug_report/`: bugs found while the RTL was written
- [research/reference_ip_log.md](research/reference_ip_log.md): study of other converters

Run from `verification/` with Python 3, Verilator (OSS CAD Suite) and g++:

```text
python tests/run_sim.py regress --seeds 1,2,3
python tests/run_sim.py split
python tests/run_sim.py replay
python tests/run_mutants.py
python tests/run_cov.py --seeds 1,2,3
python tests/run_formal.py
python tests/run_checks.py lint
python tests/run_checks.py depth
python tests/run_checks.py equiv --base <Git revision>
```

The last four check the RTL without simulation. They also need slang, Yosys and SymbiYosys, which are part of OSS CAD Suite. Set `OSS_CAD_SUITE` to its folder.

## Tóm tắt

Bộ giảm độ rộng bus dữ liệu AXI: phía S rộng, phía M hẹp, có một top AXI4 và một top AXI3. Đã có đặc tả 0.4, RTL, testbench và SDC. Mô phỏng đạt 54/54 lượt, coverage dòng và nhánh đạt 100 %, độ sâu logic tối đa 9 tầng. Top AXI3 có bộ đệm một burst cho mỗi lane khi độ sâu interleave từ 2 trở lên, nên subordinate được phép chờ đủ burst rồi mới trả AWREADY. Chưa tổng hợp với thư viện cell, chưa phân tích timing, mới chứng minh formal cho giới hạn hàng đợi ghi AXI3, và kỹ sư chưa duyệt testcase và waveform.

License: Apache 2.0, see [LICENSE](LICENSE).
