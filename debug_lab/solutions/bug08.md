# Bug 08 - STATUS.SLVERR_SEEN is write-0-to-clear

**Where:** `rtl/axi4_mem_csr.sv`

**Caught by:** Smoke 'CSR[008]=3 expected 2' / CSR_CHK in axi4_csr_counters_seq.

**Root cause:** Clear condition uses !wdata[0] instead of wdata[0].

**How to get there:** Register bugs: re-read the access policy in the spec (W1C), then the field's write logic.

**Fix:** `make bug_revert`
