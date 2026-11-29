# Bug 09 - Counter increment beats CNT_CLR

**Where:** `rtl/axi4_mem_csr.sv`

**Caught by:** WB_CNT_CLR_PRIORITY - but ONLY if CNT_CLR and a read completion happen in the same cycle (cover WB_COV_CLR_WITH_INCR). Smoke never hits it.

**Root cause:** Priority of the if/else is reversed for RD_CNT.

**How to get there:** Hard because it needs a rare corner: check whether WB_COV_CLR_WITH_INCR was ever hit. If not, the regression could not have found it - write a test that issues CTRL.CNT_CLR while long reads complete.

**Lesson:** Lesson 1: a passing regression means nothing for scenarios that coverage says never happened. Lesson 2: the first version of the white-box SVA allowed either outcome - assertions need review too.

**Fix:** `make bug_revert`
