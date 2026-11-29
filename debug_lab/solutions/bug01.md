# Bug 01 - WRAP boundary computed from LEN instead of LEN+1

**Where:** `rtl/axi4_mem_pkg.sv, next_beat_addr()`

**Caught by:** Smoke T4 / scoreboard SB_DATA on WRAP bursts that start mid-window.

**Root cause:** wrap_mask = (len << size) - 1 instead of ((len+1) << size) - 1. For a 4-beat x 4 B burst the window must be 16 B; the bug makes it 12 B - 1 = 0xB, which is not even a power-of-two mask.

**How to get there:** Filter the failing bursts: only WRAP fail; INCR/FIXED pass -> address arithmetic. Put u_wr_ctrl.addr_q in the wave for one failing burst and compute the expected sequence by hand (spec 3.3).

**Lesson:** Formal (FV_DATA) also finds it within ~8 cycles.

**Fix:** `make bug_revert`
