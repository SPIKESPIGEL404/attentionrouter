# 01 · Introduction

OpenNag currently checks every ten seconds whether it can send a review. A person might spend twenty minutes replying to customers, then drift into unrelated posts without changing apps. A fixed timer repeatedly reviews the conversation; an app switch detector can miss the transition entirely.

We separate two decisions:

1. **Routing:** does the evidence justify another model call now?
2. **Intervention:** after that review, should OpenNag interrupt the user?

A useful review may rule out a distraction and end in silence. A router that never delegates is cheap but misses every opportunity.

## Hypotheses

- **Compilation:** observable examples and exceptions extracted from an intent improve timely delegation over matching the original wording alone.
- **Temporal reasoning:** duration, repetition and order distinguish events with similar final frames. Compare explicit operators with learned temporal representations, including gaps in observation.
- **Generalization:** a shared model or a generated decision head can route previously unseen intents without retraining on each new task.
- **Adaptation:** revising a strategy from earlier errors can reduce redundant calls without increasing missed opportunities on new sessions.

The [experiments](../04-experiments/README.md) test these hypotheses against fixed and low-cost baselines. A separate [visual input study](../04-experiments/visual-input.md) asks what the reasoner needs to see.
