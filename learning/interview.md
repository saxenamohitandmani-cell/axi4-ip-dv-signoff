# Interview practice · explain a design you can reproduce

[Learning path](README.md) · [Journal](journal.md)

Use a blank sheet. Give yourself two minutes per question and five minutes for a sketch. Then open the answer. Score 0 for a guess, 1 for a correct explanation and 2 for an explanation backed by a trace, calculation or test you ran.

<details><summary>1. Draw a register with enable. What changes if reset is asynchronous?</summary>

The enable selects new data or feedback. A synchronous reset takes effect at a clock edge. An asynchronous reset can assert without the clock. Its release needs attention to recovery and removal timing. Point to the two release chains in the FIFO.
</details>

<details><summary>2. Why can an incomplete if statement be safe in one block and dangerous in another?</summary>

A clocked register holds its previous value when disabled. In combinational logic a missing assignment can require storage. Start with a default and override it for selected cases. Show what synthesis inferred.
</details>

<details><summary>3. Can you accept a word while full? What is the timing cost?</summary>

The one-word stage can accept when its old word is consumed on the same edge. This creates a combinational READY path. The mux uses local occupancy and two slots to avoid that path. Sketch a stall and a replacement.
</details>

<details><summary>4. How would you improve timing without losing ordering?</summary>

Locate the longest register-to-register path in a timing report. For a candidate such as the parity logic, pipeline the calculation and carry associated data, valid and flags through matching stages. Revisit backpressure and test latency. Extra registers cost area and cycles.
</details>

<details><summary>5. Why can a correct assertion pass while a design is broken?</summary>

Its trigger may never occur, reset may disable it, or the property may check only stability while the design loses data. Add trigger coverage, an end-to-end checker and a deliberate mutation.
</details>

<details><summary>6. Why does a FIFO need Gray pointers if there are synchronizers?</summary>

Different bits of a binary count can change simultaneously. Separate synchronizers can capture an incoherent combination. Registered Gray pointers change one bit per increment. Physical skew constraints and synchronizer implementation still matter.
</details>

<details><summary>7. Could a legal packet wait forever in a round-robin mux?</summary>

Yes. The receiver might never become ready or the owner might never send TLAST. Specify progress assumptions. Count completed competing packets while the requester stays queued, then discuss why a cycle bound is different.
</details>

<details><summary>8. A random test passes 100 seeds. What evidence is missing?</summary>

Traceability to requirements, meaningful comparisons, negative tests, assertion activation, boundary combinations, drain status and coverage holes. Explain the difference between payload sampling and the SECDED symbolic proof.
</details>

<details><summary>9. Why does a UVM scoreboard disagree only under backpressure?</summary>

First check whether the monitor sampled VALID without READY or sampled after an update. Then examine transaction handle reuse, ID matching and concurrent read/write assumptions. Locate the first divergent beat before blaming the DUT.
</details>

<details><summary>10. What is the difference between factory override, configuration and a virtual interface?</summary>

A factory override changes which registered type is created. Configuration passes values or handles to components. A virtual interface is a handle allowing class code to access interface signals. Find each mechanism in the AXI4 environment or sketch the override you would add.
</details>

<details><summary>11. Why can the RAL mirror be stale after a successful bus write?</summary>

The predictor may miss the observed transaction, the adapter may decode a wrong address or byte enable, or the register may change autonomously. Compare the physical transaction, predictor input and register access policy.
</details>

<details><summary>12. What would you require before sign-off?</summary>

A traced plan, passing regressions, correct checker activity, reviewed coverage exclusions, understood formal assumptions, resolved high-severity bugs and recorded risks. Distinguish a simulation pass from timing, CDC and physical implementation evidence.
</details>

## A project story you can defend

Pick one real experiment from your [journal](journal.md). In 90 seconds explain the requirement, your prediction, the first failing observation, the two hypotheses you tested, the change you made and the regression that gave you confidence. Finish with one limitation. Label injected bugs as training exercises. Describe this as personal portfolio work and distinguish provided code from your own extensions.
