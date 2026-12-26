# Swarm

Your Claude Code, Codex and Antigravity sessions, on the MacBook notch.

![Swarm on the notch: three sessions, one asks for permission, two finish](docs/swarm.gif)

One dot per session that's doing something. Subagents orbit the session that started them, coloured by type: Explore blue, Plan orange, general-purpose aqua, any other type grey. You see at a glance which session needs you, without switching windows.

| Colour | Means |
|---|---|
| violet, slow breath | thinking |
| indigo, fast | running a tool |
| amber | needs you (permission or a question) |
| green, one ring | done |
| red, one ring | failed |

A session waiting for your next prompt is idle: it has no dot, and when every session is idle the notch is plain black. Under the notch, the dots move closer when many sessions work at once, so the row never grows wider than the notch; any that still don't fit show as "+N".

- **Hover the notch** to see every session, idle ones included: folder, agent, what it's doing, for how long, subagents, and tokens per minute.
- **Flow** (the second tab when you hover) shows where your tokens went in the last hour or 24 hours: projects on top, the agents under them (Claude, its subagent types, Codex, Antigravity), the models at the bottom. Point at a block for its numbers. Fresh tokens by default; "+ cache" adds cache reads and writes.
- **Click** a row, or the notch itself, to jump to that session's terminal. Ghostty gets the exact tab, Terminal and iTerm2 should too (less tested). Other apps come to the front.
- **Right-click** the notch to pick a look (Swarm, Pips, Ears, Glow) and the moments: drop down when a session needs you, ripple when done, waiting heat, peek, click to jump.
- **Never covers the menu bar.** Swarm draws beside the notch when the menu bar has room there, and under it when it doesn't. Under the notch it fades when your pointer comes close, and clicks always pass through.

## Install

Needs macOS 14 or later and Xcode 16 or later. Swarm is built on your Mac, so there is no Gatekeeper warning.

```sh
brew install tajioui/tap/notchswarm
open "$(brew --prefix notchswarm)/Swarm.app"
```

To keep it with your other apps: `cp -R "$(brew --prefix notchswarm)/Swarm.app" ~/Applications/`. Installing by the full name trusts only this formula ([tap trust](https://docs.brew.sh/Tap-Trust)).

If Homebrew says your Xcode is too old for your macOS, build from source instead:

```sh
git clone https://github.com/tajioui/notchswarm.git
cd notchswarm
scripts/bundle.sh
cp -R build/Swarm.app ~/Applications/
open ~/Applications/Swarm.app
```

## First run

Swarm shows a few demo sessions, then asks to connect the agents it found. Connect:

1. copies a tiny `swarm-hook` command to `~/Library/Application Support/Swarm/bin/`,
2. backs up `~/.claude/settings.json`, `~/.codex/hooks.json` and `~/.gemini/config/hooks.json` (for the agents it found) next to themselves,
3. adds one hook entry per event to each (for Antigravity, one hook group named `swarm`). Nothing else in those files changes. "What this adds" shows the exact entry before you click.

Undo removes exactly those entries. Codex asks once to trust new hooks: type `/hooks` in Codex and trust `swarm-hook`.

Sessions that were already running show up in the hover list right away, as idle: Swarm finds every `claude`, `codex` and `antigravity` program running in a terminal. A session gets its live state with its first hook event. Claude Code and Antigravity picked up new hooks in running sessions in our tests; for Codex, start a new session if one stays idle while it works.

Antigravity's hooks have no permission or session-end event, so its sessions never turn amber, and they leave the notch when `agy` exits.

## Privacy

- The agent hands the hook the whole event. The hook keeps only the session id, event name, tool name, subagent type, folder name, terminal tty, terminal app and where the agent keeps its transcript. Prompts, tool input and tool output are never written anywhere.
- It writes one small file per session to `~/Library/Application Support/Swarm/sessions/` and deletes it when the session ends.
- For token counts, the app reads each agent's own transcript. Transcripts contain your prompts and replies; Swarm keeps only token numbers, model names and times from them, as per-minute totals for 24 hours in `~/Library/Application Support/Swarm/tokens.json`.
- To find sessions that haven't sent an event yet, the app looks at running programs named `claude`, `codex` or `antigravity` and reads only their terminal, start time and the name of their working folder.
- Nothing is sent anywhere. No network, no analytics, no API keys.
- The hook prints nothing (for Antigravity it prints `{}`, which means "no decision"), always exits 0 and never changes a permission decision. It takes about 6 ms on an M-series Mac.

## Uninstall

1. Right-click the notch, then Disconnect each agent (or click Undo right after connecting).
2. Quit Swarm from the same menu.
3. `brew uninstall notchswarm` (or delete `Swarm.app` if you built it yourself).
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
