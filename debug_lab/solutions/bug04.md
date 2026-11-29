# Bug 04 - BID taken from the FIFO head instead of the latched ID

**Where:** `rtl/axi4_mem_wr_ctrl.sv`

**Caught by:** AXI_B_ID / smoke 'BID x expected y' / driver DRV_B 'no outstanding write with that ID'.

**Root cause:** assign b_id = aw_id (FIFO output, already the NEXT request) instead of id_q.

**How to get there:** Passes with one transaction in flight, fails with outstanding ones -> something reads state that has moved on. Compare bid with u_wr_ctrl.id_q and with aw_head in the wave.

**Lesson:** Lesson: 'passes single, fails pipelined' almost always means using a live signal instead of a registered copy.

**Fix:** `make bug_revert`
