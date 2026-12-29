"""Score decision traces without exposing review windows to the router."""
import argparse
import json
from pathlib import Path


def score(windows, timestamps, trace):
    """Match one call per inclusive window; classify later calls separately."""
    previous = -1
    for start, end in windows:
        if not previous < start <= end:
            raise ValueError("expected ordered, non-overlapping review windows")
        previous = end

    calls = repeats = outside = 0
    delays = {}
    index = 0
    for t, row in zip(timestamps, trace, strict=True):
        if row["t_ms"] != t or row["action"] not in ("WAIT", "DELEGATE"):
            raise ValueError(f"invalid decision at {t} ms")
        if row["action"] == "WAIT":
            continue
        calls += 1
        while index < len(windows) and windows[index][1] < t:
            index += 1
        if index == len(windows) or t < windows[index][0]:
            outside += 1
        elif index in delays:
            repeats += 1
        else:
            delays[index] = t - windows[index][0]

    return {
        "calls": calls,
        "timely": len(delays),
        "missed": len(windows) - len(delays),
        "repeats": repeats,
        "outside": outside,
        "delays_ms": list(delays.values()),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", type=Path)
    parser.add_argument("traces", type=Path, nargs="+")
    args = parser.parse_args()
    windows = json.loads((args.case / "windows.json").read_text())
    with (args.case / "observations.jsonl").open() as stream:
        timestamps = [json.loads(line)["t_ms"] for line in stream]
    if not timestamps or any(a >= b for a, b in zip(timestamps, timestamps[1:])):
        parser.error("expected a nonempty timeline with increasing timestamps")
    for path in args.traces:
        with path.open() as stream:
            result = score(windows, timestamps, map(json.loads, stream))
        print(json.dumps({"trace": path.stem, **result}))


if __name__ == "__main__":
    main()
