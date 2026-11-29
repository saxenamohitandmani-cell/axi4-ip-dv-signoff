# Bug 13 - Driver drops AWVALID without waiting for AWREADY

**Where:** `tb/uvm/agent/axi4_driver.svh`

**Caught by:** AXI_AW_STABLE (protocol checker) - a MASTER-side rule fires.

**Root cause:** The wait-for-ready loop was removed.

**How to get there:** The checker tells you which side broke the rule. VALID must stay high until the handshake (AXI A3.2.1).

**Fix:** `make bug_revert`
