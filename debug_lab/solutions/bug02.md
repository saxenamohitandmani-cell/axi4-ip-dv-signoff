# Bug 02 - RLAST one beat early

**Where:** `rtl/axi4_mem_rd_ctrl.sv`

**Caught by:** AXI_R_LAST (protocol checker) / smoke 'RLAST=0 on beat ...' / monitor MON_R.

**Root cause:** rlast_q <= (beat_q == len_q - 1). For len 0 it wraps to 255 - single-beat reads never get RLAST.

**How to get there:** The protocol checker names the rule; the wave shows RLAST asserted with beat index len-1. Classic off-by-one: check every '== len' comparison in the controller.

**Fix:** `make bug_revert`
