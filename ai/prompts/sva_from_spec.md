# Prompt: draft SVA from a spec paragraph

Write SystemVerilog concurrent assertions for the requirement below.
Rules: one property per requirement sentence; label = RULE_ID; use |-> or |=> with
$stable/$past only (no long sequences); disable iff (!rst_n); a matching cover property
for each assertion; use ONLY these port names: <list ports>.
Then list any part of the requirement that cannot be checked from these ports alone.

## Requirement
<paste spec text>
