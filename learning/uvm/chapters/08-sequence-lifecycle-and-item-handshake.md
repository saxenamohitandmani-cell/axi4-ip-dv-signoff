# 08  Sequence lifecycle and item handshake

[Previous](07-transactions-and-constrained-random-stimulus.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](09-drivers-pipelining-and-response-ownership.md)

A sequence describes a series of operations. A sequencer arbitrates among sequences and routes requests and responses. The driver converts the request into timed activity. The call `seq.start(sqr)` blocks the caller until that sequence finishes. It does not guarantee that a separate pipelined response or scoreboard has drained.

```systemverilog
class write_seq extends uvm_sequence #(access_req);
  `uvm_object_utils(write_seq)
  function new(string name="write_seq"); super.new(name); endfunction
  task body();
    access_req t;
    t=access_req::type_id::create("t");
    start_item(t);
    if (!t.randomize() with {wr==1; addr==16'h1010;})
      `uvm_fatal("RAND","Write cannot be generated")
    finish_item(t);
  endtask
endclass
```

```mermaid
flowchart TD
 A["Driver requests work"] --> C["Arbitrate eligible requests"]
 B["Sequence calls start_item"] --> C
 C --> D["Grant returns to sequence"]
 D --> E["Randomize or fill fields"]
 E --> F["finish_item submits request"]
 F --> G["Driver receives handle"]
 G --> H["Drive to agreed completion"]
 H --> I["item_done releases request"]
 I --> J["finish_item returns"]
```

**The sequence call order.** A normal start invokes pre_start, optional pre_body, body, optional post_body and post_start. For a child sequence, parent pre_do and mid_do run before the child body and post_do follows it. A start with call_pre_post=0 skips pre_body and post_body. Sequence macros can choose this behavior. For an item, start_item obtains a grant, finish_item sends it and waits for the sequencer completion notification. Avoid consuming simulation time between grant and submission.

See [sequence execution](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/seq/uvm_sequence_base-svh.html), [sequence items](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/seq/uvm_sequence_item-svh.html) and [the pull interface](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/tlm1/uvm_sqr_ifs-svh.html).

**Read older sequences.** The macro named `uvm_do` can create, randomize and execute an item or child sequence. Locate the macro definition in your installed release because argument lists differ. Expand it mentally into grant, randomization and send steps before debugging a failure. An explicit sequence makes error handling and breakpoints straightforward. A uvm_sequence_library groups candidate sequences with a selection policy. It helps with randomized scenario selection when all members can run in the same context. Keep prerequisite programming and dependent operations in an explicitly ordered sequence.

## Interview practice

**Q057 · How do sequence and sequencer differ?**  [Reported at Intel](https://www.jointaro.com/interviews/companies/intel/experiences/verification-engineer-bengaluru-february-1-2020-accepted-offer-positive-cac97a9c/)

<details>
<summary>Show answer</summary>

A sequence is an executable object expressing traffic. The sequencer is a component that selects eligible requests, communicates with a driver and routes responses back to sequences.

</details>

**Q058 · Why use a sequencer when one test has one sequence?**  [Reported at Qualcomm](https://www.jointaro.com/interviews/companies/qualcomm/experiences/senior-verification-engineer-bengaluru-april-1-2024-no-offer-positive-b5c84dda/)

<details>
<summary>Show answer</summary>

It supplies the driver protocol and response routing and leaves the agent reusable when multiple sequences later compete. A custom bench can choose another architecture.

</details>

**Q059 · Trace one sequencer–driver request.**  [Reported at Apple](https://www.jointaro.com/interviews/companies/apple/experiences/verification-engineer-united-states-october-9-2020-no-offer-neutral-c2380124/)

<details>
<summary>Show answer</summary>

The driver asks for work, a sequence requests a grant, fills and submits its item, the driver obtains it, performs the agreed operation and calls item_done. The waiting finish_item can then return.

</details>

**Q060 · Does start_item randomize automatically?**

<details>
<summary>Show answer</summary>

No. Randomize explicitly or fill fields deterministically. Some convenience macros perform randomization and can obscure the failure site.

</details>

**Q061 · Why randomize after the grant?**

<details>
<summary>Show answer</summary>

It permits late decisions based on current state and avoids producing requests far ahead of service. If generation must wait for another event, do so before taking the grant.

</details>

**Q062 · What if a sequence is started twice concurrently on the same handle?**

<details>
<summary>Show answer</summary>

The handle has execution state and a running sequence cannot safely be restarted that way. Allocate a fresh object for each concurrent execution.

</details>

**Q063 · Why might pre_body never execute?**

<details>
<summary>Show answer</summary>

The caller may use call_pre_post=0, common for macro-started child sequences. Use pre_start for required setup when appropriate, or put explicit setup in body.

</details>

**Q064 · Can finish_item return before the DUT responds?**

<details>
<summary>Show answer</summary>

Yes. A pipelined driver can acknowledge request capture and deliver a separate response later. The agent must document what completion means.

</details>

---

[Previous](07-transactions-and-constrained-random-stimulus.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](09-drivers-pipelining-and-response-ownership.md)
