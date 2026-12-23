# 16  Register abstraction layer from scratch

[Previous](15-virtual-sequences-and-concurrency.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](17-desired-value-mirror-hardware-and-side-effects.md)

The UVM register abstraction layer (RAL) models the programmer’s view. A register block contains registers, fields, maps and possibly memories and sub-blocks. A map translates a register access into bus operations. An adapter converts between a generic operation and a protocol-specific item.

```mermaid
flowchart TD
 A["Register write or read"] --> B["Map computes bus accesses"]
 B --> C["Adapter reg2bus"]
 C --> D["Bus sequencer and driver"]
 D --> E["DUT register"]
 E --> F["Data and status"]
 F --> G["Adapter bus2reg"]
 G --> H["Completed operation"]
```

**The smallest complete path is in Lab 5.** Model a 32-bit CTRL register at offset zero. Only bits 7 through 0 are implemented and RW. Create a four-byte little-endian map with byte addressing. Build and lock the model, then bind the map to an active sequencer and adapter. The interface uses whole-word operations.

```systemverilog
// Inside ctrl_reg.build()
value=uvm_reg_field::type_id::create("value");
value.configure(this,8,0,"RW",0,'h0,1,0,0);
// Parent, width, LSB, access, volatile, reset,
// has_reset, is_rand, individually_accessible.

// Inside ctrl_block.build()
default_map=create_map("default_map",0,4,UVM_LITTLE_ENDIAN,1);
ctrl=ctrl_reg::type_id::create("ctrl");
ctrl.configure(this,null,"");
ctrl.build();
default_map.add_reg(ctrl,0,"RW");
lock_model();
```

**Adapter checklist.** reg2bus allocates the correct item and maps kind, address, data and supported byte enables. bus2reg casts the item and returns the observed kind, address, actual read or write value and status. In this driver the original item is updated before item_done, so `provides_responses=0`. A separate-response design needs the corresponding response path and routing IDs.

For a 64-bit register on a 32-bit interface a frontdoor operation may require multiple transfers. Check address units, map endianness, transfer order and whether an atomic snapshot is required. A register read spanning a changing hardware counter can produce a torn value.

See [register operations](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/reg/uvm_reg-svh.html), [map API](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/reg/uvm_reg_map-svh.html) and [adapter contracts](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/reg/uvm_reg_adapter-svh.html).

## Interview practice

**Q121 · How do you integrate a register model into an existing UVM environment?**  [Reported at Google](https://www.jointaro.com/interviews/companies/google/experiences/design-verification-engineer-bengaluru-july-1-2025-no-offer-positive-b0f3046a/)

<details>
<summary>Show answer</summary>

Build and configure registers and maps, lock the hierarchy, connect an active sequencer and adapter, choose one prediction strategy, synchronize reset and verify a known address using independent observation.

</details>

**Q122 · Does building a register model program the DUT?**

<details>
<summary>Show answer</summary>

No. It constructs verification objects and address relationships. Execute a frontdoor write, update or appropriate backdoor operation to affect hardware.

</details>

**Q123 · Why does my frontdoor access hang?**

<details>
<summary>Show answer</summary>

Check sequencer binding, driver connection, item completion, reset and provides_responses. A map waiting for a separate response can hang when the driver only updates the original request.

</details>

**Q124 · What is the purpose of lock_model?**

<details>
<summary>Show answer</summary>

It finalizes the model’s structure and enables address-based lookup. Complete structural configuration first. Consult your library’s API before attempting structural changes later.

</details>

**Q125 · What is the difference between a register and a memory model?**

<details>
<summary>Show answer</summary>

A register holds field-level state and access policies. Large uvm_mem regions generally do not maintain full mirrored contents. Add an independent memory model when data checking is required.

</details>

**Q126 · Why might every offset appear four times too large?**

<details>
<summary>Show answer</summary>

A word-indexed register list may have been treated as byte offsets or converted twice. Check map address units, bus width, base and actual observed address for two adjacent registers.

</details>

**Q127 · What is a custom frontdoor?**

<details>
<summary>Show answer</summary>

A user-defined access sequence for a register requiring indirect addressing, banking, unlock steps or other operations beyond a plain map translation. Check the final physical effect independently.

</details>

**Q128 · Can one register appear in two maps?**

<details>
<summary>Show answer</summary>

Yes. Assign each map its address, rights and adapter path. Select the map explicitly when ambiguous and coordinate predictions for the shared register state.

</details>

---

[Previous](15-virtual-sequences-and-concurrency.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](17-desired-value-mirror-hardware-and-side-effects.md)
