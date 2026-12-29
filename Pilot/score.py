"""Small synthetic-only visual judgment pilot. Uses the existing OpenCode OAuth login."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time


root = Path(__file__).resolve().parents[1]
fixtures = root / ".build/Fixtures"
model = "openai/gpt-6.1-sol#low"
auth = json.loads(subprocess.check_output(["opencode", "auth", "list", "--format", "json"]))
methods = [c["method"] for p in auth if p["id"] == "openai" for c in p["connections"]]
if methods != ["oauth"] or os.getenv("OPENAI_API_KEY"):
    raise SystemExit("Requires a single OpenAI OAuth login and no OPENAI_API_KEY.")

with tempfile.TemporaryDirectory(prefix="opennag-pilot-") as directory:
    cases = json.loads(subprocess.check_output([fixtures], cwd=directory))
    for arm, indices, offsets in [("multi", range(4), [0, 30, 50, 60]), ("single", [3], [0])]:
        for index, case in enumerate(cases):
            prompt = (
                "Vision evaluation. No tools. Output one bare JSON object with exactly these keys: "
                "assessment, action, message. Use null for message when silent. "
                f"Images attached in chronological order at offsets in seconds: {offsets}.\n"
                + case["prompt"]
            )
            args = ["opencode", "run", "--archived", "-m", model]
            for n in indices:
                args.extend(["-f", f"{index}-{n}.jpg"])
            start = time.monotonic()
            try:
                response = subprocess.check_output(args + [prompt], cwd=directory, timeout=60, text=True)
                result = subprocess.run([fixtures, response.strip()], cwd=directory, capture_output=True, text=True)
                action = result.stdout.strip() if result.returncode == 0 else "invalid"
            except subprocess.TimeoutExpired:
                action = "timeout"
            print(arm, index + 1, case["expected"], action, round(time.monotonic() - start, 2), flush=True)
