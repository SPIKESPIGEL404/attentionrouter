# Shared replay fixtures

Run `make benchmark` at the repository root with Cargo (Rust 2024 edition) and Python 3.10+. The first build fetches Rust dependencies. Replay uses synthetic signals only, without screen capture, API calls or model downloads.

## Feed smoke test

The [request](feed/intent.txt) asks for one review after three continuous seconds of scrolling. The [program](feed/program.json) is hand-compiled, a reference for [compiler experiments](../lab/intent-prompt.md). It is not a trained router or an evaluation of a vision encoder.

| File | Consumer | Contract |
| --- | --- | --- |
| `observations.jsonl` | Rust and candidate routers | One `{t_ms, signals}` per sample. Strictly increasing session-relative milliseconds, boolean signals. |
| `program.json` | Rust `program` | A named signal and positive `for_ms` duration. Delegate once per sustained run. False, missing evidence or a gap over 1,500 ms breaks continuity in this 1 Hz fixture. |
| `.artifacts/runs/feed/*.jsonl` | Python scorer | One `{t_ms, action}` per input timestamp, in order. `WAIT` or `DELEGATE`, never a user-facing action. |
| `windows.json` | Python scorer only | Sorted, non-overlapping inclusive `[start_ms, end_ms]` review opportunities. First call counts, subsequent calls are repeats. |

The fixed control delegates at the first sample at or after each ten-second boundary, skipping missed ticks. It approximates scheduling only, without network latency, in-flight work or delivery. In this fixture it fires at 10 s (outside) and 20 s (timely). The program fires at 5 s and 19 s. The brief visit at 8 s and gap from 12 to 16 s must not trigger reviews.

To compare another trace from the repository root:

```sh
python3 lab/evaluate.py benchmarks/feed .artifacts/runs/feed/fixed.jsonl path/to/candidate.jsonl
```

Keep only synthetic cases in Git. See the [study protocol](../docs/research/04-experiments/README.md) for held-out comparisons.
