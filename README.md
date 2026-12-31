# Claude Limits

Your Claude Code session and weekly limits, always visible in the Mac menu bar.

In the menu bar:

<img src="images/menubar.png" width="352" alt="Mac menu bar showing two small bars: Session 23%, and Week 83% in orange">

In Claude Code:

<img src="images/statusline.png" width="640" alt="Claude Code status line: Session 23%, resets 11:20 p.m. Week 83%, resets Thursday 1:00 p.m.">

Close to a limit (drawn with example numbers):

<img src="images/warning.png" width="260" alt="The meter with an orange bar at 82% and a red bar at 97%">

- **Menu bar:** two bars that turn orange at 80% and red at 95%. Click for reset times.
- **Status line:** the same limits and how full your context is, inside Claude Code. If you already have a status line, yours stays.
- **Your real limits:** the percentages come from Claude Code itself. They aren't estimated from logs.
- **Private:** it makes no network requests and never touches your login.

## Install

You need a Mac, a recent version of [Claude Code](https://code.claude.com) and a paid Claude plan such as Pro or Max. API key accounts don't have these limits. Building the app needs Apple's command line tools (`xcode-select --install`).

```bash
git clone https://github.com/PonchoCodes/claude-limits.git
cd claude-limits
./install.sh
```

The numbers appear after Claude's next reply. The app starts by itself when you log in.

To update, run `git pull` and `./install.sh` again.

## What it changes on your Mac

- Adds `~/Applications/ClaudeLimits.app`, built from this code on your machine
- Adds a login item, `~/Library/LaunchAgents/local.claude-limits.plist`
- Sets `statusLine` in `~/.claude/settings.json`, after saving a backup next to it
- Keeps the latest numbers in `~/Library/Application Support/ClaudeLimits`

`./uninstall.sh` removes all of it and puts your old status line back. The settings backups stay.

## Good to know

- **It updates when Claude Code replies in the terminal.** Usage on claude.ai or your phone shows up after your next reply there.
- **Several sessions at once are fine.** An idle session's old numbers don't replace newer ones.
- **Can't see it?** On a MacBook with a notch, a full menu bar can hide it. Quit another menu bar app, or check that Claude Limits is allowed in System Settings under Menu Bar.
- **Tested on** macOS 27 with Apple silicon. Other versions may work but haven't been tried.

## How it works

Claude Code sends its [status line command](https://code.claude.com/docs/en/statusline) a bit of JSON that includes your rate limits. The app saves those numbers to a small file, and the menu bar reads that file every few seconds. It's all in [`main.swift`](main.swift).

`./test.sh` runs the tests in a temporary folder with made-up numbers.

## License

MIT. This is an unofficial project, not made or endorsed by Anthropic.
