"""One synthetic, on-demand GPT review from an installed iOS Simulator debug build."""
import base64
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile


class Pilot(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        size = int(self.headers.get("Content-Length", 0))
        if self.path != path or not 0 < size < 4_000_000:
            self.send_error(400)
            return
        body = json.loads(self.rfile.read(size))
        system, user = body["messages"]
        content = user["content"]
        context = json.loads(content[0]["text"])
        if (len(content) != 9 or context["events"] or
                context["commitment"]["goal"] != "Keep me focused on my Swift lesson. Remind me if I drift into entertainment."):
            self.send_error(400)
            return
        prompt = ("Visual assessment only. Do not use tools. Return one bare JSON object with exactly "
                  "assessment, action and message. For silence use null for message.\n"
                  + system["content"] + "\n" + "\n".join(item["text"] for item in content if item["type"] == "text"))
        with tempfile.TemporaryDirectory(prefix="opennag-ios-") as directory:
            command = ["opencode", "run", "--archived", "-m", "openai/gpt-6.1-sol#low"]
            for number, item in enumerate(content[2::2]):
                url = item["image_url"]["url"]
                filename = f"{number}.jpg"
                Path(directory, filename).write_bytes(base64.b64decode(url.split(",", 1)[1], validate=True))
                command += ["-f", filename]
            result = subprocess.check_output(command + [prompt], cwd=directory, timeout=17)
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(result)
        print("Received 4 generated iOS frames. GPT:", json.loads(result)["action"])
        self.server.completed = True


auth = json.loads(subprocess.check_output(["opencode", "auth", "list", "--format", "json"]))
methods = [c["method"] for p in auth if p["id"] == "openai" for c in p["connections"]]
if methods != ["oauth"] or os.getenv("OPENAI_API_KEY"):
    raise SystemExit("Requires one OpenAI OAuth login and no OPENAI_API_KEY.")
path = "/" + secrets.token_urlsafe(32)
with HTTPServer(("127.0.0.1", 0), Pilot) as server:
    server.timeout = 30
    server.completed = False
    env = dict(os.environ, SIMCTL_CHILD_OPENNAG_SAMPLE_ENDPOINT=f"http://127.0.0.1:{server.server_port}{path}")
    subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process",
                    sys.argv[1] if len(sys.argv) > 1 else "booted", "org.opennag.mobile"], env=env, check=True)
    server.handle_request()
    if not server.completed:
        raise SystemExit("Synthetic review did not complete.")
