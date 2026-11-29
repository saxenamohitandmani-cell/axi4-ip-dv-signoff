# Bug 10 - DECERR reported as SLVERR

**Where:** `rtl/axi4_mem_pkg.sv, cause_to_resp()`

**Caught by:** WB_BRESP_MATCHES_CAUSE / scoreboard SB_BRESP 'expected DECERR'.

**Root cause:** CAUSE_DECODE maps to RESP_SLVERR.

**How to get there:** Response-type bugs: compare the scoreboard 'cause' with u_wr_ctrl.cause_q - here the cause is right, the encoding is wrong.

**Fix:** `make bug_revert`
