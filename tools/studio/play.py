# Short playtest commands over bridge.py. Several commands can be chained with " ; ".
#   hold <Key> <sec> | press <Key> | click <guiPath> | nav <instancePath> | goto x y z
#   shot <name> | log [n] | wait <sec> | lua <file> <Client|Server> | luas <code> (server one-liner)
import json, sys, time, urllib.request

sys.stdout.reconfigure(encoding="utf-8")


def call(name, args):
    req = urllib.request.Request(
        "http://127.0.0.1:8799/",
        data=json.dumps({"name": name, "args": args}).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    return urllib.request.urlopen(req, timeout=900).read().decode("utf-8")


def run(cmd):
    p = cmd.split()
    op = p[0]
    if op == "hold":
        return call("user_keyboard_input", {"datamodel_type": "Client", "actions": [
            {"action": "keyDown", "key_code": p[1]},
            {"action": "wait", "wait_time_ms": int(float(p[2]) * 1000)},
            {"action": "keyUp", "key_code": p[1]}]})
    if op == "press":
        return call("user_keyboard_input", {"datamodel_type": "Client", "actions": [{"action": "keyPress", "key_code": p[1]}]})
    if op == "click":
        return call("user_mouse_input", {"datamodel_type": "Client", "actions": [
            {"action": "moveTo", "instance_path": " ".join(p[1:])},
            {"action": "mouseButtonClick", "mouse_button": "left"}]})
    if op == "nav":
        return call("character_navigation", {"datamodel_type": "Client", "instance_path": " ".join(p[1:])})
    if op == "goto":
        return call("character_navigation", {"datamodel_type": "Client", "x": float(p[1]), "y": float(p[2]), "z": float(p[3])})
    if op == "shot":
        return call("screen_capture", {"capture_id": p[1] if len(p) > 1 else "s"})
    if op == "log":
        n = int(p[1]) if len(p) > 1 else 15
        lines = [l for l in call("get_console_output", {}).splitlines() if "ContentId:" not in l]
        return "\n".join(lines[-n:])
    if op == "wait":
        time.sleep(float(p[1]))
        return ""
    if op == "lua":
        return call("execute_luau", {"code": open(p[1], encoding="utf-8").read(), "datamodel_type": p[2]})
    if op in ("luas", "luac"):
        return call("execute_luau", {"code": cmd.split(None, 1)[1], "datamodel_type": "Server" if op == "luas" else "Client"})
    return "unknown " + op


if __name__ == "__main__":
    for c in " ".join(sys.argv[1:]).split(" ; "):
        out = run(c.strip())
        if out:
            print(f"[{c.strip()[:40]}] {out}")
