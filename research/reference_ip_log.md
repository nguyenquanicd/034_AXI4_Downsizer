# Reference IP log

Read on 2026-12-24. Only ideas and behavior were compared. No code was copied and no source was downloaded into this repository.

| IP | License | Evidence | What was learned |
|---|---|---|---|
| [PULP axi_dw_downsizer](https://raw.githubusercontent.com/pulp-platform/axi/master/src/axi_dw_downsizer.sv) | SHL-0.51 | [Repository](https://github.com/pulp-platform/axi) states tests with simulators and synthesis tools; [paper](https://arxiv.org/abs/2009.05334). No tapeout statement was found for this module | INCR conversion with a split at 256. Multi-beat FIXED and WRAP get SLVERR. RRESP for each beat |
| [verilog-axi axi_adapter](https://github.com/alexforencich/verilog-axi) | MIT | Public tests; marked as deprecated by its author | One transaction at a time. The last non-zero response wins, so the priority is not fixed |
| [AMD AXI Interconnect PG059, AXI Downsizer](https://docs.amd.com/r/en-US/pg059-axi-interconnect/AXI-Downsizer) | Commercial | Product guide | Pass-through when the size fits; lock cleared after a split; worst response reported |
| [AMD SmartConnect PG247](https://docs.amd.com/r/en-US/pg247-smartconnect/AXI-SmartConnect-Core-Limitations) | Commercial | Product guide | WRAP converted to INCR; FIXED not supported |
| [Arm NIC-301](https://www.manualsdir.com/manuals/44250/arm-amba-nic-301.html?page=29) | Commercial | Technical manual on a third-party site | Exclusive flag dropped after a split; DECERR above SLVERR above OKAY |
| [Intel Platform Designer](https://www.intel.com/content/www/us/en/docs/programmable/683609/22-4/axi-wide-to-narrow-adaptation.html) | Commercial | Only a search summary could be read, the page did not load | WRAP converted to INCR bursts |
| [Arm community, FIXED burst to a narrow slave](https://community.arm.com/developer/ip-products/system/f/soc-design-forum/44140/axi-fixed-burst-to-a-slave-with-narrow-data-width) | Forum | Discussion | Each FIXED beat becomes one INCR burst |

A search in Chinese found no article with an implementation that could be used.

## Differences of this IP

- WRAP and FIXED are supported in full.
- The IP stays in order with one ID at a time and needs no reorder buffer.
- AXI3 write data interleaving is supported. None of the converters above documents it.

## Protocol sources

- AXI3 and AXI4: Arm IHI 0022H.c, read from a local PDF copy that is not part of this repository.
- AXI3 write interleaving: see `014_AXI4_Upsizer/research/axi3_write_interleave_source.md`.
