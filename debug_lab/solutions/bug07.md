# Bug 07 - FIFO never reports full -> overflow overwrites requests

**Where:** `rtl/axi4_mem_fifo.sv`

**Caught by:** WB_AW_COUNT_RANGE / WB_AR_COUNT_RANGE (white-box). Without white-box SVA: lost B/R responses -> AXI_LIVE_BVALID or scoreboard EOT 'never got a B response' - a HANG.

**Root cause:** full = (wptr - rptr) > DEPTH can never be true, so AWREADY stays high and the 5th request overwrites the oldest.

**How to get there:** The white-box assertion fires at the exact cycle of the overflow - hundreds of cycles before the black-box symptom. Without it: find the oldest outstanding transaction that never completed and look at the FIFO when it was accepted.

**Lesson:** This is the reason white-box assertions exist: they turn a hang into a one-line error at the root cause.

**Fix:** `make bug_revert`
