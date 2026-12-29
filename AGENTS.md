# Engineering principles

- Keep changes small. Add abstractions when a second implementation needs them.
- Put portable runtime logic and production local inference in `engine/` (Rust), experiments and scoring in `lab/` (Python), and native Apple integration in `apps/opennag/`.
- Keep shared inputs in `benchmarks/` synthetic. Separate labels from observations. Keep weights, private data and generated traces out of Git.
- Preserve the fixed review baseline and the distinction between requesting a review and interrupting a user.
- Run `make test-engine` and `make benchmark` for routing changes, `make check` on macOS for OpenNag changes. Device and cloud pilots are separate, opt-in checks.
- Update the relevant source of truth in `docs/`. Distinguish proposed designs and targets from measured results.
