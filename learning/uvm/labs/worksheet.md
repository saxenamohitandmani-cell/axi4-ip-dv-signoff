# Diagnose the first divergence

Allow 15 to 25 minutes for one pair. First predict, then compare sampled pins, then inspect the class code and reports. Keep your hypothesis and observation separate. The solutions file includes the expected signatures and the line of reasoning.

| Lab | Faulty run prefix | First suspicious edge | Expected | Observed | First checker | Fix and second test |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 01_factory | | | | | |
| 2 | 02_wait | | | | | |
| 3 | 03_handles | | | | | |
| 4 | 04_fifo | | | | | |
| 5 | 05_ral | | | | | |
| 6 | 06_w1c | | | | | |
| 7 | 07_closure | | | | | |

## 1 · Which type was created?

The specialized sequence must supply A5. Locate the first setup and final read in both runs. Does the DUT implement a different write policy, or did the request differ? Locate the factory request, the override and the signature function. Explain how explicitly constructing the base type would affect the test.

## 2 · Stability across a wait

Data and write controls must stay constant from setup through completion. Read the samples at 45, 55, 65 and 105 ns. Which are completed transfers? Which signal first violates the rule? Explain why logging a successful comparison of read data against stored write data is insufficient.

## 3 · A history that changes

Create a row of handles and a row of values after each publication. Use A, B and C for fresh objects, then repeat using only A. How many entries are incorrect after the last read? Can any external pin distinguish the two runs? Identify the point where a defensive clone could help.

## 4 · Queue state under errors

Write a queue snapshot after each accepted access. Include the full push, empty pop and COUNT reads. Which operation first returns an incorrect byte? Could the end count still be correct? Change one byte in your imagined stimulus so that swapping two entries becomes invisible.

## 5 · Register prediction

Draw columns for the request, hardware, expected CTRL value, observed read and mirror. Fill them at reset, after a D6 write, at the read edge and after read prediction. Which column can change when a read returns? Explain why two errors can indicate one defect.

## 6 · Clear-on-write behavior

For FLAGS=0F and mask=05, calculate the correct result and a result that keeps only the selected bits. How would masks 00 and FF separate the two policies? Explain the additional rule needed if hardware can set a flag on the same edge.

## 7 · Close a measured gap

Use the first six normal traces to name the three missing classes. Audit the class list in coverage.py. Why are two new readbacks useful even if they add no new bins? Does rejecting a COUNT write later than required constitute success? Propose one requirement the 12 bins cannot establish.

## Exit check

Pick one new mutant. Write down how to enable it, the expected report ID and multiplicity, the earliest cycle where the defect can be seen, a legal control case and the coverage bin that exercises it. Add it in a working copy. Update the runner only after verifying that the intended checker identified the new defect.
