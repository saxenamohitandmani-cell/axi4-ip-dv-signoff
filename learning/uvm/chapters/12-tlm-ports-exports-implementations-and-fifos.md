# 12  TLM ports, exports, implementations and FIFOs

[Previous](11-agent-construction-and-trustworthy-monitors.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](13-scoreboards-for-in-order-and-out-of-order-traffic.md)

Transaction-level modeling (TLM) lets class components communicate through methods. A port initiates a call. An export forwards an implementation through hierarchy. An implementation endpoint, usually named imp, dispatches to the receiving component’s method. Compatible type parameters and interface methods must match.

```mermaid
flowchart TD
 A["Monitor analysis port"] --> B["Scoreboard analysis imp"]
 A --> C["Coverage subscriber"]
 A --> D["Analysis FIFO write interface"]
 D --> E["Consumer calls get"]
 B --> F["Immediate model update"]
```

| Interface | Timing | Example use |
| --- | --- | --- |
| Blocking put or get | Task can wait | Transfer work with flow control |
| Nonblocking try_put or try_get | Function reports success | Poll a resource at a scheduled time |
| Peek | Inspect without removal | Look ahead in a FIFO |
| Analysis write | Zero-time function broadcasts | Monitor to several readers |
| Analysis FIFO | Unbounded write buffer and get interface | Separate observation time from checking time |

```systemverilog
uvm_tlm_analysis_fifo #(apb_item) observed;
observed = new("observed",this); // build
agent.mon.ap.connect(observed.analysis_export); // connect
// Consumer task
forever begin
  observed.get(t);
  check_one(t);
end
```

An analysis port can have zero subscribers. Add an elaboration check on connection count for mandatory paths and verify a known event reaches its consumer. Calling write shares a class handle with every subscriber. A FIFO stores that handle. If its producer runs at two items per cycle and the consumer processes one, backlog grows by one per cycle in steady operation.

For two inputs of one type, use two FIFOs or declare distinct analysis imp classes with `uvm_analysis_imp_decl(_expected)` and `uvm_analysis_imp_decl(_actual)`. Implement write_expected and write_actual. Pair symmetrically so either arrival order is legal.

Read [TLM interfaces](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/tlm1/uvm_tlm_ifs-svh.html), [ports](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_port_base-svh.html), [analysis broadcasting](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/tlm1/uvm_analysis_port-svh.html) and [FIFO classes](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/tlm1/uvm_tlm_fifos-svh.html).

## Interview practice

**Q089 · What is the role of a UVM subscriber?**  [Reported at Apple](https://www.glassdoor.com/Interview/1-Few-questions-on-writing-constraints-for-certain-scenarios-2-FSM-for-number-divisible-by-3-3-UVM-subscriber-sequen-QTN_1966595.htm)

<details>
<summary>Show answer</summary>

It receives analysis transactions through an analysis implementation and implements write(T t). A common use is sampling functional coverage on completed observations.

</details>

**Q090 · How would you connect an analysis port to a FIFO?**  [Reported at Apple](https://www.glassdoor.com/Interview/1-Few-questions-on-writing-constraints-for-certain-scenarios-2-FSM-for-number-divisible-by-3-3-UVM-subscriber-sequen-QTN_1966595.htm)

<details>
<summary>Show answer</summary>

Construct a typed uvm_tlm_analysis_fifo, connect the publisher to its analysis_export and call get from a task. Check backlog and leftover items at shutdown.

</details>

**Q091 · Can write consume simulation time?**

<details>
<summary>Show answer</summary>

No. It is a function. Buffer the transaction and do blocking work in a separate task. A costly function can still slow wall-clock simulation.

</details>

**Q092 · How is an analysis FIFO different from a bounded TLM FIFO?**

<details>
<summary>Show answer</summary>

The analysis FIFO accepts broadcasts through a zero-time write endpoint and has unbounded capacity. A bounded FIFO can block a producer using put once it is full.

</details>

**Q093 · Can an analysis port lose a packet if it has no subscribers?**

<details>
<summary>Show answer</summary>

The broadcast has no recipients, and the port itself does not retain a copy. Validate required connectivity and compare observed counts.

</details>

**Q094 · What makes a polling loop dangerous?**

<details>
<summary>Show answer</summary>

A loop repeatedly calling try_get without any blocking wait can consume all execution at one simulation time. Use blocking get or a meaningful event between attempts.

</details>

**Q095 · How can one subscriber affect another?**

<details>
<summary>Show answer</summary>

Both may receive the same object handle. A mutation can change the observation seen by another subscriber. Publish immutable snapshots and isolate modifications.

</details>

**Q096 · When should I use an export?**

<details>
<summary>Show answer</summary>

When a child’s implementation needs to be exposed at a higher component boundary. The export forwards calls so the parent can present a stable public interface.

</details>

---

[Previous](11-agent-construction-and-trustworthy-monitors.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](13-scoreboards-for-in-order-and-out-of-order-traffic.md)
