# Swarm

Your Claude Code and Codex sessions, on the MacBook notch.

![Swarm on the notch: three sessions, one asks for permission, two finish](docs/swarm.gif)

One dot per session. Subagents orbit the session that started them. You see at a glance which session needs you, without switching windows.

| Colour | Means |
|---|---|
| violet, slow breath | thinking |
| indigo, fast | running a tool |
| amber | needs you (permission or a question) |
| green, one ring | done |
| red, one ring | failed |
| grey | idle |

- **Hover the notch** to see every session: folder, Claude or Codex, what it's doing, for how long, subagents.
- **Click** a row, or the notch itself, to jump to that session's terminal. Ghostty gets the exact tab, Terminal and iTerm2 should too (less tested). Other apps come to the front.
- **Right-click** the notch to pick a look (Swarm, Pips, Ears, Glow) and the moments: drop down when a session needs you, ripple when done, waiting heat, peek, click to jump.
- **Never covers the menu bar.** Swarm draws beside the notch when the menu bar has room there, and under it when it doesn't. Under the notch it fades when your pointer comes close, and clicks always pass through.

## Install

Needs macOS 14 or later and Xcode 16 or later (Swarm is built on your Mac, so there is no Gatekeeper warning).

```sh
brew install tajioui/tap/notchswarm
open "$(brew --prefix notchswarm)/Swarm.app"
```

To keep it with your other apps: `cp -R "$(brew --prefix notchswarm)/Swarm.app" ~/Applications/`

## First run

Swarm shows a few demo sessions, then asks to connect the agents it found. Connect:

1. copies a tiny `swarm-hook` command to `~/Library/Application Support/Swarm/bin/`,
2. backs up `~/.claude/settings.json` and `~/.codex/hooks.json` next to themselves,
3. adds one hook entry per event to each. Nothing else in those files changes. "What this adds" shows the exact entry before you click.

Undo removes exactly those entries. Codex asks once to trust new hooks: type `/hooks` in Codex and trust `swarm-hook`.

## Privacy

- The agent hands the hook the whole event. The hook keeps only the session id, event name, tool name, folder name, terminal tty and terminal app. Prompts, tool input and tool output are never written anywhere.
- It writes one small file per session to `~/Library/Application Support/Swarm/sessions/` and deletes it when the session ends.
- Nothing is sent anywhere. No network, no analytics, no API keys.
- The hook prints nothing, always exits 0 and never changes a permission decision. It takes about 6 ms on an M-series Mac.

## Uninstall

1. Right-click the notch, then Disconnect each agent (or click Undo right after connecting).
2. Quit Swarm from the same menu.
3. `brew uninstall notchswarm`
4. `rm -rf ~/Library/Application\ Support/Swarm`

## Build from source

```sh
swift test
scripts/bundle.sh         # builds build/Swarm.app
open build/Swarm.app
```

`SWARM_STATE_DIR` points the hook and the app at another sessions folder, handy for trying things out.

## License

MIT
