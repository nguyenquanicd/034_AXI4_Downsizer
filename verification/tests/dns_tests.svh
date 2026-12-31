// Testcases TEST-001 to TEST-019 of the test plan (specification section 15.2). Included by env/tb_dns.sv.
// TEST-020 is in tests/tb_dns_split.sv. Each testcase is independent: run one with +TEST=<number>.
//
// Common to all testcases
//   Setup        : reset, then batch_begin clears the models and draws new address pages, IDs and side attributes.
//   Method       : manager and subordinate models, byte scoreboard and expected-burst queues from dns_ref_pkg, protocol
//                  assertions on both sides, bind checks. Expected values come from the specification, not from the RTL.
//   Deadline     : a batch without progress for 5000 cycles fails C19 and ends the run.
//   Replay       : python tests/run_sim.py one <config> --test <number> --seed <n> [--vcd <file>]
//   Evidence     : sim/results/regression.txt, waveforms_tests/<test>.vcd, sim/results/mutants.txt
//   Check table  : C01..C26 in env/tb_dns.sv; every testcase needs at least five active checks.

  // TEST-001, priority high: aligned INCR writes. Target defect: wrong length conversion or WLAST.
  //   Trace: REQ-FUNC-002, 004, 013. Sequence: writes of 1 to 16 beats at full size, back to back.
  //   Checks: C01 one burst with the converted length, C03 slots in order, C04 WLAST, C05, C11, C12, C13, C18, C19.
  task automatic test_001();
    batch_begin(); knobs(100);
    for (int n = 0; n < 16; n++) if ((n + 1) * SB <= 4096) add(1, 0, 0, n, LS, INCR, 0);
    batch_end();
  endtask

  // TEST-002, priority high: unaligned INCR writes. Target defect: wrong first slot, or a slot without strobes is dropped.
  //   Trace: REQ-FUNC-004, 012, 013, DEC-010. Sequence: every start slot, unaligned byte, 1 to 3 beats, sparse strobes.
  //   Checks: C01 shorter first burst, C03 also for empty slots, C04, C05, C11, C13, C18, C19.
  task automatic test_002();
    for (int m = 1; m <= 2; m++) begin
      batch_begin(); knobs(100); strb_mode = m;
      for (int k = 0; k < RATIO; k++)
        for (int n = 0; n < 3; n++) add(1, 0, k * MB + rr(MB), n, (n == 2 && LS - 1 > LM) ? LS - 1 : LS, INCR, 0);
      batch_end();
    end
  endtask

  // TEST-003, priority high: WRAP that stays one burst. Target defect: WRAP converted to INCR, wrong start slot.
  //   Trace: REQ-FUNC-005. Sequence: every size above the narrow bus, 2 to 16 beats, every start beat, reads and writes.
  //   Checks: C01 and C02 type WRAP and same address, C03, C04, C07, C09, C10, C11, C18, C19.
  task automatic test_003();
    batch_begin(); knobs(100); strb_mode = 1;
    for (int z = LM + 1; z <= LS; z++)
      for (int b = 2; b <= 16; b *= 2)
        if ((b << z) / MB <= 16) for (int s = 0; s < b; s++) add2(0, (rr(8) * b + s) << z, b - 1, z, WRAP, 0);
    batch_end();
  endtask

  // TEST-004, priority high: FIXED. Target defect: a FIXED request is merged or repeated with a wrong count.
  //   Trace: REQ-FUNC-007. Sequence: 1 to 16 beats, aligned and unaligned, full size and the size above the narrow bus.
  //   Checks: C01 and C02 one INCR burst for each beat, C03, C04, C07, C08, C10, C11, C12, C18, C19.
  task automatic test_004();
    batch_begin(); knobs(100);
    for (int b = 1; b <= 16; b++) begin
      add2(0, b * SB, b - 1, LS, FIXED, 0);
      add2(0, b * SB + 1 + rr(SB - 1), b - 1, LS, FIXED, 0);
      add2(0, b * SB + rr(SB), b - 1, LM + 1, FIXED, 0);
    end
    batch_end();
  endtask

  // TEST-005, priority high: pass-through writes. Target defect: an attribute is changed or the wrong slot is selected.
  //   Trace: REQ-FUNC-002, 003, 012. Sequence: every size up to the narrow bus, every type, every start slot.
  //   Checks: C01 attributes unchanged, C03 one beat for each beat, C04, C05, C11, C13, C18, C19.
  task automatic test_005();
    batch_begin(); knobs(100); strb_mode = 1;
    for (int z = 0; z <= LM; z++)
      for (int k = 0; k < RATIO; k += (RATIO > 16) ? RATIO / 16 : 1) begin
        add(1, 0, k * MB + rr(MB), rr(16), z, INCR, 0);
        add(1, 0, k * MB + rr(MB), rr(16), z, FIXED, 0);
        add(1, 0, ((k * MB + rr(MB)) >> z) << z, (2 << rr(4)) - 1, z, WRAP, 0);
      end
    batch_end();
  endtask

  // TEST-006, priority high: long INCR. Target defect: wrong cut at the longest burst.
  //   Trace: REQ-FUNC-004, 008, 016. Sequence: requests of LMAX-1, LMAX, LMAX+1 and 4*LMAX narrow beats (LMAX is 256 in
  //   AXI4 and 16 in AXI3), as far as the 4KB limit and the length limit allow, then the longest legal request.
  //   Checks: C01 and C02 full bursts and the rest, C03, C04, C07, C10, C11, C12, C18, C19.
  task automatic test_006();
    int t, bl, st;
    batch_begin(); knobs(100);
    for (int j = 0; j < 4; j++) begin
      t  = (j == 0) ? LMAX - 1 : (j == 1) ? LMAX : (j == 2) ? LMAX + 1 : 4 * LMAX;
      bl = (t + RATIO - 1) / RATIO;
      st = bl * RATIO - t;
      if (bl * SB <= 4096 && bl <= LMAX) add2(0, st * MB, bl - 1, LS, INCR, 0);
    end
    bl = (4096 / SB > LMAX) ? LMAX : 4096 / SB;
    add2(0, 0, bl - 1, LS, INCR, 0);
    add2(0, 4096 - bl * SB + 1, bl - 1, LS, INCR, 0);
    batch_end();
  endtask

  // TEST-007, priority high: WRAP above 16 narrow beats. Target defect: wrong end of the first or start of the second segment.
  //   Trace: REQ-FUNC-006. Sequence: every size and length with more than 16 narrow beats, every start beat.
  //   Checks: C01 and C02 one or two INCR segments, C03, C04, C07, C10, C11, C12, C18, C19.
  task automatic test_007();
    batch_begin(); knobs(100); strb_mode = 1;
    for (int z = LM + 1; z <= LS; z++)
      for (int b = 2; b <= 16; b *= 2)
        if ((b << z) / MB > 16) for (int s = 0; s < b; s += (RATIO > 16 && b == 16) ? 3 : 1) add2(0, (rr(2) * b + s) << z, b - 1, z, WRAP, 0);
    if (wgen == 0) add2(0, SB, 15, LS, INCR, 0);     // a ratio of 2 has no such WRAP: only the baseline runs
    batch_end();
  endtask

  // TEST-008, priority high: pass-through reads. Target defect: data in the wrong slot, old data in the other slots.
  //   Trace: REQ-FUNC-003, 012, 016. Sequence: every size up to the narrow bus, every type, every start slot.
  //   Checks: C02, C07 bytes in their lanes, C08 other slots 0, C09, C10, C16, C17, C19.
  task automatic test_008();
    batch_begin(); knobs(100);
    for (int z = 0; z <= LM; z++)
      for (int k = 0; k < RATIO; k += (RATIO > 16) ? RATIO / 16 : 1) begin
        add(0, 0, k * MB + rr(MB), rr(16), z, INCR, 0);
        add(0, 0, k * MB + rr(MB), rr(16), z, FIXED, 0);
        add(0, 0, ((k * MB + rr(MB)) >> z) << z, (2 << rr(4)) - 1, z, WRAP, 0);
      end
    batch_end();
  endtask

  // TEST-009, priority high: W before AW and long stalls. Target defect: lost beat, W waits for AWREADY, payload moves.
  //   Trace: REQ-FUNC-014, 015, REQ-IF-002. Sequence: W 20 cycles before AW; W of each write before its late AW; AWREADY only after the last W beat; then one
  //   run for each channel with 90 percent stalls; then all channels with 70 percent stalls.
  //   Checks: C05, C13 no beat accepted early, C01 to C04, C07 to C12, C18, C19, AXI-01 to AXI-10 stability.
  task automatic test_009();
    for (int j = 0; j < 10; j++) begin
      batch_begin(); knobs(100); strb_mode = 1;
      case (j)
        0: begin w_early = 1; aw_at = cyc + 25; end
        1: aw_after_w = 1;
        2: p_mawr = 10;
        3: p_mwr = 10;
        4: p_sbr = 10;
        5: p_marr = 10;
        6: p_srr = 10;
        7: begin p_mb = 10; p_mr = 10; end
        8: begin w_early = 1; p_awv = 15; end
        default: begin p_mawr = 30; p_mwr = 30; p_sbr = 30; p_marr = 30; p_srr = 30; p_awv = 30; p_wv = 30; p_mb = 30; p_mr = 30; end
      endcase
      for (int n = 0; n < 8; n++) add2(0, rr(1024), rr(4), rr(LS + 1), INCR, 0);
      if (j == 4) for (int n = 0; n < 24; n++) add2(0, rr(1024), 0, 0, INCR, 0);     // short writes fill the B path
      batch_end();
    end
  endtask

  // TEST-010, priority high: exclusive and locked accesses. Target defect: lock kept on a split access, or lost.
  //   Trace: REQ-FUNC-011, DEC-007. Sequence: read and write pairs of 1 to 128 bytes, all sizes, INCR and WRAP, single
  //   FIXED; AXI3 locked accesses (value 2) that are split and not split.
  //   Checks: C01 and C02 lock value, C09 and C11 EXOKAY only when every part has it, C03, C04, C07, C10, C18, C19.
  task automatic test_010();
    batch_begin(); knobs(100);
    for (int z = 0; z <= LS; z++)
      for (int b = 1; b <= 16; b *= 2)
        if ((b << z) <= 128) begin
          add2(0, rr(4) * (b << z), b - 1, z, INCR, 1);
          if (b > 1) add2(0, rr(4) * (b << z), b - 1, z, WRAP, 1);
          else add2(0, rr(4) << z, 0, z, FIXED, 1);
        end
    if (AXI3) for (int b = 1; b <= 16; b *= 2) begin
      add2(0, 0, b - 1, LS, INCR, 2);
      add2(0, 0, b - 1, 0, INCR, 2);
      add2(0, 0, 1, LS, FIXED, 2);
    end
    batch_end();
  endtask

  // TEST-011, priority high: ID rule and depth. Target defect: another ID overtakes, or the depth is exceeded.
  //   Trace: REQ-FUNC-019, 020, REQ-PARAM-003. Sequence: more requests of one ID than the depth while the subordinate
  //   holds B and R, then another ID, then alternating IDs.
  //   Checks: C14 to C17 limits, C26 the depth is reached, C01, C02 order, C11, C12, C19.
  task automatic test_011();
    int x;
    batch_begin(); knobs(100); hold_b = 1; hold_r = 1;
    for (int n = 0; n < WR_DEPTH + RD_DEPTH; n++) add2(0, n * SB, 0, LS, INCR, 0);
    for (int n = 0; n < 12; n++) add2(1 + (n % (NID - 1)), n * SB, n % 2, LS, INCR, 0);
    stop = 0;
    repeat (400 + 20 * RATIO) @(posedge clk);
    x = (RATIO > LMAX) ? RATIO / LMAX : 1;          // narrow bursts of one write
    x = (BD + x - 1) / x;                           // writes with at least one burst below the limit BD
    #1 chk(26, max_w == ((WR_DEPTH < x) ? WR_DEPTH : x), $sformatf("write depth reached: %0d", max_w));
    chk(26, max_r == RD_DEPTH, $sformatf("read depth reached: %0d", max_r));
    chk(19, w_done == 0 && r_done == 0, "a transaction ends while the subordinate holds the responses");
    hold_b = 0; hold_r = 0;
    batch_end();
  endtask

  // TEST-012, priority high: response merge. Target defect: wrong priority, or an early end after an error.
  //   Trace: REQ-FUNC-016, 018, REQ-ERR-001 to 003. Sequence: all 16 pairs of codes in one S-side R beat of two parts and
  //   in one write of two bursts; then one error in every slot position; EXOKAY is driven here also without a lock.
  //   Checks: C09, C11 merged code, C12 one B, C07, C10 all beats arrive, C01 to C04, C19.
  task automatic test_012();
    batch_begin(); knobs(100);
    for (int a = 0; a < 4; a++) for (int b = 0; b < 4; b++) begin
      add2(0, 4 << LM, 0, LM + 1, INCR, 0);
      rs_script.push_back(a); rs_script.push_back(b);
      add(1, 0, 4 << LM, 1, LM + 1, FIXED, 0);
      bs_script.push_back(b); bs_script.push_back(a); bs_script.push_back(b);
    end
    for (int e = 2; e < 4; e++) for (int p = 0; p < RATIO; p++) begin
      add(0, 0, 0, 1, LS, INCR, 0);
      for (int k = 0; k < 2 * RATIO; k++) rs_script.push_back(k == p ? e : (k == RATIO + p ? 5 - e : 0));
    end
    batch_end();
  endtask

  // TEST-013, priority high (AXI3 only): write interleaving. Target defect: beat to the wrong lane, wrong order of first beats.
  //   Trace: REQ-FUNC-008, 021 to 023, REQ-PARAM-005. Sequence: one to IL_DEPTH streams, W before AW, each while
  //   the subordinate holds B; AWREADY only after the complete burst (BUG-004); more IDs than lanes while B is held;
  //   all lanes at the burst depth; long WRAP back to back and random writes with all IDs equally often.
  //   Checks: C03 data of the stream, C06 order of first beats, C25 lane limit, C26 all lanes used, C01, C04, C05, C11, C18, C19.
  task automatic test_013();
    int n_id;                                        // streams in flight together
    if (!AXI3) return;
    for (int s = 1; s <= ((IL_DEPTH < NID) ? IL_DEPTH : NID); s++) begin
      batch_begin(); knobs(100); strb_mode = 1; w_early = 1; p_mwr = (s % 2 == 0) ? 60 : 100;
      hold_b = 1;                                    // no lane is free again before all streams are in flight
      // The first write of each stream stays within the burst depth BD, else its lane stops before the next stream starts.
      for (int n = 0; n < 8 * s; n++) add(1, n % s, rr(512), (RATIO > LMAX && n < s) ? 0 : 1 + rr(6), LS, INCR, 0);
      stop = 0;
      repeat (300 + 40 * RATIO) @(posedge clk);
      #1 chk(26, max_ids == s, $sformatf("%0d streams, %0d IDs in flight", s, max_ids));
      hold_b = 0;
      batch_end();
    end
    for (int s = 2; s <= ((IL_DEPTH < NID) ? IL_DEPTH : NID); s++) begin   // BUG-004: AWREADY after the complete burst
      batch_begin(); knobs(100); strb_mode = 1; aw_after_w = 1;
      for (int n = 0; n < 8 * s; n++) add(1, n % s, rr(512), 1 + rr(6), LS, INCR, 0);
      batch_end();
    end
    batch_begin(); knobs(100); hold_b = 1;
    for (int n = 0; n < 4 * NID; n++) add(1, n % NID, rr(512), (RATIO > LMAX) ? 0 : rr(4), LS, INCR, 0);   // below the burst depth
    stop = 0;
    repeat (300 + 40 * RATIO) @(posedge clk);
    #1 chk(19, w_done == 0, "a write ends while the subordinate holds B");
    hold_b = 0;
    batch_end();
    // Every lane at the burst depth. Target defect: a burst that waits for the full response queue is lost or sent too
    // early. Each stream sends one FIXED write of BD bursts, then one write whose burst must wait for a response.
    n_id = (IL_DEPTH < NID) ? IL_DEPTH : NID;
    if (RATIO <= LMAX && BD <= 16) begin
      batch_begin(); knobs(100); strb_mode = 1; w_early = 1; hold_b = 1;
      for (int n = 0; n < n_id; n++) add(1, n, SB, BD - 1, LS, FIXED, 0);
      for (int n = 0; n < n_id; n++) add(1, n, 4 * SB, 0, LS, INCR, 0);
      stop = 0;
      repeat (300 + 40 * RATIO * n_id) @(posedge clk);
      #1 for (int k = 0; k < n_id; k++) chk(26, aca[k] == BD, $sformatf("stream %0d: %0d bursts accepted, burst depth %0d", k, aca[k], BD));
      hold_b = 0;
      batch_end();
    end
    // Requests without data. Target defect: a request is lost when the lane holds as many requests as it can take.
    batch_begin(); knobs(100); strb_mode = 1; w_at = cyc + 80;
    for (int n = 0; n < 3 * WR_DEPTH; n++) add(1, 0, rr(512), rr(3), LS, INCR, 0);
    batch_end();
    // Long WRAP writes back to back in every lane. Target defect: the second segment uses the base of the next request or
    // of another lane.
    for (int j = 0; j < 2; j++) begin
      batch_begin(); knobs(100); strb_mode = 1; w_early = 1; p_mb = (j == 0) ? 100 : 20;
      for (int n = 0; n < 6 * n_id; n++) add(1, n % n_id, (1 + rr(15)) << LS, 15, LS, WRAP, 0);
      batch_end();
    end
    // Random writes with all IDs equally often. Slow responses keep all lanes in use; errors and exclusive accesses are on.
    for (int j = 0; j < 3; j++) begin
      batch_begin();
      if (j == 0) begin knobs(100); w_early = 1; p_mb = 15; strb_mode = 1; err_pct = 15; end
      else knobs_rnd();
      for (int i = 0; i < ntx; i++) add_rnd(1, (j == 0) ? i % NID : rr(NID));
      batch_end();
    end
  endtask

  // TEST-014, priority high: reset. Target defect: output not 0, READY too early, old transaction after the reset.
  //   Trace: REQ-IF-004, REQ-RESET-001, 002. Sequence: random traffic, reset at a random time, short clean batch; repeated.
  //   Checks: C20, C21, then C01 to C05, C07 to C13, C18, C19 on the traffic after the reset.
  task automatic test_014();
    for (int j = 0; j < 6; j++) begin
      batch_begin(); knobs_rnd();
      for (int i = 0; i < 20; i++) begin add_rnd(1, rr(NID)); add_rnd(0, rr(NID)); end
      stop = 0;
      repeat (15 + rr(200)) @(posedge clk);
      do_reset(1);
      batch_begin(); knobs(100);
      for (int i = 0; i < 3; i++) add2(i % NID, i * SB, 1, LS, INCR, 0);
      batch_end();
    end
  endtask

  // TEST-015, priority high: latency and throughput. Target defect: a bubble between beats, bursts or transactions.
  //   Trace: REQ-PERF-001 to 003. Sequence: one write, one read, then six bursts of 16 beats without stalls.
  //   Checks: C23, C24, C01 to C05, C07, C11, C18, C19.
  task automatic test_015();
    timing();
  endtask

  // TEST-016, priority medium: parameter extremes. Target defect: width or index error outside the default build.
  //   Trace: REQ-PARAM-001 to 005. Sequence: random traffic; the value is in the configuration that runs it.
  //   Checks: C01 to C05, C07 to C13, C18, C19.
  task automatic test_016();
    random_batch(ntx / 3 + 1);
  endtask

  // TEST-017, priority medium: slices off. Target defect: a slice changes the function, or the latency is wrong.
  //   Trace: REQ-IF-005, REQ-PERF-003. Sequence: timing of TEST-015, then random traffic, in a build with slices off.
  //   Checks: C23, C24, C01 to C05, C07 to C13, C18, C19.
  task automatic test_017();
    if (AW_EN + W_EN + B_EN + AR_EN + R_EN == 5) return;
    timing();
    random_batch(ntx / 3 + 1);
  endtask

  // TEST-018, priority high: random traffic of all types with stalls, errors, wrong S-side WLAST and wrong M-side RLAST.
  //   Trace: REQ-FUNC-001, 009, 010, 017, REQ-VER-001, 002. Sequence: four batches with new random knobs.
  //   Checks: all of C01 to C18 that apply to the profile, C19, all protocol assertions.
  task automatic test_018();
    for (int j = 0; j < 4; j++) random_batch(ntx);
  endtask

  // TEST-019, priority medium (all slices on): no combinational path. Target defect: an output follows an input.
  //   Trace: REQ-IF-003. Sequence: random traffic; between two clock edges every input is inverted for 1 ns.
  //   Checks: C22 in every cycle, and C01 to C05, C07 to C13, C18, C19 because the traffic must stay correct.
  task automatic test_019();
    if (AW_EN + W_EN + B_EN + AR_EN + R_EN != 5) return;
    batch_begin(); knobs(70); glitch_en = 1;
    for (int i = 0; i < 40; i++) begin add_rnd(1, rr(NID)); add_rnd(0, rr(NID)); end
    batch_end();
    glitch_en = 0;
  endtask

  task automatic run_test(input int t);
    case (t)
      1: test_001();    2: test_002();    3: test_003();    4: test_004();    5: test_005();
      6: test_006();    7: test_007();    8: test_008();    9: test_009();   10: test_010();
     11: test_011();   12: test_012();   13: test_013();   14: test_014();   15: test_015();
     16: test_016();   17: test_017();   18: test_018();   default: test_019();
    endcase
  endtask
