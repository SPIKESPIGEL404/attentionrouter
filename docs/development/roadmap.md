# Roadmap

**Current milestone:** compare explicit temporal programs and neural routers on the same timestamped sessions against the fixed 10-second baseline.

## Now

- [x] Replay a [synthetic signal stream](../../benchmarks/README.md) with gaps through fixed ticks and one sustained condition. Score both traces in Python.
- [ ] Extend the shared inputs with feedback and the trace with model scores when the first neural candidate needs them.
- [ ] Compare screen encoders on the same inputs.
- [ ] In parallel, test intent compilation and prototype neural routers on synthetic sequences. Replay both approaches on a common signal stream.

## Next

- Repeat the [controlled comparisons](../research/04-experiments/README.md) on held-out screen sessions.
- Run candidates in [shadow mode](architecture.md#integration-sequence) and measure device cost on macOS and iPhone.
- Test whether recompilation reduces redundant reviews without increasing missed events.

## Later

Use the [routing scorecard](../research/04-experiments/README.md#routing-scorecard) to decide whether to replace fixed reviews. Explore simultaneous intents and predictive representations once the single-intent comparison identifies a bottleneck.
