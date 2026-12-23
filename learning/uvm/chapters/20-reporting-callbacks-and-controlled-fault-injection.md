# 20  Reporting, callbacks and controlled fault injection

[Previous](19-axi4-and-noc-checking-across-interfaces.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](21-reset-draining-and-end-of-test-races.md)

A useful report identifies where an error occurred and which transaction made it visible. Use a stable report ID, component path, time, address, direction, expected value, actual value and matching key. Keep full packet dumps on demand. Avoid printing every beat at default verbosity in long regressions.

```systemverilog
if (got !== expected)
  `uvm_error("READBACK", $sformatf(
    "port=%0d id=%0h addr=%08h expected=%08h got=%08h",
    port_id, id, addr, expected, got))
```

| Mechanism | Use it for | Boundary |
| --- | --- | --- |
| Factory override | Substituting a class at creation | Existing instances are unchanged |
| Configuration | Selecting parameters or policies | The class must consume the setting |
| Virtual method | A controlled specialization point | Requires an extension and dispatch |
| Callback | Injecting behavior at a published hook | The component must invoke the hook |
| Report catcher | Inspecting or altering a report before normal processing | Can hide real defects if matched too broadly |

**Callback lifecycle.** Define a callback class derived from uvm_callback with a virtual hook. Register the supported component/callback pairing. Add a callback object to the selected instance. Invoke the hook at a defined point in the driver. For fault injection, record the original intent, the altered operation and the expected checker ID. Remove or disable the callback when the experiment ends.

**Expected errors.** An error-injection test is meaningful when it detects exactly the intended failure and no unrelated ones. The runner keeps UVM errors visible. It checks process exit, severity totals, report IDs and transaction counts. Lab 5 must produce both READBACK and RAL_DATA. Either alone indicates missing detection.

Review [callbacks](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_callback-svh.html), [report objects](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_report_object-svh.html) and [report catchers](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_report_catcher-svh.html).

## Interview practice

**Q153 · How does verbosity differ from severity?**

<details>
<summary>Show answer</summary>

Severity conveys the importance of the event and influences report actions. Verbosity filters informational detail. Raising verbosity does not turn an error into informational output.

</details>

**Q154 · Should a mismatch always be fatal?**

<details>
<summary>Show answer</summary>

Use a fatal action when continuing would invalidate the run, such as missing connectivity. A recoverable comparison error can allow more evidence, with limits to avoid cascades.

</details>

**Q155 · When is a callback preferable to an override?**

<details>
<summary>Show answer</summary>

Use a published hook for localized or dynamically selected behavior. Use an override when the component’s implementation or state management needs deeper changes.

</details>

**Q156 · What can go wrong with a report catcher?**

<details>
<summary>Show answer</summary>

A broad severity downgrade can convert unexpected failures into passing regressions. Match exact context and ID, restrict the interval and verify expected counts.

</details>

**Q157 · How do you reduce log volume without losing debugability?**

<details>
<summary>Show answer</summary>

Keep structured IDs and summary counters, gate verbose dumps, record a small context window and rerun the failing seed with scoped diagnostics.

</details>

**Q158 · How do you prevent the reference model from copying a fault?**

<details>
<summary>Show answer</summary>

Apply the mutation after preserving intent. Predict from the appropriate trusted boundary and check the relationship between original intent and the mutated pins.

</details>

**Q159 · Why can a process exit code of zero accompany a failed UVM test?**

<details>
<summary>Show answer</summary>

A simulation may finish normally after logging errors. The regression must evaluate UVM severities, expected reports, completion and tool status.

</details>

**Q160 · What is the risk of expensive formatting in every transaction?**

<details>
<summary>Show answer</summary>

String creation and formatting can dominate runtime. Use report macros and verbosity guards so unused detailed diagnostics are not computed on the hot path.

</details>

---

[Previous](19-axi4-and-noc-checking-across-interfaces.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](21-reset-draining-and-end-of-test-races.md)
