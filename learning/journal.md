# Engineering lab record

Copy this into `practice/` for each experiment. Preserve important logs before cleaning builds.

| Field | Your evidence |
|---|---|
| Requirement and scope | Project, plan ID, expected behavior and assumptions |
| Hardware sketch | Inputs, registers, reset, enable, outputs and critical path candidate |
| Prediction | Three consecutive edges with input, old state, next state and output |
| Reproduction | Commit, simulator, version, seed, command and configuration |
| First divergence | Cycle, channel, expected, actual and waveform signals |
| Competing hypotheses | One RTL cause, one testbench cause, observation distinguishing them |
| Root cause and fix | Smallest failing input, changed line and design trade-off |
| Regression | Failing test before, same test after, extra seeds and assertions |
| Coverage | Bin before, bin after, unreachable bins and justification |
| Remaining risk | Untested configuration, missing tool or physical constraint |
| Personal contribution | What you wrote, changed, proved or debugged yourself |

## Worked example from an injected failure

The SECDED lab returned 80000000 for input 00000000 with mask 0080000000. The mask has one bit set. The expected flags were corrected=1 and uncorrectable=0. The observed flags were reversed. A useful next experiment compares adjacent high data bits with the overall parity bit. If only the highest data bit fails, inspect the syndrome range before changing the parity equations. Record the result of your own rerun.
