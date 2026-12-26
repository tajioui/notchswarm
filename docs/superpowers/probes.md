# Probe results (26.12.2026, macOS 27, Claude Code 2.1.358, Codex CLI 0.178.0, Ghostty 1.4.0)

## Hook payloads

Claude Code (`claude -p`, probe hook on all 14 events, one Explore subagent, one Bash call):

- Every event has `session_id`, `hook_event_name`, `cwd`, `transcript_path`.
- `PreToolUse` / `PostToolUse`: `tool_name` (subagent launch = `Agent`), plus `tool_input` / `tool_response` (never read).
- `SubagentStart` / `SubagentStop`: `agent_id`, `agent_type`.
- Tool events fired inside a subagent carry `agent_id` and `agent_type`.
- `PermissionRequest` fires inside subagents too, with `agent_id`.
- `UserPromptSubmit` carries `prompt` (never read).
- `SessionEnd`: `reason` (`other` for `-p`).

Codex (`codex exec`, isolated `CODEX_HOME`, probe hook on 10 events, one shell call): `SessionStart`, `UserPromptSubmit`, `PreToolUse` / `PostToolUse` (`tool_name` = `Bash`), `Stop`, `SessionEnd` arrived with the same field names; Codex adds `turn_id` and `model`. No subagent was spawned, so Codex `SubagentStart` / `SubagentStop` are as documented, not observed.

`HookEvent.decode` reads exactly: `session_id`, `hook_event_name`, `cwd`, `tool_name`, `notification_type`, `agent_id`. Confirmed sufficient.

## Process chain

The hook's parent is the agent process itself (no shell in between). Observed chains:

```
claude (headless, no tty) → zsh → claude (ttys006) → zsh → login → Ghostty.app
codex  (headless, no tty) → zsh → claude (ttys006) → zsh → login → Ghostty.app
```

- Agent = first process whose executable basename is `claude` or `codex`.
- Claude Code's executable lives inside a `claude.app` bundle, so the owning app must skip agent executables: app = first ancestor above the agent whose path contains `.app/Contents/MacOS/` and whose basename is not `claude` or `codex`.
- tty = first non-empty tty from the agent upward (a headless agent inherits the terminal of whatever launched it).

## Jump

`tell application "Ghostty" to focus (first terminal whose tty is "/dev/ttys006")` → exit 0, focused that tab. `get {name, tty} of (first terminal whose tty is …)` returns the tab title. No extra Automation prompt appeared when run from inside Ghostty.

## Menu bar

- A new `NSStatusItem` (length 80) is placed at the left end of the status items, **into the free space next to the notch. It does not push other icons**; status items are anchored to the right edge.
- On a bar with little free space, its frame overlaps the notch (here `x 798–894` vs notch `663.5–848.5`), and with a menu bar manager (chevron item) it lands in the manager's hidden section.
- With 18 extra items, the item is hidden and reports frame `(0, -33)`.
- `CGWindowListCopyWindowInfo` without Screen Recording permission lists only the two menu bar backdrops (layer 24), no status items, so other icons can't be measured.

Consequence for placement: Beside works only when our own item's frame lies fully right of the notch and on screen (`minX ≥ notch.maxX`, `minY ≥ 0`). That space is then ours, so nothing is covered. Otherwise Auto uses Under and the item is removed. The spec sentence "pushes other icons aside" is corrected to "uses the free space next to the notch".

## Probes for the flow addendum (26.12.2026, Claude Code 2.1.358, Antigravity CLI 1.5.30)

- Claude Code transcript rows repeat `message.usage` once per content block: 527 usage rows, 219 unique `message.id`. Token sums must dedupe by message id.
- Subagent transcripts: `<session>/subagents/agent-<agentId>.jsonl`, the same id the hook gets as `agent_id`; `agent-<agentId>.meta.json` holds `agentType` and `model`.
- Codex hook payloads carry `transcript_path` (same field names as Claude Code). Rollout rows: `payload.type == "token_count"` with `info.total_token_usage` {input_tokens, cached_input_tokens, cache_write_input_tokens, output_tokens, reasoning_output_tokens, total_tokens}.
- Antigravity (`agy -p` in a scratch workspace with `.agents/hooks.json`, one shell call): SessionStart, PreInvocation, PreToolUse (`toolCall.name` = `run_command`), PostToolUse (`error`, `result`), PostInvocation, PreInvocation, PostInvocation, Stop (`terminationReason` = `NO_TOOL_CALL`, `fullyIdle` = true). Every payload: `conversationId`, `rootConversationId`, `cwd`, `workspacePaths`, `transcriptPath` (…/brain/<id>/.system_generated/logs/transcript_full.jsonl), `modelName`, `artifactDirectoryPath`, `lastUserInput` (the prompt: never kept). The hook's parent process is the `antigravity` executable. Project hooks ran in print mode without a trust prompt. Transcript steps carry `input_tokens`, `output_tokens`, `cache_read_tokens`, `model`, `created_at`.
- Antigravity matchers are regular expressions (`.*` matches every tool).
