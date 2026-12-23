# 14  Functional coverage and assertions

[Previous](13-scoreboards-for-in-order-and-out-of-order-traffic.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](15-virtual-sequences-and-concurrency.md)

Functional coverage measures specified scenarios. Assertions detect violations over time. A scoreboard compares predicted and actual behavior. Code coverage highlights implementation structures that executed. Use them together. A hit for a failed data comparison still tells you a scenario occurred. It cannot demonstrate that the result was correct.

**Sampling rule.** For the APB lab sample exactly once when reset is released and sel, enable and ready are all high. First classify an observed access by target, direction and error. Pin activity during setup and wait is valuable for latency measurement, but counting those cycles as transactions inflates coverage.

```systemverilog
covergroup apb_wait_cg with function sample(bit wr, int unsigned waits);
  option.per_instance = 1;
  direction: coverpoint wr;
  latency: coverpoint waits {
    bins zero = {0}; bins one = {1}; bins longer = {[2:8]};
  }
  direction_x_latency: cross direction, latency;
endgroup
```

This reusable example describes a broader interface. The lab DUT always inserts exactly one wait, so the zero and longer bins need other configurations or a different requirement. The executable coverage exercise uses a trace-based event count with explicit goals. It does not rely on a simulator covergroup database.

## Coverage growth across the labs

The exercise defines 12 target/direction/result combinations. CTRL has successful read and write, FIFO has both success and rejection for each direction, COUNT has successful read and rejected write, FLAGS has successful read and write, and unmapped space rejects both directions. Each bin has threshold one. Six tests can execute many operations and still miss three classes. Inspect the remaining bins before adding random seeds. Lab 7 writes COUNT and issues both directions at one constrained unmapped address. It raises cumulative coverage from 9/12 to 12/12. No bin checks a reset in flight or different wait lengths.

```systemverilog
a_hold: assert property (@(posedge clk) disable iff (!rst_n)
  valid && !ready |=> valid && $stable(data));
c_release: cover property (@(posedge clk) disable iff (!rst_n)
  (valid && !ready)[*2] ##1 (valid && ready));
```

The assertion enforces stability up to and including the accepting edge. The cover checks that a two-cycle stall followed by service occurred. Add a separate unknown-value check if a four-state simulation requires it. See [SystemVerilog assertions and coverage](https://standards.ieee.org/ieee/1800/7743/) and [OpenTitan’s coverage planning](https://opentitan.org/book/doc/contributing/dv/methodology/index.html).

## Interview practice

**Q105 · How do code and functional coverage differ?**  [Reported at Apple](https://www.glassdoor.com/Interview/Questions-based-on-assertion-code-functional-coverage-Formal-verification-UVM-methods-to-override-set-config-pass-vif-QTN_2634594.htm)

<details>
<summary>Show answer</summary>

Code coverage tracks implementation structures such as branches and toggles. Functional coverage measures planned behavior and combinations. High code coverage may coexist with missing transaction scenarios.

</details>

**Q106 · How do you debug a failing assertion?**  [Reported at Dolphin Technology](https://www.glassdoor.com/Interview/Q-Can-you-explain-the-difference-between-blocking-and-non-blocking-assignments-in-SystemVerilog-Q-How-would-you-verify-a-QTN_8278695.htm)

<details>
<summary>Show answer</summary>

Find the triggering edge, sample the antecedent and consequent in the intended clocking region, check reset and disable conditions, then compare the first divergent sample with the protocol.

</details>

**Q107 · How do you close a difficult functional bin?**  [Reported at Google](https://www.jointaro.com/interviews/companies/google/experiences/design-verification-engineer-bengaluru-july-1-2025-no-offer-positive-b0f3046a/)

<details>
<summary>Show answer</summary>

Validate that the bin is legal and sampled correctly. Inspect constraints and protocol prerequisites. Drive a focused scenario, confirm it in the monitor and rerun checks before merging results.

</details>

**Q108 · What is the difference between ignore_bins and illegal_bins?**

<details>
<summary>Show answer</summary>

Ignored values are excluded from the coverage goal. Illegal bins describe prohibited observations and can generate a runtime diagnostic. Use assertions for precise protocol failure messages and temporal context.

</details>

**Q109 · What does iff on a coverpoint do?**

<details>
<summary>Show answer</summary>

It gates sampling when its expression is false. It does not by itself remove unreachable cross combinations from the coverage model.

</details>

**Q110 · Why can two instances show misleading aggregate coverage?**

<details>
<summary>Show answer</summary>

One instance can hit read bins and the other write bins. Review individual-instance goals, coverage options and merge policy before claiming both are covered.

</details>

**Q111 · What is assertion vacuity in simulation?**

<details>
<summary>Show answer</summary>

An implication can succeed without a triggering antecedent. Track attempts and nonvacuous matches, and cover meaningful trigger sequences.

</details>

**Q112 · Does hitting every planned bin finish verification?**

<details>
<summary>Show answer</summary>

It closes those bins under that denominator. Review missing requirements, checker effectiveness, failures, untested configurations, exemptions and known limitations.

</details>

---

[Previous](13-scoreboards-for-in-order-and-out-of-order-traffic.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](15-virtual-sequences-and-concurrency.md)
