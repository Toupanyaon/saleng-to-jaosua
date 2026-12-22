# Dev tool: talks to Roblox Studio's own MCP server (Studio must be open, MCP turned on in Assistant).
# Keeps one StudioMCP.exe running and exposes it on 127.0.0.1:8799.
#   GET  /tools            -> tool list (json)
#   POST /call {name,args} -> text parts joined; images saved to SHOTS
import base64, glob, itertools, json, os, subprocess, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

# Screenshots go to a temp folder (or STUDIO_SHOTS), never into the repo.
SHOTS = os.environ.get("STUDIO_SHOTS") or os.path.join(tempfile.gettempdir(), "studio-shots")
os.makedirs(SHOTS, exist_ok=True)
# The newest installed Studio.
EXE = max(glob.glob(os.path.expandvars(r"%LOCALAPPDATA%\Roblox\Versions\*\StudioMCP.exe")), key=os.path.getmtime)
p = subprocess.Popen([EXE], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
pending = {}
lock = threading.Lock()
ids = itertools.count(10)


def reader():
    for line in p.stdout:
        try:
            m = json.loads(line)
        except Exception:
            continue
        ev = pending.get(m.get("id"))
        if ev:
            ev["msg"] = m
            ev["event"].set()


threading.Thread(target=reader, daemon=True).start()


def rpc(method, params, timeout=600):
    i = next(ids)
    ev = {"event": threading.Event()}
    pending[i] = ev
    with lock:
        p.stdin.write((json.dumps({"jsonrpc": "2.0", "id": i, "method": method, "params": params}) + "\n").encode())
        p.stdin.flush()
    if not ev["event"].wait(timeout):
        return {"error": "timeout"}
    pending.pop(i, None)
    return ev["msg"]


rpc("initialize", {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "claude-code", "version": "1"}})
with lock:
    p.stdin.write(b'{"jsonrpc":"2.0","method":"notifications/initialized"}\n')
    p.stdin.flush()
time.sleep(5)


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, text):
        b = text.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):
        r = rpc("tools/list", {})
        self.reply(json.dumps(r.get("result", r), ensure_ascii=False, indent=1))

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])).decode("utf-8"))
        r = rpc("tools/call", {"name": body["name"], "arguments": body.get("args", {})})
        if "error" in r:
            return self.reply("ERROR " + json.dumps(r["error"], ensure_ascii=False))
        parts = []
        for c in r["result"].get("content", []):
            if c.get("type") == "text":
                parts.append(c["text"])
            elif c.get("type") == "image":
                ext = "png" if "png" in c.get("mimeType", "png") else "jpg"
                path = os.path.join(SHOTS, f"shot_{int(time.time()*1000)}.{ext}")
                open(path, "wb").write(base64.b64decode(c["data"]))
                parts.append("[image saved] " + path)
        if r["result"].get("isError"):
            parts.insert(0, "TOOL ERROR")
        self.reply("\n".join(parts))


ThreadingHTTPServer(("127.0.0.1", 8799), H).serve_forever()
