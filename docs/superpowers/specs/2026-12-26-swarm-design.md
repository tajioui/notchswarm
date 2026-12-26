# Swarm: design

A calm agent status light for the MacBook notch. One dot per Claude Code or Codex session, subagents orbiting their session, and one click to the session that needs you.

## Why

People running several coding agents in parallel lose time on one question: which session needs me right now? Existing notch apps answer it with mascots, panels and feature lists. Swarm answers it at a glance, quietly, and keeps nothing you type.

## Goals

- Swarm look by default: one dot per session, colour = state, subagents orbit their dot.
- 4 looks to choose from (Swarm, Pips, Ears, Glow) plus checkboxes for the moments.
- One-click setup for Claude Code and Codex hooks, with a visible diff and Undo.
- Never cover a menu bar icon at rest.
- Click to jump to the session's exact Ghostty tab; bring the app forward elsewhere.
- Small, fast, native, MIT.

## Non-goals (v1)

Hardware lights, phone pairing, usage or cost meters, sound, agents other than Claude Code and Codex (the event layer allows more later), approving permissions from the notch, external displays beyond a simple fallback.

## Anti-goals

- Writing prompt text, tool input or output, or messages to disk.
- A hook that changes a permission decision or prints anything.
- Slowing the agent noticeably.
- Covering menu bar icons at rest.
- Persistent nagging: no held error colours, no sounds.
- Any network access: no analytics, no update checks, no API keys.

## Approach

A native SwiftUI + AppKit app (macOS 14+, SwiftPM, no dependencies) and a tiny `swarm-hook` executable bundled with it. Agents run `swarm-hook` as a hook on each event. It reads the event JSON, keeps a handful of fields, and writes one small JSON file per session. The app watches that folder and draws.

Considered and rejected: Electron/Tauri (heavy, poor at drawing above the menu bar), a long-running Python service (more moving parts), a Unix socket to the app (state lost when the app restarts, harder to debug).

## Hook events

Claude Code (code.claude.com/docs/en/hooks): `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `PermissionRequest`, `Notification` (`notification_type`), `SubagentStart` / `SubagentStop` (`agent_id`), `Stop`, `StopFailure`, `Interrupt`, `PreCompact`, `SessionEnd`. Common fields: `session_id`, `cwd`, `hook_event_name`; `agent_id` when the hook fires inside a subagent.

Codex (learn.chatgpt.com/docs/hooks): `~/.codex/hooks.json`; `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest`, `SubagentStart` / `SubagentStop`, `Stop`, `Interrupt`, `SessionEnd`. `session_id` is the parent's id inside subagents. New hooks must be trusted once with `/hooks` in Codex.

Both: a hook that exits 0 with no output leaves the permission flow alone.

## States

| Event | Result |
|---|---|
| `SessionStart` | session appears, idle |
| `UserPromptSubmit` | thinking |
| `PreToolUse` | running a tool (tool name only) |
| `PostToolUse` | thinking |
| `PostToolUseFailure` | thinking; 3 in a row = failed |
| `PermissionRequest`, Notification `permission_prompt` / `elicitation_dialog` / `agent_needs_input` | needs you |
| `SubagentStart` / `SubagentStop` | subagent joins / leaves the orbit |
| `Stop` | done (green), fades to idle after 8 s |
| `StopFailure` | failed (red), flashes once, fades after 8 s |
| `Interrupt` | idle |
| `PreCompact` | thinking ("compacting") |
| `SessionEnd` | session removed |

Events fired inside a subagent only update its orbit, except permission requests, which still mean "needs you". A session whose agent process is gone is removed.

## Looks and moments

Looks (pick one): **Swarm** (default), **Pips**, **Ears**, **Glow**.
Moments (checkboxes, defaults in brackets): drop down when a session needs me [on], ripple when done [on], waiting heat [off], peek on hover [on], click to jump [on]. Also launch at login [on].

Colours: thinking violet, tool indigo, needs you amber, done green, failed red, idle grey.

## Placement: never cover what you need

- The notch has no pixels; everything draws beside it or below it.
- **Beside:** Swarm adds an invisible menu bar item. macOS places it in the free space next to the notch (it can't push other icons). When the item lies fully right of the notch, that space is Swarm's and it draws a black extension of the notch there. If the bar is full, or a menu bar manager hides the item, Swarm removes it and uses Under.
- Left of the notch: app menus can't be pushed, so nothing lives there at rest.
- **Under:** a slim strip below the notch over the top edge of windows. Clicks pass through; it fades to 15 % when the pointer comes within 48 pt.
- Drop-downs and the hover panel are brief or hover-only.
- Setting: Auto (default: Beside when there's room, else Under), Beside, Under.
- No notch (external display only): a small pill at the top centre of the main screen.

## Peek, jump, picker, first run

- **Peek:** hover the notch to list sessions: folder name, Claude or Codex, state in words, time in state, last tool, subagent count. No prompt text.
- **Jump:** click a row or the notch (oldest waiting session). Ghostty: focus the terminal whose `tty` matches. Terminal.app and iTerm2: select the tab with that tty. Anything else: bring the app forward.
- **Picker:** right-click the notch (or the gear in the peek panel). Four live tiles; hovering a tile previews it on the real notch, clicking keeps it. Checkboxes, placement, login item, demo mode, connect or disconnect agents, quit.
- **First run:** a few seconds of Swarm with demo sessions, then a card: "Found on this Mac: Claude Code, Codex. [Connect] · What this adds". Connect backs up and merges the hooks; Undo removes exactly them. A note says Codex will ask once to trust the hook. Then: "Right-click the notch to change the look."

## Install

Homebrew tap that builds on the user's Mac (no Gatekeeper block, no paid signing). Fallback: unsigned zip on GitHub Releases with "Open Anyway" steps.
