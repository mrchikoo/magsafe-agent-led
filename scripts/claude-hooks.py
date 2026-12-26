#!/usr/bin/env python3
"""Add or remove the LED hooks in ~/.claude/settings.json. Usage: claude-hooks.py install|uninstall"""
import json, os, shutil, sys

SETTINGS = os.path.expanduser("~/.claude/settings.json")
HOOK = os.path.expanduser("~/.claude/magsafe-led-hook.sh")
SOURCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "hook.sh")
EVENTS = {"UserPromptSubmit": "working", "PostToolUse": "working", "Stop": "done", "Notification": "done",
          "SubagentStart": "substart", "SubagentStop": "substop", "SessionEnd": "end"}

def load():
    try:
        with open(SETTINGS) as f: return json.load(f)
    except FileNotFoundError:
        return {}

def strip(settings):
    hooks = settings.get("hooks", {})
    for event in list(hooks):
        hooks[event] = [g for g in hooks[event]
                        if not any(HOOK in h.get("command", "") for h in g.get("hooks", []))]
        if not hooks[event]: del hooks[event]
    if not hooks: settings.pop("hooks", None)

def save(settings):
    os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
    with open(SETTINGS, "w") as f: json.dump(settings, f, indent=2); f.write("\n")

def main():
    action = sys.argv[1] if len(sys.argv) > 1 else ""
    if action not in ("install", "uninstall"): sys.exit(__doc__)
    settings = load(); strip(settings)
    if action == "install":
        shutil.copy(SOURCE, HOOK); os.chmod(HOOK, 0o755)
        for event, arg in EVENTS.items():
            settings.setdefault("hooks", {}).setdefault(event, []).append(
                {"hooks": [{"type": "command", "command": f"{HOOK} {arg}"}]})
        print("Hooks added to", SETTINGS, "- restart open Claude Code sessions to pick them up.")
    else:
        if os.path.exists(HOOK): os.remove(HOOK)
        print("Hooks removed from", SETTINGS)
    save(settings)

main()
