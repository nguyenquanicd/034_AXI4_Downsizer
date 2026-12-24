# 034_AXI4_Downsizer

AXI data-width downsizer: an AXI subordinate of S bits drives an AXI manager of M bits, with M smaller than S (8 to 1024 bits, ratio 2 to 128). One top for AXI4, one for AXI3 with write data interleaving.

**Status:** specification 0.2 (draft) and RTL. Simulation, lint and logic-depth checks are done. Synthesis with a library, timing analysis, formal proof and the engineer review are not done. The fixes of BUG-001 to BUG-003 are confirmed, and these bugs close with the first commit, see the [bug report](spec/VLSIT_AXI4_DOWNSIZER_BUG_REPORT.md).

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
| Fault detection | 22 of 22 faults found |
| Logic depth, cells of at most 4 inputs | 8 levels in the default configurations, 9 at the largest parameters; limit 9 |
| Flops | 1,708 (AXI4 default), 1,920 (AXI3 default) |

**AXI3 limit:** with interleaved write data, the subordinate must not wait for a complete burst before it gives AWREADY (DEP-003 of the specification).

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
```

## Tóm tắt

Bộ giảm độ rộng bus dữ liệu AXI: phía S rộng, phía M hẹp, có một top AXI4 và một top AXI3. Đã có đặc tả 0.2, RTL, testbench và SDC. Mô phỏng đạt 54/54 lượt, độ sâu logic tối đa 9 tầng. Chưa tổng hợp với thư viện cell, chưa phân tích timing, chưa chứng minh formal, và kỹ sư chưa duyệt testcase và waveform.

License: Apache 2.0, see [LICENSE](LICENSE).
