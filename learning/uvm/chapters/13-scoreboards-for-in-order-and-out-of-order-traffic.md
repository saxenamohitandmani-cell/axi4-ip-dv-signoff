# 13  Scoreboards for in-order and out-of-order traffic

[Previous](12-tlm-ports-exports-implementations-and-fifos.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](14-functional-coverage-and-assertions.md)

A reference model predicts legal results from independent observations. A scoreboard matches predictions to actual results, compares the meaningful fields and owns outstanding-operation accounting. For simple protocols both can live in one class. Write the ordering rule before choosing the data structure.

| DUT contract | Matching structure | Essential check |
| --- | --- | --- |
| One ordered stream | FIFO of expectations | Oldest item must match |
| Arbitrary order, unique active tags | Associative array by tag | Reject unknown responses and active-tag reuse |
| Order per ID | Queue per ID and direction | Match only that ID’s oldest eligible item |
| Fixed-latency pipeline | Expected values with due cycles | Check missing, early and late valid |
| A set of unordered equivalent events | Multiset of expected signatures | Preserve duplicate counts |

**Algorithm for independent streams.** If monitors can call in either order in a time slot, buffer expected and actual events separately. For each key, compare while both queues contain an entry. Remove empty keys. Enforce the protocol’s causal order with timestamps or a separate eligibility check. Otherwise an illegal early response might match a future request. Bound outstanding age and check all leftovers at the end.

```text
on accepted request:
    append prediction to expected[key]
on accepted response:
    append snapshot to actual[key]
after either event:
    while expected[key] and actual[key] both contain entries:
        pop the oldest pair
        check request time, eligibility, status and payload
at completion:
    report unexpected, missing and expired entries
```

**Worked example.** Accept requests A(ID 3), B(ID 5), C(ID 3). Responses B, A, C are legal for the stated per-ID contract. Responses B, C, A are illegal. Searching all saved data for a match can hide the same-ID inversion.

**A second exercise.** An 8-bit sample arrives every tick. The result at tick t equals the sum of the previous five unsigned samples. Compare the rolling sum before inserting the new sample, then subtract the oldest and add the newest. Suppress checking until five samples have accumulated unless reset defines padding. The maximum is 5×255=1275, requiring 11 bits. Confirm whether the DUT truncates or saturates.

Read [OpenTitan’s UART verification environment](https://opentitan.org/book/hw/ip/uart/dv/index.html) for an example of project-specific checking.

## Interview practice

**Q097 · Design an out-of-order scoreboard.**  [Reported at Meta](https://www.jointaro.com/interviews/companies/meta/experiences/design-verification-engineer-united-states-november-1-2023-accepted-offer-positive-677c5a11/)

<details>
<summary>Show answer</summary>

Identify what can reorder, what remains ordered and when IDs can be reused. Use queues per ordering key, snapshot inputs, compare matched pairs, detect early or duplicate responses, enforce timeouts and report leftovers.

</details>

**Q098 · How do you check an ALU that returns the sum of the previous five bytes?**  [Reported at Apple](https://www.glassdoor.com/Interview/Write-a-scoreboard-in-SV-or-UVM-for-simple-alu-where-there-is-an-8-bit-input-that-is-changing-value-every-clock-cycle-and-t-QTN_7099782.htm)

<details>
<summary>Show answer</summary>

Hold five samples, a running sum and a warm-up count. Compare against the old sum before updating with the current input. Use at least 11 unsigned bits for the exact result and align valid.

</details>

**Q099 · How would you build a memory scoreboard from an interface specification?**  [Reported at Apple](https://www.jointaro.com/interviews/companies/apple/experiences/design-verification-intern-united-states-march-11-2023-no-offer-positive-c9393609/)

<details>
<summary>Show answer</summary>

Predict storage on accepted successful writes. Merge enabled byte lanes, track valid bytes and save the expected read value at the specified observation event. Account for latency, address aliasing, reset and collisions.

</details>

**Q100 · Which methods belong in a scoreboard?**  [Reported at NVIDIA](https://www.glassdoor.com/Interview/I-don-t-remember-the-question-clearly-but-something-that-had-to-do-with-implementing-some-methods-in-a-UVM-like-Scoreboar-QTN_8165121.htm)

<details>
<summary>Show answer</summary>

Provide independent input entry points, a reference update, a key function, matching and comparing, a timeout policy, reset handling and a final accounting check. Keep blocking work out of write functions.

</details>

**Q101 · Can a missing response escape if no mismatches were printed?**

<details>
<summary>Show answer</summary>

Yes. If comparisons happen only when both sides exist, a missing response never reaches compare. Check outstanding queues and completion counts independently.

</details>

**Q102 · Why is searching by payload generally unsafe?**

<details>
<summary>Show answer</summary>

Repeated values make the match ambiguous. Reordering can be masked if the checker searches beyond a required queue head.

</details>

**Q103 · How do you handle a simultaneous read and write to one address?**

<details>
<summary>Show answer</summary>

Use the specified old-data, new-data or undefined collision rule. Process a single coherent cycle snapshot instead of relying on the order of two callbacks.

</details>

**Q104 · How would you control memory growth in long runs?**

<details>
<summary>Show answer</summary>

Store only needed fields, retire entries promptly, delete empty per-ID queues, track high-water marks and age out stalled work with explicit errors.

</details>

---

[Previous](12-tlm-ports-exports-implementations-and-fifos.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](14-functional-coverage-and-assertions.md)
