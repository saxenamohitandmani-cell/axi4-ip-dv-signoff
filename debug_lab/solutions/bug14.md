# Bug 14 - Impossible constraint (wrong comparison operator)

**Where:** `tb/uvm/seq/axi4_base_seq.svh`, `rand_mem_item()`

**Caught by:** `UVM_FATAL [RAND] rand_mem_item: randomization failed` on the first random burst. Questa also prints the set of conflicting constraints.

**Root cause:** `id > knobs.id_max` instead of `id <= knobs.id_max`. With `id_max = 15` and a 4-bit ID there is no legal value, so every call fails.

**How to get there:** Read the solver message: Questa names the constraints involved. Re-run with the same seed. If the message is not enough, comment out the inline constraints one at a time until it solves. Knob values are printed at the top of every log, which helps when a knob makes constraints contradictory.

**Lesson:** Always check the return value of `randomize()`. A failed `randomize()` that is ignored leaves the old field values, and the test "passes" with stimulus that is not random at all.

**Fix:** `make bug_revert`
