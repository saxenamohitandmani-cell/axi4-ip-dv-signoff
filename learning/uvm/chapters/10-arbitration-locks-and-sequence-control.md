# 10  Arbitration, locks and sequence control

[Previous](09-drivers-pipelining-and-response-ownership.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](11-agent-construction-and-trustworthy-monitors.md)

A sequence competes when it has a pending request, is relevant and is not blocked by another sequence’s exclusive access. Priority is interpreted by the arbitration mode. Setting a larger number alone does not change FIFO arbitration.

| UVM mode | Eligible request selected |
| --- | --- |
| `UVM_SEQ_ARB_FIFO` | First eligible request in queue order, the default |
| `UVM_SEQ_ARB_WEIGHTED` | Random choice weighted by sequence priority |
| `UVM_SEQ_ARB_RANDOM` | Random eligible request |
| `UVM_SEQ_ARB_STRICT_FIFO` | Highest priority, FIFO among equal priorities |
| `UVM_SEQ_ARB_STRICT_RANDOM` | Highest priority, random among equal priorities |
| `UVM_SEQ_ARB_USER` | The user arbitration function selects an available request index |

**Work it out.** A, B and C are already waiting, in that order, with priorities 100, 300 and 300. FIFO selects A. Strict FIFO selects B. Strict random chooses between B and C. For weighted arbitration with all eligible, A’s weight is 1/7 and each of B and C has 3/7. These predictions assume all three are pending at arbitration time.

```systemverilog
env.agent.sqr.set_arbitration(UVM_SEQ_ARB_STRICT_FIFO);
// Inside a sequence with exclusive access to its own sequencer
lock();
send_key();
send_protected_write();
unlock();
```

A lock request joins normal arbitration. A grab is placed ahead of queued requests for exclusive access. Neither interrupts a transfer already in progress or overrides an existing conflicting lock. Release on all exits. Never hold one sequencer while waiting indefinitely for a peer that needs it.

For dynamic eligibility override is_relevant and provide a wait_for_relevant that actually waits for an enabling change. Review the [sequencer base API](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/seq/uvm_sequencer_base-svh.html) and [sequence callbacks](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/seq/uvm_sequence_base-svh.html).

## Interview practice

**Q073 · Will a priority of 500 always beat 100?**

<details>
<summary>Show answer</summary>

Only with a suitable policy and simultaneous eligibility. Default FIFO ignores priority. A transaction already selected by the driver is unaffected.

</details>

**Q074 · How do lock and grab differ?**

<details>
<summary>Show answer</summary>

lock enters ordinary request ordering. grab places an exclusive request at the front. Both wait for conflicting ownership to clear.

</details>

**Q075 · Can another sequence be starved?**

<details>
<summary>Show answer</summary>

Yes. Persistent high-priority requests under strict modes, long locks or a user policy can prevent service. Measure wait in relevant service opportunities.

</details>

**Q076 · What should user_priority_arbitration return?**

<details>
<summary>Show answer</summary>

Return an element of the supplied available-index list, such as avail_sequences[0]. Returning the position in that list is wrong if the stored indices differ.

</details>

**Q077 · What is the difference between is_relevant and wait_for_relevant?**

<details>
<summary>Show answer</summary>

One decides current eligibility in a function. The other blocks until eligibility may change. A task that always returns immediately can create a zero-time loop.

</details>

**Q078 · Does a sequencer lock guarantee atomicity at the DUT?**

<details>
<summary>Show answer</summary>

It controls access to that sequencer. Other interfaces, autonomous hardware and outstanding requests can still modify DUT state.

</details>

**Q079 · How can two virtual sequences deadlock?**

<details>
<summary>Show answer</summary>

One owns A and requests B while the other owns B and requests A. Adopt a consistent acquisition order or coordinate through one owner.

</details>

**Q080 · How would you test an arbitration policy reproducibly?**

<details>
<summary>Show answer</summary>

Hold the driver until competing requests are pending. Record eligibility, request order and grants. Use deterministic checks for strict FIFO and statistically appropriate checks for random policies.

</details>

---

[Previous](09-drivers-pipelining-and-response-ownership.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](11-agent-construction-and-trustworthy-monitors.md)
