# 03 · Method

**Proposal.** Given a standing intent, timestamped observations, prior review results and user feedback, estimate whether a review is useful **now**. The local policy thresholds a score into `WAIT` or `DELEGATE`. Waiting continues observation; delegation requests reasoning. Neither decision authorizes an intervention.

## Common inputs

System 2 compiles the original wording, exceptions and explicit time conditions into a versioned specification with proposed observable signals, examples and counterexamples. Keep the original text for comparison. The runtime enforces user limits independently of the compiler.

At time *t*, System 1 sees only the observed prefix through *t*. Share visual features, timestamps and elapsed-time features across the candidate routers. Track prior assessments, corrections and time since the last review per intent. A capture gap is unknown evidence, not a period of confirmed inactivity.

## Parallel approaches

| Candidate | What the intent changes | Example: “check whether I keep returning to the feed” |
| --- | --- | --- |
| R3 · Attention Program | A declarative program combines semantic signals with duration, count, order and cooldown operators. | Count distinct returns within a window, not frames showing a feed. |
| R4a · Shared neural router | Cached intent tokens condition a shared decision network. | Score the observed sequence under a repeated-visit intent and a continuous-use intent. |
| R4b · Generated head | A trained local network maps the encoded intent to a small decision head over shared behavior features. | Generate the head once per intent revision, then score incoming events locally. |

Compare each independently before combining scores. For explicit durations, use observed elapsed time. For example, a ten-second gap cannot add ten seconds of evidence toward a continuous-use threshold.

## Feedback

System 2 also acts as a reasoner on delegation and an optimizer during a slower review of failures. Distinguish immediate session feedback from revisions to the compiled strategy. Compare proposed revisions with the previous version on independent sessions. Keep intent, permissions and action policy fixed.

See the [runtime boundaries](../../development/architecture.md#runtime-boundaries) and [controlled comparisons](../04-experiments/README.md).
