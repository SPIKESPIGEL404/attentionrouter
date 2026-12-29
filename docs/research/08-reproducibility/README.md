# 08 · Reproducibility

## Existing pilots

Run `make test-engine` and `make benchmark` from the repository root to reproduce the [synthetic routing smoke test](../../../benchmarks/README.md). It verifies the data path, not model quality.

For OpenNag, work from `apps/opennag/`. The [acceptance log](../../development/acceptance.md) records the environment, procedures and limitations for the [synthetic visual pilot](../../development/acceptance.md#first-visual-pilot--apple-m4), [capture trial](../../development/acceptance.md#capture-and-energy), [iPhone](../../development/acceptance.md#ios-device) and [simulator](../../development/acceptance.md#ios-simulator). `make check` runs offline checks; it does not reproduce paid or physical-device experiments.

## Run record for new studies

Create one file here per run or paired comparison, named `YYYY-MM-DD-study-run.md`. Link it from [Results](../05-results/README.md). Use these fields:

| Field | Record |
| --- | --- |
| Protocol | Study, arm IDs, hypothesis, control, frozen thresholds, scoring and exclusions |
| Inputs | Dataset and split revisions, session counts, labeling procedure, approved use, synthetic fixture IDs |
| Model | Encoder, compiler and reasoner revisions, prompts or version IDs, backend, precision, seed |
| Execution | Commit, exact commands, dependency versions, device, OS, power source and sampling cadence |
| State | Frame history, time units, gap policy, feedback mode, reset boundaries and any fallback calls |
| Evidence | Aggregate counts, uncertainty, failures, deviations, and a link to the result row |

Record any use of models for compilation, annotation or analysis and how people verified their outputs. When raw inputs cannot be shared, describe the restriction and provide a synthetic reproduction case where possible.
