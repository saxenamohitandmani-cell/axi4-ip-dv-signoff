# Bug 03 - Byte lane 3 written with lane 2's enable

**Where:** `rtl/axi4_mem_ram.sv`

**Caught by:** SB_DATA on lane 3 only, mostly in narrow/strobe tests.

**Root cause:** Copy-paste: if (wbe[2]) mem[..][31:24] <= ... . Writes with wstrb=4'b1000 do nothing; writes with lane 2 corrupt lane 3.

**How to get there:** The scoreboard message gives the lane. Lane-specific -> look at the per-lane write logic. Bin the failures by lane (triage cluster) to see it is ALWAYS lane 3.

**Fix:** `make bug_revert`
