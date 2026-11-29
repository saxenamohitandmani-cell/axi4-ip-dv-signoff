# Bug 16 - Reference model checks WRAP alignment against 4 bytes, not 2**size

**Where:** `tb/uvm/env/axi4_ref_model.svh`

**Caught by:** SB_BRESP/SB_RRESP: scoreboard expects SLVERR for halfword WRAP bursts starting at addr%4==2 - but the DUT returns OKAY.

**Root cause:** (t.addr % 4) instead of (t.addr % nbytes).

**How to get there:** Before 'fixing' the DUT, re-read the SPEC (3.3: WRAP start must be aligned to the transfer SIZE). The protocol checker (AXI_AW_WRAP_ALIGN) did NOT fire, so the stimulus was legal - the model is wrong.

**Lesson:** Lesson: about half of all verification failures are testbench bugs. Always decide 'DUT or TB?' from the spec, not from the scoreboard.

**Fix:** `make bug_revert`
