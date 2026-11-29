# Prompt: root-cause hypotheses for one failing test

You are a senior design-verification engineer. A simulation of <IP NAME> failed.
Give the 3 most likely root causes, ranked. For each one: the evidence for it in the
material below, the exact signal/cycle to look at in the waveform to confirm or reject it,
and the file most likely involved. Use only signal names that appear below.
Finally: which assertion or check would have caught this earlier?

## First error (verbatim)
<paste the first UVM_ERROR / ** Error line>

## 30 log lines before the first error
<paste>

## The failing check (source)
<paste the assertion / scoreboard function>

## Relevant spec section
<paste>
