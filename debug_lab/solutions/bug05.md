# Bug 05 - Last R beat dropped while RREADY is low

**Where:** `rtl/axi4_mem_rd_ctrl.sv`

**Caught by:** AXI_R_STABLE fires on the last beat of a burst when RREADY is low.

**Root cause:** if (stage_free || done_q): once all beats are loaded, RVALID is cleared without waiting for the handshake.

**How to get there:** Fails only with back-pressure -> handshake logic. The assertion time + wave: RVALID falls while RREADY=0. The condition guarding the 'clear RVALID' branch is wrong.

**Fix:** `make bug_revert`
