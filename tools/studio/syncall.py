# Make Studio (Edit) match every src file in the repo; report only what differed.
import json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

sys.stdout.reconfigure(encoding="utf-8")
from play import call
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
files = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard", "src"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8").stdout.split()
roots = {"src/server": "game.ServerScriptService.Server", "src/client": "game.StarterPlayer.StarterPlayerScripts.Client", "src/shared": "game.ReplicatedStorage.Shared"}
def sync(f):
    if not f.endswith(".luau") or not os.path.exists(ROOT + "/" + f): return None
    top = "/".join(f.split("/")[:2]); rest = f.split("/")[2:]
    name = rest[-1][:-5]; cls = "ModuleScript"
    if name.endswith(".server"): name, cls = name[:-7], "Script"
    elif name.endswith(".client"): name, cls = name[:-7], "LocalScript"
    src = open(ROOT + "/" + f, encoding="utf-8").read()
    path = json.dumps(rest[:-1]); eq = "=" * 6
    code = f"""local HttpService = game:GetService("HttpService")
local parent = {roots[top]}
for _, folder in HttpService:JSONDecode([=[{path}]=]) do
	local child = parent:FindFirstChild(folder)
	if not child then child = Instance.new("Folder") child.Name = folder child.Parent = parent end
	parent = child
end
local want = [{eq}[{src}]{eq}]
local s = parent:FindFirstChild("{name}")
if s and s.Source == want then return "same" end
if not s then s = Instance.new("{cls}") s.Name = "{name}" s.Parent = parent end
s.Source = want
return "pushed " .. s:GetFullName()"""
    return call("execute_luau", {"code": code, "datamodel_type": "Edit"}).strip()


# A few at a time: each call is mostly waiting for Studio.
with ThreadPoolExecutor(6) as pool:
    results = [r for r in pool.map(sync, files) if r is not None]
for r in results:
    if r != "same":
        print(r)
same = results.count("same")
print(f"same={same} pushed={len(results) - same} total={len(results)}")
