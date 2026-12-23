# 02  Class handles, copying and polymorphism

[Previous](01-follow-one-transaction-through-the-bench.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](03-phases-construction-and-objections.md)

An SV class variable holds a handle. Assignment copies the handle. Two variables can therefore name the same mutable object. This is the reason waveform data can be correct while a log of stored objects changes later.

```systemverilog
apb_item a, b, snapshot;
a = apb_item::type_id::create("a");
a.wdata = 'h12;
b = a;
if (!$cast(snapshot, a.clone()))
  `uvm_fatal("COPY", "Unexpected type")
a.wdata = 'h34;
// b.wdata is 34 hex. snapshot.wdata is 12 hex
// if the class copies wdata in its copy policy.
```

| Operation | Storage and semantics |
| --- | --- |
| `b = a` | Both handles point at the same object. |
| `b = new a` | SV shallow copy with a new outer object. Nested class handles still refer to shared objects. |
| `b.copy(a)` | Copy into an existing destination through its UVM copy policy. |
| `a.clone()` | The usual UVM implementation creates a destination and copies into it. Check the returned type. |
| `a.compare(b)` | Compare fields selected by the comparison implementation and policy. |

**Implement an explicit policy.** The utility macro registers the class. Without field automation or hooks, it cannot guess which user fields should be copied. In the companion agent, `do_copy` casts the source, calls `super.do_copy(rhs)` and copies every protocol field. For a nested mutable payload allocate or clone that child, handle null and decide what identity must remain shared. A virtual interface usually represents shared connectivity.

```systemverilog
virtual function void do_copy(uvm_object rhs);
  apb_item src;
  if (!$cast(src,rhs)) `uvm_fatal("TYPE","Expected apb_item")
  super.do_copy(rhs);
  addr=src.addr; wr=src.wr; wdata=src.wdata;
  rdata=src.rdata; err=src.err; waits=src.waits;
endfunction
```

Use `do_compare` for contract-specific equality, `do_print` or `convert2string` for debug and paired pack/unpack hooks for serialization. Define field order, widths and byte order explicitly when comparing a wire format. See [object methods](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_object-svh.html) and [utility macros](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/macros/uvm_object_defines-svh.html).

**Object method checklist.** Compare only fields that define correctness. A debug timestamp may belong in do_print and be excluded from do_compare. For a wire format define explicit field order and widths in do_pack and reverse the same order in do_unpack. Test both an independent known byte pattern and a round trip. A reversed byte order in both directions can still pass a round trip. Treat convert2string as a concise human-readable summary. Avoid processing the same field with both field automation and a manual hook.

## Interview practice

**Q009 · Explain encapsulation, inheritance and polymorphism using a driver.**  [Reported at Apple](https://www.jointaro.com/interviews/companies/apple/experiences/design-verification-intern-united-states-march-11-2023-no-offer-positive-c9393609/)

<details>
<summary>Show answer</summary>

Encapsulation keeps signal timing inside the driver. Inheritance lets a derived driver reuse protocol code. A virtual method call through a base handle dispatches to the derived implementation.

</details>

**Q010 · Show how a shallow copy can corrupt a stored packet.**  [Reported at Qualcomm](https://www.glassdoor.com/Interview/Screening-shallow-copy-deep-copy-explain-with-code-polymorphism-virtual-functions-and-overriding-sizing-the-dimensi-QTN_8110887.htm)

<details>
<summary>Show answer</summary>

Copy a packet with a nested header using new on the original. Modify the original header. Both packets now see the new header because they share it. Clone the header as part of a documented copy policy.

</details>

**Q011 · What distinguishes static and dynamic casts?**  [Reported at Atria Logic](https://www.glassdoor.com/Interview/Difference-between-logic-and-reg-Difference-between-static-casting-and-dynamic-casting-resouce-db-and-its-significance-QTN_4169479.htm)

<details>
<summary>Show answer</summary>

A type cast uses the declared conversion rules. A checked $cast can validate a runtime downcast. Test its return value before dereferencing a derived handle.

</details>

**Q012 · Is clone always a deep copy?**

<details>
<summary>Show answer</summary>

Its result depends on create and copy behavior, field flags and user hooks. Verify a nested child changes independently by mutating the source after the clone.

</details>

**Q013 · Why is calling the superclass hook important?**

<details>
<summary>Show answer</summary>

The parent owns inherited state. Skipping its implementation can lose fields or policy behavior. Decide separately whether sequence-routing information must be supplied through set_id_info.

</details>

**Q014 · How can compare pass while the addresses differ?**

<details>
<summary>Show answer</summary>

A registration-only macro adds no user-field comparison policy. Inspect field flags and do_compare, then change one field at a time and confirm a mismatch.

</details>

**Q015 · When should you avoid field automation?**

<details>
<summary>Show answer</summary>

For performance-sensitive traffic or special comparison, packing and copying semantics, explicit hooks make behavior visible and measurable. Avoid processing the same field twice.

</details>

**Q016 · How can you prove a history queue is aliasing objects?**

<details>
<summary>Show answer</summary>

Print get_inst_id at publication and consumption, or compare handles directly. Save scalar snapshots in parallel and compare them with retained handle values after the next transfer.

</details>

---

[Previous](01-follow-one-transaction-through-the-bench.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](03-phases-construction-and-objections.md)
