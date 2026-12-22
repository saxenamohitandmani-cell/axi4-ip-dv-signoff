# 01 · SECDED memory protection

[Learning path](../../learning/README.md) · [RTL](rtl/secded.sv) · [First test](tb/tb_first.sv) · [Fault campaign](tb/tb_secded.sv) · [Proof](formal/check.sv)

A memory bit flips between a write and a read. Can the consumer still trust the word? This combinational block provides **single-error correction and double-error detection**. The two ports work independently, so the decoder can read a different address than the encoder writes. The testbench supplies the storage and fault model.

```mermaid
flowchart LR
  A[32 data bits] --> B[Encoder]
  B --> C[39 stored bits]
  C --> D[Inject faults in test]
  D --> E[Decoder]
  E --> F[Data and status]
```

## Build it on paper

1. Start with four data bits. Label seven positions 1 to 7. Reserve powers of two for parity, leaving positions 3, 5, 6 and 7 for data. Position 5 is binary 101, so a flip changes check bits 0 and 2. Their combined value, the **syndrome**, identifies position 5.
2. Scale to 32 data bits. Six check bits give 64 labels for the 38 positions plus the no-error label. A seventh bit makes the whole word even parity. The physical word keeps data in bits 31 through 0, checks in 37 through 32 and total parity in bit 38. Position 3 maps to physical bit 0.
3. Find `checks` in the RTL. The fixed loop describes XOR logic. It does not spend 38 clock cycles counting. The second loop selects the data bit to invert. Sketch where you would register the syndrome if this path missed timing. Delay the data and flags by the same latency.

| Injected changes | Total parity | Syndrome | Required result |
|---|---|---|---|
| None | Even | Zero | Original word, flags clear |
| Overall parity bit | Odd | Zero | Original word, corrected flag |
| One other bit | Odd | Position | Original word, corrected flag |
| Two distinct bits | Even | Nonzero | Uncorrectable flag, discard data |

Three or more changes may look like a correctable error. Correction here applies to the read result. A memory scrubber would need write-back logic.

## Verification plan

Run these from the repository root. Masks and words use hexadecimal without a prefix.

```bash
make first WORD=12345678 MASK=0
make first WORD=12345678 MASK=1
make first WORD=12345678 MASK=3
make first MASK=4000000000
make secded SEEDS=7 WAVES=1
make ecc_proof
```

| ID | Stimulus | Independent check |
|---|---|---|
| E1 | Four directed words and 32 random words per seed | Six fixed parity masks plus overall parity check the encoder |
| E2 | Every one of 39 single-bit locations per word | Compare data and both status flags |
| E3 | Every unordered pair, 39 × 38 / 2 = 741 per word | Require detection, forbid correction |
| E4 | Symbolic word and two six-bit indices | Yosys SAT proves status and valid data for all zero-, one- and two-bit masks |

In the [harness](formal/check.sv), shifting a 39-bit one by 39 or more gives zero. Equal indices cancel. The proof checks end-to-end behavior. The fixed masks also catch encoding layout errors that a matching encoder and decoder could hide.

**Your change** — Add a counter for corrected check bits versus corrected data bits. Predict the totals for 36 words before running. Then try the [class-based bench](../../learning/verification.md).
