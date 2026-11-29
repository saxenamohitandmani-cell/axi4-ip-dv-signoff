# Bug 15 - RVALID not reset

**Where:** `rtl/axi4_mem_rd_ctrl.sv`

**Caught by:** Questa: AXI_RST_SLAVE_VALID / AXI_X_VALIDS right after reset (RVALID is X). Verilator: passes (2-state simulation, X becomes 0).

**Root cause:** rvalid_q is missing from the reset branch.

**How to get there:** X-propagation: trace the X from the output back to the flop. Lesson: run at least the smoke suite on a 4-state simulator; 2-state tools hide reset bugs. Lint (Verilator) cannot see it either because the flop is still assigned.

**Fix:** `make bug_revert`
