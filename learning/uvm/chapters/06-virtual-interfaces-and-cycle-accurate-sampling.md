# 06  Virtual interfaces and cycle-accurate sampling

[Previous](05-configure-the-right-instance.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](07-transactions-and-constrained-random-stimulus.md)

The HDL interface is a static instance containing signals, clocking blocks, assertions or tasks. A virtual interface is a variable through which a class accesses that instance. A modport restricts the view of signals. A clocking block states when to sample or drive relative to a clocking event.

```systemverilog
interface rv_if(input logic clk);
  logic valid, ready;
  logic [15:0] data;
  clocking drv_cb @(posedge clk);
    default input #1step output #0;
    input ready;
    output valid, data;
  endclocking
  clocking mon_cb @(posedge clk);
    default input #1step;
    input valid, ready, data;
  endclocking
endinterface
```

With these skews the driver samples ready immediately before an edge, then schedules an output drive at the clocking event. A word first driven after edge 4 cannot be counted as accepted at edge 4. The earliest ordinary acceptance is edge 5, if ready is sampled high there. Always check the exact sampling convention of the interface you receive.

**Alternative used by the labs.** The APB driver drives on falling edges. The DUT and monitor sample on rising edges. At 45 ns the monitor sees setup, at 55 ns access with ready low and at 65 ns access with ready high. The driver drops select at 70 ns. That separation is a deliberate timing convention for this example. Protocol and physical timing requirements determine the approach for a real interface.

**Race check.** If DUT logic and a class driver both access the same signal using blocking assignments at the same rising edge, the result can depend on execution order. A monitor sampling live variables after NBA updates may see the next state. Agree which sample represents acceptance. See [IEEE SystemVerilog](https://standards.ieee.org/ieee/1800/7743/) and [the UVM driver base class](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/comps/uvm_driver-svh.html).

## Interview practice

**Q041 · What is a virtual interface and why use it?**  [Reported at Qualcomm](https://www.jointaro.com/interviews/companies/qualcomm/experiences/senior-verification-engineer-bengaluru-april-1-2024-no-offer-positive-b5c84dda/)

<details>
<summary>Show answer</summary>

It is a typed handle to a statically instantiated interface. A dynamically created class can use it to drive and sample the same pins as the DUT without hardcoded hierarchical references.

</details>

**Q042 · Explain blocking and nonblocking assignments in a driver context.**  [Reported at Dolphin Technology](https://www.glassdoor.com/Interview/Q-Can-you-explain-the-difference-between-blocking-and-non-blocking-assignments-in-SystemVerilog-Q-How-would-you-verify-a-QTN_8278695.htm)

<details>
<summary>Show answer</summary>

A blocking write updates immediately in the executing process. A nonblocking assignment schedules an update. Choose timing that avoids racing the receiver and define when the monitor samples. Changing the operator alone cannot fix every race.

</details>

**Q043 · Which scheduler regions matter when a monitor disagrees with SVA?**  [Reported at Atria Logic](https://www.glassdoor.com/Interview/Difference-between-logic-and-reg-Difference-between-static-casting-and-dynamic-casting-resouce-db-and-its-significance-QTN_4169479.htm)

<details>
<summary>Show answer</summary>

Ordinary concurrent properties sample in Preponed and evaluate in Observed. RTL nonblocking updates take effect in NBA. A procedural monitor’s observation depends on its event and clocking skew. Compare equivalent samples.

</details>

**Q044 · What does input #1step mean?**

<details>
<summary>Show answer</summary>

It obtains the immediately preceding simulation time-step sample before the clocking event. It is independent of the period of the bus clock.

</details>

**Q045 · Can I use an interface with a different data-width parameter?**

<details>
<summary>Show answer</summary>

Parameterized interface specializations have distinct types. Use matching parameter values for the instance, virtual declaration, set and get. Verify widths at elaboration.

</details>

**Q046 · Why can two threads see a different ready value?**

<details>
<summary>Show answer</summary>

They may read in different scheduler regions or at different edges. Use one documented clocking sample per decision, then record the sample alongside the transaction.

</details>

**Q047 · Is a modport the same as a clocking block?**

<details>
<summary>Show answer</summary>

A modport controls the permitted interface view and directions. A clocking block specifies timing and sampled or driven clock variables. They can be combined.

</details>

**Q048 · What happens if a virtual handle is null?**

<details>
<summary>Show answer</summary>

Dereferencing it can terminate simulation. Fail early with a component path, field key and expected type, and check the handle after retrieval.

</details>

---

[Previous](05-configure-the-right-instance.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](07-transactions-and-constrained-random-stimulus.md)
