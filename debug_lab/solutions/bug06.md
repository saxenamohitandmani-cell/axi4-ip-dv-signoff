# Bug 06 - FIXED bursts increment the address

**Where:** `rtl/axi4_mem_pkg.sv`

**Caught by:** SB_DATA in FIXED bursts (neighbouring words get overwritten).

**Root cause:** The BURST_FIXED case was removed from next_beat_addr(), so FIXED falls into the INCR default.

**How to get there:** Only FIXED fails -> burst-type decode. The written address sequence in the wave increments.

**Lesson:** Coverage note: without FIXED traffic this bug is invisible - one reason cg_legal.cp_burst must be closed.

**Fix:** `make bug_revert`
