# 03  Phases, construction and objections

[Previous](02-class-handles-copying-and-polymorphism.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](04-factory-creation-and-overrides.md)

Call `run_test` after publishing top-level configuration. It selects a test, creates `uvm_test_top` under the root and starts phasing. In a typical project use one initial block for both configuration and startup so two time-zero processes cannot race.

```mermaid
flowchart TD
 A["build, top down"] --> B["connect, bottom up"]
 B --> C["end of elaboration"]
 C --> D["start of simulation"]
 D --> E["run phase"]
 D --> F["Runtime phase schedule"]
 E --> G["extract and check"]
 F --> G
 G --> H["report and final"]
```

| Stage | Typical work | Timing |
| --- | --- | --- |
| build | Read configuration and create children | Top down, function |
| connect | Connect ports and bind register map to sequencer | Bottom up, function |
| end_of_elaboration | Inspect topology and connections | Bottom up, function |
| start_of_simulation | Print final settings or diagnostics | Bottom up, function |
| run | Execute drivers, monitors and scenarios concurrently | Task |
| extract, check, report | Gather results, flag leftovers and summarize | Bottom up, functions |
| final | Release remaining resources | Top down, function |

The common run phase operates alongside a schedule of pre_reset, reset, post_reset, pre_configure, configure, post_configure, pre_main, main, post_main, pre_shutdown, shutdown and post_shutdown. Components can belong to different domains. Using run_phase everywhere does not require implementing every runtime subphase. Use one coherent reset and lifetime plan.

**An objection is a counted reason to keep a task phase alive.** Raise before the first blocking wait, run bounded work and drop after observed completion. A forever-running monitor is normal. A permanent objection there prevents termination. Phase termination kills remaining phase processes. A return from one run task does not by itself determine the end.

```systemverilog
task run_phase(uvm_phase phase);
  phase.raise_objection(this);
  traffic.start(env.agent.sqr);
  wait_for_checked_completions(); // project task with a timeout
  phase.drop_objection(this);
endtask
```

Review [common phases](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_common_phases-svh.html), [runtime phases](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_runtime_phases-svh.html) and [objection propagation](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_objection-svh.html).

**Inspect the actual hierarchy.** In end_of_elaboration_phase, obtain the root and print topology. Use `get_full_name()` to log the path of a suspect component. Sequences and transactions are objects and will not appear as permanent component children.

```systemverilog
function void end_of_elaboration_phase(uvm_phase phase);
  uvm_root root;
  super.end_of_elaboration_phase(phase);
  root = uvm_root::get();
  root.print_topology();
endfunction
```

For a finite sequence with a valid starting phase, `set_automatic_phase_objection(1)` can manage its objection around execution. A forever sequence may prevent completion. An explicit start alone need not supply a starting phase. The lab test owns the objection itself.

## Interview practice

**Q017 · Walk through UVM phases in order.**  [Reported at Intel](https://www.jointaro.com/interviews/companies/intel/experiences/verification-engineer-bengaluru-february-1-2020-accepted-offer-positive-cac97a9c/)

<details>
<summary>Show answer</summary>

Build, connect, end of elaboration, start of simulation, run, extract, check, report and final. Describe the runtime schedule alongside run and identify which phases can consume simulation time.

</details>

**Q018 · What are the runtime subphases and when would you use them?**  [Reported at Apple](https://www.jointaro.com/interviews/companies/apple/experiences/design-verification-engineer-san-jose-ca-april-16-2024-no-offer-positive-59827c9e/)

<details>
<summary>Show answer</summary>

Reset, configure, main and shutdown each have pre and post phases. Use them when components need explicit synchronization around those stages. Coordinate domains and objections deliberately.

</details>

**Q019 · What does an objection actually do?**  [Reported at Atria Logic](https://www.glassdoor.com/Interview/Difference-between-logic-and-reg-Difference-between-static-casting-and-dynamic-casting-resouce-db-and-its-significance-QTN_4169479.htm)

<details>
<summary>Show answer</summary>

It contributes to an outstanding count for a task phase. The framework considers completion after counts drain and synchronization and ready-to-end conditions are satisfied. It does not check DUT correctness.

</details>

**Q020 · Why is build top down?**

<details>
<summary>Show answer</summary>

A parent can choose configuration, overrides and children before the child build logic executes. This makes hierarchical construction predictable.

</details>

**Q021 · Why does connect typically run bottom up?**

<details>
<summary>Show answer</summary>

Children and their endpoints already exist. Their local connections can be established before a parent connects those assembled interfaces.

</details>

**Q022 · Can I wait for reset in build_phase?**

<details>
<summary>Show answer</summary>

No. It is a function. Read configuration and construct components there. Move time-consuming behavior into an appropriate task.

</details>

**Q023 · Why can a test end at time zero?**

<details>
<summary>Show answer</summary>

The test may never raise an objection before an initial wait. Confirm test selection, entry into run, phase trace and the objection timeline.

</details>

**Q024 · What happens if one component returns from run while another loops forever?**

<details>
<summary>Show answer</summary>

The framework uses phase completion rules and objections. The remaining loop can be terminated when its phase ends. A loop without a blocking event can instead prevent time advancing.

</details>

---

[Previous](02-class-handles-copying-and-polymorphism.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](04-factory-creation-and-overrides.md)
