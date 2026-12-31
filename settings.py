"""Adds or removes the Claude Limits status line in Claude Code's settings.json.

settings.py check | add <binary> | remove
"""
import json, os, shlex, shutil, sys, time

folder = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
path = os.path.join(folder, "settings.json")


def read():
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        text = f.read()
    try:
        data = json.loads(text) if text.strip() else {}
    except ValueError as e:
        sys.exit(f"{path} is not valid JSON ({e}). Fix it and run this again. Nothing was changed.")
    if not isinstance(data, dict):
        sys.exit(f"{path} is not a JSON object. Nothing was changed.")
    return data


def write(data):
    os.makedirs(folder, exist_ok=True)
    if os.path.exists(path):
        backup = f"{path}.backup-{time.strftime('%Y%m%d-%H%M%S')}"
        shutil.copy2(path, backup)
        print(f"Saved your old settings to {backup}")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")


def ours(command):
    return "ClaudeLimits" in command and "--statusline" in command


def main():
    action = sys.argv[1]
    data = read()
    line = data.get("statusLine") or {}
    command = line.get("command", "")

    if action == "add":
        if ours(command):
            print("The status line is already connected.")
            return
        new = f"{shlex.quote(sys.argv[2])} --statusline"
        if command:
            new += f" --wrap {shlex.quote(command)}"
            print("You already have a status line. It stays as it is, and Claude Limits reads the numbers behind it.")
        data["statusLine"] = {**line, "type": "command", "command": new}
        write(data)
    elif action == "remove":
        if not ours(command):
            print("The status line was not connected.")
            return
        parts = shlex.split(command)
        if "--wrap" in parts:
            data["statusLine"]["command"] = parts[parts.index("--wrap") + 1]
        else:
            del data["statusLine"]
        write(data)


main()
