# 04 · Experiments

Two studies isolate different decisions. **Routing** varies when System 2 is called. The [visual input study](visual-input.md) varies what System 2 sees. Keep their arm IDs and outcomes separate.

## Attention Router experiments

Test the [Personal Attention Engine proposal](../../development/architecture.md#personal-attention-engine-proposal) against the existing fixed schedule. Evaluate Attention Program and Neural Compilation in parallel. Neither approach, nor a combination of them, is presumed to win.

### Comparisons

| Arm | Routing strategy | What it isolates |
| --- | --- | --- |
| R0 | Current 10-second review schedule | Cost, timing and misses of the shipped baseline |
| R1 | Local visual change plus elapsed time | How far can we get without semantic understanding? |
| R2 | Match visual features to the raw intent, then to compiled examples and exceptions | Does compilation improve on the user's words alone? |
| R3 | Attention Program: semantic signals plus explicit duration, count, sequence and absence operators | When do interpretable temporal rules help? |
| R4a | One shared neural router conditioned on cached intent representations | Can shared weights handle unseen intents? |
| R4b | A trained network generates a small decision head for each intent over shared features | Do specialized parameters improve routing enough to justify their cost? |
| R5 | Combine program and neural scores, with a fixed rule for disagreement | Do the two routes make complementary errors? |

Start R3, R4a and R4b with the same intent specification, frozen visual features, time signals, review history and user corrections. Compare both neural variants with and without compilation. Enforce explicit user constraints in every arm. Freeze the System 2 reasoner, frame-selection rule, provider, prompt and Gentle policy. Run R5 only after scoring its components separately.

### Separate perception from routing

First feed hand-labeled events to R3 and synthetic behavior sequences to the neural prototypes. Compare all three on the same idealized signal stream before swapping in real visual features. This distinguishes a missed event caused by the encoder from a timing or decision error. Never feed evaluation labels into the screen-only comparison.

For the first semantic baseline use a pretrained image–text pair such as MobileCLIP or SigLIP. Test [V-JEPA 2.1](https://arxiv.org/abs/2603.14482) or [GUI-JEPA](https://arxiv.org/abs/2610.36877) features separately with trained alignment to intent. A visual-only encoder cannot be assumed to share a text encoder's coordinates. Compare the same temporal head with and without an auxiliary future-embedding loss. Prediction error alone can miss a long, predictable scroll.

### Time and intent challenges

Use the same timeline with different declared intents, then the same intent across different apps. Include quiet sessions with no reason to delegate. Test beyond self-control without adding new product actions.

| Replay | Contrast to test |
| --- | --- |
| One continuous minute in a feed vs six ten-second visits | Sustained use vs accumulated time; include a capture gap around the threshold. |
| Ten brief visits to a price chart | Repetition within a window even when each visit is short. |
| Customer reply → feed vs feed → customer reply | Identical screens in a different order. |
| Repeated compiler failure vs different errors during progress | A standing request for debugging help; distinguish repetition from useful iteration. |
| Meeting ends, then the user becomes available | Wait for the second condition before reviewing a pending reminder. |
| Same tutorial under “avoid entertainment” and “notice repeated rewinds” | The declared intent changes which evidence matters. |
| Same screen before and after a user correction | Re-evaluate new evidence without repeatedly asking about a resolved exception. |

Split by source session before creating overlapping windows. Hold out entire intent families, people and apps where possible; report each generalization test separately. Use synthetic or separately consented study material. Authorization to review a screen does not authorize a training dataset.

### Label and replay decisions

1. **Label opportunities, not frames.** Mark the earliest justified review and the last useful time for each event. Label intervention windows separately. Include ambiguous and no-review intervals. Have humans adjudicate disputed labels; GPT can suggest candidates but `stay_silent` is not a `WAIT` label.
2. **Replay forward only.** Start at about 1 FPS, preserving real timestamps and gaps. At each decision expose only the observed prefix. First compare scores with identical scripted histories; then let each arm see only the results of its own previous reviews. A skipped call cannot supply a future feature.
3. **Check what the router skips.** Score all labeled windows, including those with no calls. On approved replay material, sample `WAIT` intervals independently and compare reviewing now with waiting 10 or 30 seconds. Fixed ticks alone can miss short events. Offline replay measures detection and timing, not how a real user would have reacted.
4. **Test improvement separately.** Freeze both initial routers. Let System 2 propose revisions using development errors and corrections only. Compare original and revised versions on fresh sessions in shadow mode. Track missed events as well as redundant calls; fewer calls alone do not establish learning. Reject changes to the user's intent or grants.

### Routing scorecard

Match the first timely delegation to each opportunity. Report raw counts, timely event recall, useful reviews per call, early and repeated calls, missed windows, and median/p95 delay from the earliest justified review. Score actual reminders separately using the [intervention metrics](visual-input.md#score-decisions-not-frames).

Plot recall against actual System 2 calls per hour. Count retries, audits and fallback reviews; report compiler and optimizer costs separately and amortized over the intent's lifetime. Measure local energy, memory, thermal state and latency against capture alone and R0, first on macOS and then on an unplugged iPhone. Record one-intent and multi-intent cost. Verify Python and Rust produce matching decisions on the same fixtures before comparing deployment speed.

**Exploratory targets, not results:** ≥95% timely event recall, ≥90% fewer review calls than measured R0, p95 delegation delay ≤10 seconds for immediate tasks, and no increase in false interventions per on-task hour. Tune thresholds only on development data. A 120-second fallback alone would use about 30 calls per quiet hour, nearly the entire 36-call budget implied by a fully utilized R0. Measure it as a separate variant.

Prefer the simplest route that meets the agreed recall, timing, privacy and resource limits on held-out sessions. If none does, keep fixed reviews. Confirm any apparent win in live shadow mode before enabling routed calls.
