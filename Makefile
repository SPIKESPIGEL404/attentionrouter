.PHONY: build run check test-engine benchmark

build run check:
	$(MAKE) -C apps/opennag $@

test-engine:
	cargo test --locked --manifest-path engine/Cargo.toml
	python3 -m unittest discover -s lab

CASE := benchmarks/feed
OUTPUT := .artifacts/runs/feed
REPLAY := cargo run --quiet --locked --manifest-path engine/Cargo.toml --

benchmark:
	mkdir -p $(OUTPUT)
	$(REPLAY) fixed $(CASE)/observations.jsonl > $(OUTPUT)/fixed.jsonl
	$(REPLAY) program $(CASE)/observations.jsonl $(CASE)/program.json > $(OUTPUT)/program.jsonl
	python3 lab/evaluate.py $(CASE) $(OUTPUT)/fixed.jsonl $(OUTPUT)/program.jsonl
