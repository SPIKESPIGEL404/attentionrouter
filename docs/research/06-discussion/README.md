# 06 · Discussion and limitations

The [pilots](../05-results/README.md) show that screen observations, model reviews and replies can form a working loop. They do not establish whether a local router can safely skip reviews. The synthetic cases also cannot establish that users want sustained observation or that reminders change behavior.

## How to interpret the next comparison

| Observation | Alternative explanation to check |
| --- | --- |
| Both routes work on annotated signals but fail on screenshots. | The encoder may miss small text or a transition. Inspect matched perception errors before changing the router. |
| Compiled intents outperform raw wording. | Check whether the compiler added an unrequested rule or information unavailable to the raw-input arm. |
| The optimizer cuts calls. | Independently score skipped intervals. Reviewing only selected events can hide an increase in misses. |
| A generated head wins on familiar intents. | Test unseen intent families and measure generation cost before claiming generalization. |
| Users return to work after reminders. | Replay cannot establish causality. Compare live sessions and ask for retrospective approval. |

For each conclusion, cite a run, name the population and devices it supports, and describe a plausible failure case. Keep the fixed schedule if no route meets the [predeclared criteria](../04-experiments/README.md#routing-scorecard).
