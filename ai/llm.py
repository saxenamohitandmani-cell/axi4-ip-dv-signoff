#!/usr/bin/env python3
"""
llm.py - the ONE place this project talks to an LLM (Claude, via the official
`anthropic` Python SDK). Every AI tool in ai/ goes through ask().

Design rules (read docs/09_ai_acceleration.md):
  1. The LLM is OPTIONAL. Every tool works offline (deterministic analysis);
     --llm only adds a hypothesis / suggestion layer on top.
  2. Nothing is sent anywhere unless you pass --llm explicitly.
  3. If the SDK or credentials are missing, the prompt is written to a file so
     you can paste it into a chat window yourself ("offline LLM mode").
  4. The LLM proposes, the engineer disposes: outputs are drafts to review,
     never auto-applied to RTL or the testbench.

CONFIDENTIALITY: at work, sending RTL, specs or logs to an external service
usually needs approval from your company. Check policy first.

Setup:  pip install anthropic   and   export ANTHROPIC_API_KEY=...
        (or `ant auth login`; the SDK picks up the profile automatically)
"""
import os
import sys

DEFAULT_MODEL = os.environ.get("AXI_DV_LLM_MODEL", "claude-opus-5-5")
DEFAULT_EFFORT = os.environ.get("AXI_DV_LLM_EFFORT", "high")   # low|medium|high|xhigh|max


def _save_offline(prompt, system, out_path):
    with open(out_path, "w") as f:
        f.write("# ---- SYSTEM ----\n" + system + "\n\n# ---- USER ----\n" + prompt + "\n")
    print(f"[llm] offline mode: prompt written to {out_path} "
          f"(paste it into Claude, or install the SDK and set credentials)", file=sys.stderr)
    return None


def ask(prompt, system="You are a senior ASIC design-verification engineer.",
        max_tokens=32000, offline_path="llm_prompt.txt", model=DEFAULT_MODEL, effort=DEFAULT_EFFORT):
    """Send one request; return the text answer, or None (offline / refused / error)."""
    try:
        import anthropic
    except ImportError:
        return _save_offline(prompt, system, offline_path)

    try:
        client = anthropic.Anthropic()
        # Streaming avoids HTTP timeouts on long answers; get_final_message()
        # returns the complete message. Server-side fallbacks re-run the request
        # on another model if the first one declines (stop_reason == "refusal").
        with client.beta.messages.stream(
            model=model,
            max_tokens=max_tokens,
            system=system,
            output_config={"effort": effort},
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",
            messages=[{"role": "user", "content": prompt}],
        ) as stream:
            msg = stream.get_final_message()
    except anthropic.AuthenticationError:
        print("[llm] no valid credentials (set ANTHROPIC_API_KEY or run `ant auth login`)", file=sys.stderr)
        return _save_offline(prompt, system, offline_path)
    except anthropic.RateLimitError as e:
        print(f"[llm] rate limited - retry after {e.response.headers.get('retry-after', '?')} s", file=sys.stderr)
        return None
    except anthropic.APIStatusError as e:
        print(f"[llm] API error {e.status_code}: {e.message}", file=sys.stderr)
        return None
    except anthropic.APIConnectionError:
        print("[llm] network error - is the API reachable from this machine?", file=sys.stderr)
        return _save_offline(prompt, system, offline_path)

    if msg.stop_reason == "refusal":
        print("[llm] the request was declined; nothing returned", file=sys.stderr)
        return None
    text = "".join(b.text for b in msg.content if b.type == "text")
    if msg.stop_reason == "max_tokens":
        text += "\n\n[llm] (answer truncated at max_tokens)"
    return text
