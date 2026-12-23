# 17  Desired value, mirror, hardware and side effects

[Previous](16-register-abstraction-layer-from-scratch.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](18-read-apb-waveforms-like-a-verification-engineer.md)

Keep three values separate. The **desired value** is what the model wants a register to contain under its field policies. The **mirror** is what the model believes is present. The **hardware value** is the DUT state. They may legitimately differ during staged writes, hardware updates or broken prediction.

| Operation | Physical access | Typical effect |
| --- | --- | --- |
| `set(v)` | None | Adjust desired value using field access semantics |
| `get()` | None | Return desired value |
| `get_mirrored_value()` | None | Return model’s current prediction |
| `update(status)` | Conditional | Write when the model indicates an update is needed |
| `write` or `read` | Chosen access path | Perform the operation and return status |
| `mirror(status,UVM_CHECK)` | Read | Compare enabled fields against prior prediction and refresh the model |
| `predict` | None | Apply a specified prediction to model state |
| `reset()` on the model | None | Restore modeled reset values for the specified reset kind |

## Follow a failed readback

In Lab 5, write 0xD6. The successful bus status permits auto-prediction of 0xD6. A faulty implementation discards bit 7, storing 0x56. The next ordinary read returns 0x56 and refreshes the mirror to 0x56. Comparing read data with that refreshed mirror would pass. Save the independent expected result before reading, or use an appropriate checked mirror operation. The supplied test checks against the known value and an independent bus scoreboard.

**Two prediction paths.** For map-driven accesses, auto-prediction is convenient. For traffic originating outside RAL, connect a typed uvm_reg_predictor to the bus monitor, set its map and adapter, and turn off automatic prediction for that same stream. Wait for the predictor to consume the relevant access before using the mirror. A hardware-only update still requires an observation or a modeling policy.

```systemverilog
model.default_map.set_auto_predict(0);
predictor.map     = model.default_map;
predictor.adapter = adapter;
agent.mon.ap.connect(predictor.bus_in);
```

**Side effects.** For an eight-bit W1C field with old value 0x0F, writing 0x05 clears the selected ones and leaves 0x0A. W0C on the same values leaves 0x05. Add byte masks and explicit hardware-versus-software priority when supported. Backdoor peek and poke give raw access semantics, while backdoor read and write can model access-policy effects. Check HDL paths and simulator access support.

See [register field policy](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/reg/uvm_reg_field-svh.html), [explicit prediction](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/reg/uvm_reg_predictor-svh.html) and [register methods](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/reg/uvm_reg-svh.html).

**Plan the standard register tests.** A uvm_reg_hw_reset_seq checks readable reset values. Ensure the bench actually drives reset and waits for the DUT. A uvm_reg_bit_bash_seq exercises individual bits according to modeled access policies. Qualify volatile fields, destructive reads and protected accesses before enabling it. A uvm_reg_access_seq can compare frontdoor and backdoor behavior when valid HDL paths exist. These are separate extensions beyond the lab configuration.

**Wide-register exercise.** A 64-bit register at byte offset 0x20 sits on a 32-bit little-endian, byte-addressed bus. For a conventional contiguous map, the low word is at 0x20 and the high word at 0x24. When the device updates between reads the combined value can be inconsistent. Check the required latch or retry protocol. Address layout alone does not specify atomicity.

## Interview practice

**Q129 · Can get read the hardware?**

<details>
<summary>Show answer</summary>

No. It returns the desired model value. Use a physical read or suitable backdoor operation to observe hardware, then check status.

</details>

**Q130 · When can update skip a necessary hardware write?**

<details>
<summary>Show answer</summary>

When the mirror incorrectly agrees with desired state. A lost hardware update or stale prediction can make the model believe there is nothing to do.

</details>

**Q131 · Why not enable both prediction paths on the same traffic?**

<details>
<summary>Show answer</summary>

A second application can duplicate side effects or callback activity and create order-dependent results. Choose one authoritative path per observed operation.

</details>

**Q132 · How should a self-clearing bit be modeled?**

<details>
<summary>Show answer</summary>

Mark volatility according to the specification, model the allowed clear event or latency, and use a dedicated assertion or timed read check. Volatile metadata alone cannot predict the clearing edge.

</details>

**Q133 · What does calling model.reset do to the DUT?**

<details>
<summary>Show answer</summary>

It updates model state only. Drive hardware reset separately and align the mirror with reset release and any initialization transactions.

</details>

**Q134 · How do you verify read-clear fields?**

<details>
<summary>Show answer</summary>

Predict the value returned before the side effect. Apply the clear at the defined qualifying read event, then check a subsequent observation. Account for simultaneous hardware updates.

</details>

**Q135 · Why can a register bit-bash test give false failures?**

<details>
<summary>Show answer</summary>

Write restrictions, volatile hardware, locks, reserved fields and read side effects can violate the generic test’s assumptions. Review exclusions and supply targeted tests.

</details>

**Q136 · How would you debug a mismatch after a non-RAL write?**

<details>
<summary>Show answer</summary>

Trace the monitor’s completed bus item to predictor.bus_in. Check address mapping, byte enables, status, register lookup, policy and update order. Auto-prediction alone cannot observe arbitrary external traffic.

</details>

---

[Previous](16-register-abstraction-layer-from-scratch.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](18-read-apb-waveforms-like-a-verification-engineer.md)
