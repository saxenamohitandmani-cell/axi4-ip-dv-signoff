# 09  Drivers, pipelining and response ownership

[Previous](08-sequence-lifecycle-and-item-handshake.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](10-arbitration-locks-and-sequence-control.md)

Choose a completion contract before writing a driver. In the APB lab the driver completes a request only after sampling PREADY, copying data and error back into the request, and releasing the bus. A pipelined driver might instead acknowledge once it owns a stable private copy, then route a response after the actual completion.

| Call | Request state | Required action |
| --- | --- | --- |
| `get_next_item(req)` | Outstanding, waits for work | Call item_done once after ownership or completion |
| `try_next_item(req)` | Can return null | Only acknowledge a non-null result |
| `get(req)` | Sequencer handshake already completed | Omit item_done. Return any required response separately |
| `peek(req)` | View current pending request | Consume through a compatible operation |
| `item_done(rsp)` | Completes pending item and supplies response | Set routing IDs before the call |
| `put_response(rsp)` | Delivers a response separately | Preserve identity and ensure a consumer is alive |

**Ready/valid coding drill.** Use the clocking block from chapter 06 and an item carrying data. Assume reset has been released and cannot interrupt this operation. The first sample checked for acceptance must follow the drive. A production implementation also needs a reset policy, timeout and any specified back-to-back throughput.

```systemverilog
seq_item_port.get_next_item(req);
@(vif.drv_cb);
vif.drv_cb.valid <= 1;
vif.drv_cb.data  <= req.data[15:0];
do @(vif.drv_cb); while (vif.drv_cb.ready !== 1'b1);
vif.drv_cb.valid <= 0;
seq_item_port.item_done();
```

**Pipeline algorithm.** Wait for a free slot. Pull a request, copy its operation into private storage and capture routing metadata with `rsp.set_id_info(req)`. Acknowledge once ownership is safe. Match returning protocol tags to the saved context, fill the response and call `seq_item_port.put_response(rsp)`. Release the slot once. Handle reset and tag reuse explicitly. If using get, the request can be reused as soon as it returns control to the producer. Require fresh immutable requests or use get_next_item and copy before item_done.

See [pull operations](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/tlm1/uvm_sqr_ifs-svh.html) and [sequence response handling](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/seq/uvm_sequence-svh.html). The reference sequence response queue defaults to eight entries. Size and drain it deliberately.

## Interview practice

**Q065 · Write a ready/valid driver that tolerates backpressure.**  [Reported at Meta](https://www.glassdoor.com/Interview/Write-a-uvm-driver-for-a-simple-valid-ready-protocol-When-data-is-available-assert-the-valid-Keep-the-data-stable-and-QTN_7970392.htm)

<details>
<summary>Show answer</summary>

Drive data and valid together. Check ready at subsequent sampled edges. Keep valid and data stable through the acceptance edge. Advance to the next item or deassert valid, then acknowledge according to the driver contract.

</details>

**Q066 · How do you connect the driver and sequencer?**  [Reported at Cisco](https://www.jointaro.com/interviews/companies/cisco/experiences/senior-design-verification-engineer-san-jose-ca-april-1-2023-accepted-offer-positive-150a2c48/)

<details>
<summary>Show answer</summary>

In the active agent’s connect_phase call drv.seq_item_port.connect(sqr.seq_item_export). Match the request and response parameter types on both endpoints.

</details>

**Q067 · How would you build a driver for several request and response channels?**  [Reported at Qualcomm](https://www.glassdoor.com/Interview/Screening-shallow-copy-deep-copy-explain-with-code-polymorphism-virtual-functions-and-overriding-sizing-the-dimensi-QTN_8110887.htm)

<details>
<summary>Show answer</summary>

Use one controlled owner per output channel, bounded work queues, private request contexts and a shared outstanding table keyed by protocol identity. Route a response only after its required channel events have occurred.

</details>

**Q068 · Why does get followed by item_done fail?**

<details>
<summary>Show answer</summary>

get has already completed that request at the sequencer. A second completion has no matching outstanding get_next_item and can cause a protocol error.

</details>

**Q069 · Why can a response go to the wrong sequence?**

<details>
<summary>Show answer</summary>

The driver may have lost the UVM sequence ID or transaction ID while cloning. Call set_id_info on the response from the correct original request. Keep protocol IDs separately.

</details>

**Q070 · Why can finish_item hang even though the DUT is idle?**

<details>
<summary>Show answer</summary>

The driver may be disconnected, blocked in reset or waiting for ready, or missing an item_done path. Trace the time of grant, submission, pull and acknowledgement.

</details>

**Q071 · How do you avoid response queue overflow?**

<details>
<summary>Show answer</summary>

Drain with get_response or an enabled response handler, bound outstanding work and size the queue to the contract. Unlimited capacity can mask a consumer that never runs.

</details>

**Q072 · How can two calls to get_next_item deadlock or error?**

<details>
<summary>Show answer</summary>

The first request remains outstanding. Pair it with item_done before pulling another. For pipelining release after safe capture and process its response independently.

</details>

---

[Previous](08-sequence-lifecycle-and-item-handshake.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](10-arbitration-locks-and-sequence-control.md)
