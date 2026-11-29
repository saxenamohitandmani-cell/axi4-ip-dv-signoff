# Bug 12 - Monitor samples W data without WREADY

**Where:** `tb/uvm/agent/axi4_monitor.svh`

**Caught by:** SB_DATA mismatches, or 'B handshake matches no complete outstanding write', ONLY with W back-pressure. The waveform shows the DUT behaving correctly.

**Root cause:** sample_w() records a beat whenever WVALID is high, so a stalled beat is recorded several times.

**How to get there:** Rule: when the scoreboard and the waveform disagree, suspect the TB. Count W handshakes in the wave vs. beats in the monitor's item (UVM_HIGH print). A monitor must only act on VALID && READY.

**Fix:** `make bug_revert`
