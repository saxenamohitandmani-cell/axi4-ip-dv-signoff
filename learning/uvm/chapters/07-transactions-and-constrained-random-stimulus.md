# 07  Transactions and constrained random stimulus

[Previous](06-virtual-interfaces-and-cycle-accurate-sampling.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](08-sequence-lifecycle-and-item-handshake.md)

Separate controllable request fields from observed response fields. For addresses and data use intentional widths and signedness. Use four-state storage on observations where X and Z must remain visible. Converting an unknown pin into a two-state field before checking it can hide an error.

```systemverilog
class access_req extends uvm_sequence_item;
  `uvm_object_utils(access_req)
  rand bit [15:0] addr;
  rand bit wr;
  rand bit [31:0] data;
  constraint aligned { addr[1:0] == 0; }
  constraint region { addr inside {[16'h1000:16'h10ff]}; }
  constraint mix { wr dist {0 := 3, 1 := 1}; }
  constraint default_read { if (!wr) soft data == 0; }
  function new(string name="access_req"); super.new(name); endfunction
endclass
```

Read data defaults to zero in the request object. A hard inline rule can displace a conflicting soft default. An inline address of 0x1002 still conflicts with the hard alignment rule. Check the return value of randomize and print the values, enabled modes and constraints involved.

**Probability exercise.** For an otherwise unconstrained x, `x dist {0 := 1, [1:3] := 3}` gives weights 1,3,3,3. P(x=0)=1/10. Replacing the range operator with `:/ 3` gives weights 1,1,1,1 and P(x=0)=1/4. A distribution describes intended weighting. It does not guarantee exact counts in a short run.

**Debug algorithm.** Reproduce the seed and sequence context. Solve a tiny standalone item. Keep legality rules, isolate conflicting scenario rules, inspect signed widths and check whether nonrandom state is already illegal. Restore constraints and cover the targeted values. See [SystemVerilog randomization semantics](https://standards.ieee.org/ieee/1800/7743/).

## Interview practice

**Q049 · How do you generate an alternating even and odd array?**  [Reported at Qualcomm](https://www.jointaro.com/interviews/companies/qualcomm/experiences/senior-verification-engineer-bengaluru-april-1-2024-no-offer-positive-b5c84dda/)

<details>
<summary>Show answer</summary>

Constrain the low bit of each element to the low bit of its index for even-first order. In a foreach constraint use a[i][0] == (i % 2). Add a random starting parity and XOR it with the index bit if either start is legal.

</details>

**Q050 · How do you generate unique aligned addresses?**  [Reported at Qualcomm](https://www.glassdoor.com/Interview/Screening-shallow-copy-deep-copy-explain-with-code-polymorphism-virtual-functions-and-overriding-sizing-the-dimensi-QTN_8110887.htm)

<details>
<summary>Show answer</summary>

Use a fixed-size random address array, require low alignment bits zero for every element and add unique {addr}. Count available aligned addresses first. An oversized request is unsatisfiable.

</details>

**Q051 · How do you generate nonoverlapping address regions?**  [Reported at Apple](https://www.glassdoor.com/Interview/1-Few-questions-on-writing-constraints-for-certain-scenarios-2-FSM-for-number-divisible-by-3-3-UVM-subscriber-sequen-QTN_1966595.htm)

<details>
<summary>Show answer</summary>

For ascending regions constrain positive sizes and base[i] plus size[i] less than or equal to base[i+1]. Widen arithmetic before adding. Bound the final exclusive end and decide whether gaps are legal.

</details>

**Q052 · What does solve before change?**

<details>
<summary>Show answer</summary>

It can change the distribution of solutions by selecting variables in a specified order. It does not change the legal solution set. Use it when a mode should not be biased by its number of available payloads.

</details>

**Q053 · What is the difference between rand_mode and constraint_mode?**

<details>
<summary>Show answer</summary>

Disabling a variable’s rand_mode keeps its current value while active constraints can still reference it. Disabling a constraint block removes that block from the solve.

</details>

**Q054 · Why can inline randomization fail after adding a negative test?**

<details>
<summary>Show answer</summary>

A new error scenario may contradict a hard protocol constraint. Preserve general legality and deliberately control the one rule under test. Check that the intended illegal case actually reached the pins.

</details>

**Q055 · What is the risk of putting randomize inside an immediate assert?**

<details>
<summary>Show answer</summary>

Some tool settings disable assertion evaluation. Call randomize in an explicit condition and handle failure so stimulus generation never depends on assertion enablement.

</details>

**Q056 · Does a passing randomize call prove the intended distribution was achieved?**

<details>
<summary>Show answer</summary>

It returns a legal solution. Measure sampled frequencies over enough transactions and inspect other constraints, rejection, retries and bus acceptance.

</details>

---

[Previous](06-virtual-interfaces-and-cycle-accurate-sampling.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](08-sequence-lifecycle-and-item-handshake.md)
