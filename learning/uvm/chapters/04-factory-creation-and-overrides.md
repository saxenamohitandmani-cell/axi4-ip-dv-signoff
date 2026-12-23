# 04  Factory creation and overrides

[Previous](03-phases-construction-and-objections.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](05-configure-the-right-instance.md)

A factory registers type proxies that can create objects or components. A request carries an original type and context. Matching instance overrides can specialize one path. A type override changes the default replacement for the original type. The decision happens at creation time.

```systemverilog
class fast_driver extends apb_driver;
  `uvm_component_utils(fast_driver)
  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction
endclass

// In the test, before the target driver is created
apb_driver::type_id::set_inst_override(
  fast_driver::get_type(), "env.agent.drv", this);
```

The target path in this example is `uvm_test_top.env.agent.drv`. The agent must request `apb_driver::type_id::create("drv",this)`. The example subclass only demonstrates substitution. Put actual behavior in a virtual hook or override the intended method.

**Resolution algorithm.** Start with the requested type and full instance path. Search registered instance rules in registration order. If none matches, consult the type rule. Follow further replacements with loop detection. Create the chosen type and check that the result is assignment-compatible. Register a narrow instance rule before a broad matching rule. Inspect the path as well as the class name when debugging.

**Lab 1.** The base sequence returns 0x11. The derived sequence returns 0xA5. The test installs a type override before requesting the base type. Without that override the entire bus can behave correctly while the scenario is wrong. The test checks the first accepted word against 0xA5.

See [factory lookup and debug methods](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_factory-svh.html) and [Accellera’s implementation notes](https://github.com/accellera-official/uvm-core/blob/main/README.md).

**Parameterized classes.** For a generic item use the object parameter utility and for a generic driver use the component parameter utility. Prefer type-based overrides because specializations do not automatically supply convenient unique names for string lookup.

```systemverilog
class word_item #(int W=32) extends uvm_sequence_item;
  `uvm_object_param_utils(word_item #(W))
  rand bit [W-1:0] data;
  function new(string name="word_item"); super.new(name); endfunction
endclass
typedef word_item #(64) word64_t;
// Component counterpart inside a parameterized driver
// `uvm_component_param_utils(word_driver #(W))
```

A type override for the 32-bit specialization leaves the 64-bit specialization unchanged.

## Interview practice

**Q025 · How does the factory help verification reuse?**  [Reported at Google](https://www.jointaro.com/interviews/companies/google/experiences/design-verification-engineer-bengaluru-july-1-2025-no-offer-positive-b0f3046a/)

<details>
<summary>Show answer</summary>

A base environment asks for a registered type. A specialized test installs a compatible substitute. The agent creation code stays shared, while the selected behavior varies by test.

</details>

**Q026 · How do you override just one driver in a two-agent environment?**  [Reported at Apple](https://www.glassdoor.com/Interview/Questions-based-on-assertion-code-functional-coverage-Formal-verification-UVM-methods-to-override-set-config-pass-vif-QTN_2634594.htm)

<details>
<summary>Show answer</summary>

Install an instance override on the driver’s requested base type with the exact path under the test. Create through type_id and inspect both driver types after elaboration.

</details>

**Q027 · Why did an override have no effect?**

<details>
<summary>Show answer</summary>

Check for a direct constructor, late registration, wrong requested base type, wrong context, parameter mismatch or an earlier wildcard rule. Inspect the actual creation path.

</details>

**Q028 · What is the difference between new and create?**

<details>
<summary>Show answer</summary>

new directly constructs the named class. A registry create request goes through factory resolution and then construction. Use direct construction where substitution has no value.

</details>

**Q029 · Which rule wins when two instance overrides match?**

<details>
<summary>Show answer</summary>

The first matching instance override has priority in the reference factory. Put specific paths before broad patterns and check debug_create_by_type.

</details>

**Q030 · What if two type overrides target the same original type?**

<details>
<summary>Show answer</summary>

The replacement setting controls whether an existing type override can be replaced. Check calls and ordering. Do not apply instance-override first-match reasoning to type replacement.

</details>

**Q031 · How do parameterized classes change registration?**

<details>
<summary>Show answer</summary>

Use the parameterized utility macros and prefer type-based operations. Each specialization is distinct and the parameterized macros do not give you the same automatic string registration as ordinary utility macros.

</details>

**Q032 · Why might an object instance override miss a sequence item?**

<details>
<summary>Show answer</summary>

Object creation may lack the component context you expected. Inspect the name and optional context passed to create. Do not assume a transient item lives under the driver.

</details>

---

[Previous](03-phases-construction-and-objections.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](05-configure-the-right-instance.md)
