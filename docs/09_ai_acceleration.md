# 09 - AI-Accelerated Verification

> Phase 9. Where AI actually saves time in DV today, how the tools in `ai/` implement it, and how to use the same ideas at work, safely.

## 1. The honest picture

AI does **not** replace the checker, the spec owner or sign-off. It removes **toil**: reading 300 failing logs, guessing which knob closes a coverage hole, writing the first draft of a plan row or an assertion. Every tool here follows the same pattern:

```
deterministic analysis (always)  +  optional LLM layer (--llm)  ->  DRAFT for a human
```

So the tools work with no API key and no network. The LLM layer adds hypotheses, which are labelled as such.

## 2. The tools

| Tool | Problem | Classic technique | LLM layer (`--llm`) |
|---|---|---|---|
| `ai/triage.py` | 200 failing runs, where to start? | **signature normalisation** (strip hex, numbers, times, paths) + **fuzzy clustering** (difflib) + **earliest-failure reproducer** + rule-based hints | root-cause hypotheses from the log excerpt + spec |
| `ai/cov_advisor.py` | 40 coverage holes, what to change? | parse `vcover` report → **rule table** hole → knob change / directed test (`cov_knob_map.json`) | constraint / sequence code for holes without a rule, or "this looks unreachable, waive it" |
| `ai/cdg_loop.py` | coverage closure takes weeks | **coverage-directed generation**: closed loop regress → holes → knobs → regress | swap the policy for an LLM or a learned one |
| `ai/spec2vplan.py` | is the plan complete? | - | **gap analysis** spec vs. plan, new CSV rows, SVA candidates |
| `ai/llm.py` | one safe place to call Claude | - | streaming, effort control, refusal handling, offline fallback |

```bash
make ai_selftest
python3 ai/triage.py regress_out/latest/results.json                  # offline
python3 ai/triage.py regress_out/latest/results.json --llm            # + hypotheses
python3 ai/cov_advisor.py regress_out/latest/cov_functional.txt
python3 ai/cdg_loop.py --suite cdg --iters 5
python3 ai/spec2vplan.py --offline        # writes the prompt; paste it into Claude yourself
```

LLM setup: `pip install anthropic`, then `export ANTHROPIC_API_KEY=...` or `ant auth login`. The model defaults to `claude-opus-5-5`; override it with `AXI_DV_LLM_MODEL`. Effort is set with `AXI_DV_LLM_EFFORT` (`low` … `max`; default `high`).

## 3. The concepts behind them (what to say in an interview)

- **Failure signatures and clustering.** The same root cause produces the same message with different numbers. Normalising, then clustering, turns N failures into K bugs. This is the core of commercial triage tools.
- **First-failure debugging.** Within a cluster, the run that fails earliest has the least noise. Always debug that one.
- **Coverage-directed generation (CDG).** Coverage is the reward, knobs are the action space, and the regression is the environment. The rule table is a hand-written policy. A multi-armed bandit (try a knob change, keep it if holes went down) is the next step, and the literature uses Bayesian optimisation or RL on the same loop. The knob layer is what makes all of this possible without editing SV code.
- **Test ranking.** `vcover ranktest` finds the minimal set of tests that reach the same coverage. That makes a faster "smoke" suite.
- **LLM as reviewer and drafter.** LLMs are good at reading specs and logs, proposing hypotheses and writing first drafts of SVA and sequences. They are unreliable at exact cycle reasoning and invent signal names when context is missing. That is why the prompts include the real source files, and why every output is a draft.

## 4. Prompt playbook (copy these for daily work)

Templates are in `ai/prompts/`. The rules that make them work:

1. **Give the evidence, not a summary**: the log excerpt *before* the first error, the exact assertion source, the spec section.
2. **Ask for ranked hypotheses plus how to confirm each one**, not for "the answer".
3. **Constrain the vocabulary**: "use only signal names that appear above".
4. **Ask for the check, not just the fix**: "and which assertion would have caught this earlier?"

## 5. Using this at your job

- **Confidentiality first.** RTL, specs and logs are company IP. Use only an approved, enterprise-contracted LLM endpoint, or keep to the offline/deterministic parts. The tools never send anything unless you pass `--llm`.
- The deterministic parts (`triage.py` clustering, the knob loop, `regress.py` verdict rules) are pure Python with no dependencies. You can use them on any Questa / VCS / Xcelium log by adjusting the regexes.
- Start small: run `triage.py` on last night's regression and compare its clusters with what the team concluded by hand. If they match, you have just saved that time every day.
