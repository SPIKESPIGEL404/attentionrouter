# Roadmap

**Current milestone:** compare explicit temporal programs and neural routers on the same timestamped sessions against the fixed 10-second baseline.

## Now

- Define shared observations, feedback, decision scores and replay timing, including gaps.
- Build the fixed baseline and compare screen encoders on the same inputs.
- In parallel, prototype an Attention Program on labeled signals and neural routers on synthetic sequences. Replay both on a common signal stream.

## Next

- Repeat the [controlled comparisons](../research/04-experiments/README.md) on held-out screen sessions.
- Run candidates in [shadow mode](architecture.md#integration-sequence) and measure device cost on macOS and iPhone.
- Test whether recompilation reduces redundant reviews without increasing missed events.

## Later

Use the [routing scorecard](../research/04-experiments/README.md#routing-scorecard) to decide whether to replace fixed reviews. Explore simultaneous intents and predictive representations once the single-intent comparison identifies a bottleneck.
