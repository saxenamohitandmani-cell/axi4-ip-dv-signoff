# Bug 11 - INCR always steps by 4 bytes

**Where:** `rtl/axi4_mem_pkg.sv, next_beat_addr()`

**Caught by:** SB_DATA in narrow INCR bursts (size 0/1).

**Root cause:** incr = aligned + 4 instead of aligned + 2**size.

**How to get there:** Full-width traffic passes -> size-dependent logic. Trace addr_q per beat for a byte burst: 0x300, 0x304, ... instead of 0x300, 0x301, ...

**Fix:** `make bug_revert`
