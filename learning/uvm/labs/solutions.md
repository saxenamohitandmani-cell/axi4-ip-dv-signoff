# Worked lab solutions

Times describe the saved runs. Every new process begins in reset. UVM log timestamps in this build are in ps, with 1000 ps per ns. A report can occur after the first observable error.

## 1 · Factory

The request already differs at 45 ns. At 65 ns the DUT receives A5 in the normal run and 11 in the faulty run. At 105 ns the corresponding read returns the byte that was supplied. The DUT and bus model agree in both. The type override was skipped. The specialized signature is checked independently with FACTORY at 110 ns. Restore the override before the factory creates the object. Direct new on the base class bypasses that substitution. A second test could override only one sequence creation context and check both types.

## 2 · Stability

The write starts with 5A at 45 ns. The 55 ns access has ready low, so neither the peripheral nor the completed-transfer scoreboard retires it. The driver flips bit zero before 65 ns, where 5B is accepted in the faulty run. At 105 ns the read returns 5B. The scoreboard updates from accepted writes, so its predicted value is also 5B. The monitor compares every access with the setup snapshot and reports APB_HOLD at 65 ns. Hold all required write signals until acceptance. An independent comparison with the issued operation would also help.

## 3 · Handles

| Time | New objects | One reused object |
| --- | --- | --- |
| 65 ns | A holds W12 | A holds W12 |
| 105 ns | A holds W12, B holds W34 | A and A both hold W34 |
| 145 ns | A holds W12, B holds W34, C holds R34 | A, A and A all hold R34 |

The last read has write-data wires equal to zero and read data equal to 34. The previous two records change. Pin traces are identical. The ALIAS check runs at 150 ns. Allocate a new object on every completed observation, or correctly clone before storage. A consumer that clones after a later publication already lost the old fields.

## 4 · FIFO

| Time | Operation | Expected post-state | Result |
| --- | --- | --- | --- |
| 65 ns | Push 2A | [2A] | Success |
| 105 ns | Push 6B | [2A, 6B] | Success |
| 145 ns | Push EE | [2A, 6B] | Rejected |
| 185 ns | Read count | [2A, 6B] | 2 |
| 225 ns | Pop | [6B] | Expected 2A. Fault returns 6B. |
| 265 ns | Pop | Empty | 6B |
| 305 ns | Pop | Empty | Rejected |
| 345 ns | Read count | Empty | 0 |

READBACK flags the first pop. The faulty mux selects the other storage entry while full. The pointer still advances, so final occupancy looks fine. Use the correct read pointer. A pair of identical bytes hides this data-selection error. Vary payloads and check order independently of occupancy.

## 5 · Register prediction

The successful write at 65 ns presents D6. The faulty DUT masks bit 7, leaving 56. After write prediction the model still expects D6. At 105 ns the bus read returns 56 and the independent scoreboard emits READBACK. After the completed RAL read the mirror also contains 56. At 110 ns the test compares the returned byte to its independent D6 expectation and emits RAL_DATA. Repair the write mask. A write with bit 7 clear is a useful passing control, but cannot demonstrate the fix by itself.

## 6 · W1C

The old value is 0F. For a write of 05, the correct low byte is `0F & ~05 = 0A`. The mutant retains `0F & 05 = 05`. The read at 145 ns reports READBACK. Zero must preserve all existing flags. FF must clear all implemented flags. If hardware can set bits simultaneously, agree on priority per bit and predict from the same sampled old value and event set. Neither priority is universal.

## 7 · Closure

A rejected COUNT write, rejected unmapped write and rejected unmapped read were missing. The test attempts COUNT at 65 ns, reads COUNT at 105 ns, writes the sampled offset 60 hex at 145 ns, reads it at 185 ns and checks CTRL at 225 ns. COUNT and CTRL readbacks help detect unintended side effects. The faulty DUT returns success on the COUNT write. BUS_ERR fires at 65 ns even though COUNT stays zero. The response must be correct at completion, so a later indication cannot repair the transfer.

The count grows from 9 to 12 cases with one new scenario. A hit says nothing about every address, arbitrary reset, multiple wait lengths or disabled byte lanes. Add a targeted requirement before extending the denominator.
