# 05  Configure the right instance

[Previous](04-factory-creation-and-overrides.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](06-virtual-interfaces-and-cycle-accurate-sampling.md)

Read `uvm_config_db#(T)::set(cntxt,inst_name,field_name,value)` as a typed assignment to a scope. A non-null context supplies the prefix. With null, supply the full target path. A component getting its own field uses `get(this,"",key,destination)`. Verify the type parameter, scope, field name and timing in that order.

```systemverilog
// Top module. apb0 and apb1 are distinct interface instances.
initial begin
  uvm_config_db#(virtual apb_if)::set(null,"uvm_test_top","vif0",apb0);
  uvm_config_db#(virtual apb_if)::set(null,"uvm_test_top","vif1",apb1);
  run_test("dual_test");
end

// Test build_phase, with two separately allocated agent_cfg objects
if (!uvm_config_db#(virtual apb_if)::get(this,"","vif0",cfg0.vif))
  `uvm_fatal("VIF","Missing vif0")
uvm_config_db#(agent_cfg)::set(this,"env.a0","cfg",cfg0);
```

Repeat for vif1 and a1. Have each agent retrieve its configuration and pass it to its own children. A configuration object is passed by handle. Mutating one shared object after two sets can redirect both agents. If many components read it, document whether it becomes immutable after build.

**Precedence exercise.** During build the test sets depth=8 for env.a0. The environment later sets depth=4 for a0. For matching entries, the higher setting context takes precedence during build, so the child reads 8. At the same setting level the later setting wins. After build, settings use default precedence and later matching writes can win. A scalar cached by an earlier get remains unchanged until explicitly refreshed.

[Configuration database](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_config_db-svh.html) and [resource database](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_resource_db-svh.html) APIs overlap. The former supplies component-relative scope and configuration semantics. The latter supports direct resource operations such as named or type-based lookup. Avoid global resources for values with distinct per-agent ownership.

## Interview practice

**Q033 · How do you pass a virtual interface through a UVM configuration object?**  [Reported at Apple](https://www.glassdoor.com/Interview/Questions-based-on-assertion-code-functional-coverage-Formal-verification-UVM-methods-to-override-set-config-pass-vif-QTN_2634594.htm)

<details>
<summary>Show answer</summary>

Publish each HDL instance with an exact type before run_test. Retrieve it at the test, assign it to a distinct agent configuration and set that configuration on the target agent’s path. Check every get.

</details>

**Q034 · When would you use config_db versus resource_db?**  [Reported at NVIDIA](https://www.jointaro.com/interviews/companies/nvidia/experiences/verification-engineer-india-january-1-2021-no-offer-positive-e1ce7574/)

<details>
<summary>Show answer</summary>

Use config_db for testbench settings tied to a component hierarchy. Consider explicit resource APIs for intentionally shared named or typed resources. Specify scope and ownership in either case.

</details>

**Q035 · Does the most specific wildcard always win?**

<details>
<summary>Show answer</summary>

No. A wildcard determines eligibility. Build context precedence and ordering still matter. Print all competing settings or trace accesses.

</details>

**Q036 · Can a set after get change a component’s scalar automatically?**

<details>
<summary>Show answer</summary>

No. Refresh it explicitly, or use wait_modified followed by a new get with synchronization. A field in an already shared object has different aliasing semantics.

</details>

**Q037 · Why can a get fail even when the name is right?**

<details>
<summary>Show answer</summary>

The context can expand to the wrong path, the set can occur too late, or T can differ. Parameterized interfaces and modports deserve special attention.

</details>

**Q038 · Why avoid setting one global vif with a star?**

<details>
<summary>Show answer</summary>

A second interface may overwrite the matching entry or two agents may retrieve one instance. Distinct top keys and per-agent configuration objects preserve connectivity.

</details>

**Q039 · Is the configuration database the right place to stream packets?**

<details>
<summary>Show answer</summary>

No. Use typed transaction connections, queues or analysis FIFOs. Repeated global lookup obscures timing, ownership and flow control.

</details>

**Q040 · How do you diagnose an agent connected to the wrong port?**

<details>
<summary>Show answer</summary>

Log the full instance name and a configuration-specific interface ID. Send distinguishable traffic to one agent at a time, then reconcile observed pins per port.

</details>

---

[Previous](04-factory-creation-and-overrides.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](06-virtual-interfaces-and-cycle-accurate-sampling.md)
