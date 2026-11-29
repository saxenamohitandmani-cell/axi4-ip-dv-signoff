# 01 - Specification: `axi4_mem_slave`

> Phase 1. Everything in the verification plan, the assertions, the scoreboard and the coverage model is traceable to a numbered section of this document. If the RTL and this spec disagree, the spec wins until it is formally changed.

## 1. Overview

`axi4_mem_slave` is an AXI4 (full) slave that contains:

- an on-chip SRAM, 4 KB by default, with byte write enables
- a small CSR block with ID, control, sticky status, two performance counters and a scratch register

The read path and the write path are independent. Each one buffers up to `OUTSTANDING` address requests and processes bursts strictly in order.

```
            +-------------------------- axi4_mem_slave ---------------------------+
 AW ------->| [AW FIFO] --> wr_ctrl ----+--> SRAM write port                     |
 W  ------->|                 |         +--> CSR  write port                     |
 B  <-------|  <--------------+                                                  |
 AR ------->| [AR FIFO] --> rd_ctrl <---+--- SRAM read port                      |
 R  <-------|  <--------------+         +--- CSR  read port                      |
            +---------------------------------------------------------------------+
```

## 2. Parameters

| Parameter | Default | Legal values | Meaning |
|---|---|---|---|
| `ID_W` | 4 | 1..8 | Width of AxID / xID |
| `MEM_ADDR_W` | 12 | 4..16 (12+ in products) | SRAM size = 2^MEM_ADDR_W bytes |
| `OUTSTANDING` | 4 | power of 2, ≥ 2 | Depth of the AW and AR request FIFOs |
| `CSR_BASE` | `0x0001_0000` | 4 KB aligned, above the SRAM | Base address of the CSR window |

The data bus is fixed at 32 bits (`WSTRB`: 4 bits). The address bus is fixed at 32 bits.

## 3. AXI4 interface behaviour

### 3.1 Signals

All AMBA AXI4 signals of the five channels are present (`s_axi_` prefix), plus `aclk` and `aresetn`. AxLOCK, AxCACHE, AxPROT and AxQOS are accepted and ignored (see 3.7). There are no USER, REGION or WID signals.

### 3.2 Handshakes and ordering

- `AWREADY` / `ARREADY` are high whenever the corresponding request FIFO is not full. They do **not** depend on `AWVALID` / `ARVALID`.
- `WREADY` is high only while a write burst is being processed. Write data for a burst is accepted only **after** that burst's address has left the FIFO. A master may present W before AW; it then waits for `WREADY`, which is legal.
- The slave counts write beats using **AWLEN**. `WLAST` is not used. A wrong `WLAST` is a master protocol error, and the protocol checker flags it.
- The slave accepts **all** W beats of a burst, even an erroring one, and then returns exactly one B response.
- Read bursts are returned one at a time, in AR order, never interleaved. Write responses are returned in AW order. This satisfies the AXI per-ID ordering rule for any mix of IDs.
- Reads and writes are **not** ordered with respect to each other. If a read overlaps a write to the same byte, it may return the old or the new value (see 3.6).

### 3.3 Bursts

| Type | Supported lengths | Address of beat *n* |
|---|---|---|
| FIXED | 1-16 beats | the start address on every beat |
| INCR | 1-256 beats | beat 0 = start address; beat n = Aligned(start) + n × 2^SIZE |
| WRAP | 2, 4, 8, 16 beats | like INCR, wrapping at the (2^SIZE × beats)-aligned boundary |

- `SIZE` ∈ {0,1,2} (1, 2 or 4 bytes). Narrow transfers use the byte lanes given by the beat address.
- An INCR burst may start **unaligned**. Only its first beat is unaligned.
- A WRAP burst must start aligned to its `SIZE`.
- INCR bursts must not cross a 4 KB boundary. This is the master's responsibility and the checker enforces it. The slave decodes the region on the **start address** only.
- **Strobes:** a byte is written only if its `WSTRB` bit is 1 **and** the lane is valid for that beat. The slave ANDs `WSTRB` with the valid-lane mask, as defensive design.
- `WSTRB = 0` on a beat is legal and writes nothing.

**Example, WRAP:** a 4-beat × 4-byte burst starting at 0x208 accesses 0x208, 0x20C, 0x200, 0x204 (the window is 0x200-0x20F).

**Example, unaligned INCR:** size 2 starting at 0x623 gives beat 0 = 0x623 (lane 3 only), then 0x624, 0x628, ...

### 3.4 Memory map

| Address range | Region | Accesses |
|---|---|---|
| `0x0000_0000` - `2^MEM_ADDR_W - 1` | SRAM | any legal burst |
| `CSR_BASE` - `CSR_BASE + 0xFFF` | CSR window | single beat, 32-bit, aligned only |
| anything else | - | **DECERR** |

### 3.5 Error responses

Each burst is classified **once**, when it starts processing. The first matching rule wins:

| # | Condition | Response | Cause name |
|---|---|---|---|
| 1 | Start address hits no region | DECERR | `CAUSE_DECODE` |
| 2 | AxBURST = 2'b11 (reserved) | SLVERR | `CAUSE_BURST_TYPE` |
| 3 | AxSIZE > 2 (wider than the bus) | SLVERR | `CAUSE_SIZE` |
| 4 | WRAP with length not 2/4/8/16 | SLVERR | `CAUSE_WRAP_LEN` |
| 5 | WRAP start not aligned to SIZE | SLVERR | `CAUSE_WRAP_ALIGN` |
| 6 | CSR access with len ≠ 0, size ≠ 2 or addr[1:0] ≠ 0 | SLVERR | `CAUSE_CSR_SHAPE` |
| 7 | CSR offset not implemented | SLVERR | `CAUSE_CSR_UNMAPPED` |
| 8 | SRAM **write** while `CTRL.WR_PROTECT = 1` | SLVERR | `CAUSE_WR_PROTECT` |

Rules for erroring bursts:

- **Error writes** accept all beats, modify nothing, and return the error on B.
- **Error reads** return ARLEN+1 beats, all with the error response and `RDATA = 0`.
- **EXOKAY** is never returned. Exclusive accesses (AxLOCK = 1) are treated as normal accesses and get OKAY, which in AXI means "exclusive failed".

### 3.6 Data visibility

- A write beat updates memory in the clock cycle of its W handshake.
- A read beat samples memory when it is loaded into the R output register. That happens between the AR handshake (or the previous R handshake) and its own R handshake.
- A read and a write to the same word in the same cycle: the read gets the **old** value.
- Practical consequence: a read that starts after the B response of a write always sees that write.

### 3.7 Ignored inputs

AxLOCK, AxCACHE, AxPROT, AxQOS and WLAST are ignored (no protection, caching or QoS behaviour).

### 3.8 Timing (best case, no back-pressure)

| Event | Latency |
|---|---|
| AR handshake → first RVALID | 2 cycles |
| Read throughput within a burst | 1 beat / cycle |
| Gap between two read bursts | 2 idle cycles |
| AW handshake → WREADY | 1 cycle (if the write engine is idle) |
| Last W handshake → BVALID | 1 cycle |
| Requests accepted before AxREADY drops | `OUTSTANDING` in the FIFO + 1 in the engine |

## 4. Reset

- `aresetn` is active low and **synchronous**. It must be held for at least 2 cycles.
- During and after reset, `BVALID` and `RVALID` are 0, and both FIFOs and both engines are empty or idle.
- All CSRs return to their reset values.
- SRAM contents are **not** reset: they are undefined (X in simulation) until written.

## 5. Registers (offset from `CSR_BASE`)

| Offset | Name | Access | Reset | Fields |
|---|---|---|---|---|
| 0x000 | `ID` | RO | `0xA41D_0100` | [31:0] IP identification / version 1.00 |
| 0x004 | `CTRL` | RW | 0 | [0] `WR_PROTECT`: 1 = SRAM writes return SLVERR. [1] `CNT_CLR`: write 1 to clear both counters; always reads 0. [31:2] reserved, read 0 |
| 0x008 | `STATUS` | W1C | 0 | [0] `SLVERR_SEEN`, [1] `DECERR_SEEN`: sticky, set when an error response completes |
| 0x00C | `WR_CNT` | RO | 0 | number of OKAY **SRAM** write bursts (incremented on B handshake; wraps around) |
| 0x010 | `RD_CNT` | RO | 0 | number of OKAY **SRAM** read bursts (incremented on the last R handshake) |
| 0x014 | `SCRATCH` | RW | 0 | [31:0] free scratch, byte-enable writable |

Priority rules:

- `CNT_CLR` wins over a counter increment in the same cycle.
- A hardware set of a `STATUS` bit wins over a software W1C in the same cycle.
- `WR_PROTECT` is sampled when a write burst **starts**. A CTRL write affects only bursts that start after its B response.

CSR traffic itself never changes the counters.

## 6. Out of scope / limitations

- Read and write data width other than 32 bits
- Exclusive access monitor, AxUSER, AxREGION, low-power interface
- Out-of-order or interleaved responses (always in order)
- ECC or parity on the SRAM
- The SRAM is modelled as flip-flops (`axi4_mem_ram.sv`). In an ASIC this file is replaced by an SRAM macro wrapper with one cycle of read latency, which needs a prefetch stage in `rd_ctrl` (an exercise in docs/03).
