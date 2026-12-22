# Call a Studio MCP tool through bridge.py.
#   python st.py <tool> '<json args>'     or     python st.py <tool> @file.json
#   python st.py lua <file.luau> [edit|server|client]   (execute_luau with code from a file)
import json, sys, urllib.request

name = sys.argv[1]
if name == "tools":
    print(urllib.request.urlopen("http://127.0.0.1:8799/").read().decode("utf-8"))
    sys.exit()
if name == "lua":
    args = {"code": open(sys.argv[2], encoding="utf-8").read()}
    if len(sys.argv) > 3:
        args["datamodel_type"] = sys.argv[3]
    name = "execute_luau"
else:
    raw = sys.argv[2] if len(sys.argv) > 2 else "{}"
    args = json.load(open(raw[1:], encoding="utf-8")) if raw.startswith("@") else json.loads(raw)
req = urllib.request.Request(
    "http://127.0.0.1:8799/",
    data=json.dumps({"name": name, "args": args}).encode("utf-8"),
    headers={"Content-Type": "application/json"},
)
sys.stdout.reconfigure(encoding="utf-8")
print(urllib.request.urlopen(req, timeout=900).read().decode("utf-8"))
