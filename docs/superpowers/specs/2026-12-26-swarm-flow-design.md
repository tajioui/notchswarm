# Swarm: Antigravity, typed satellites, token flow (design addendum)

Addendum to `2026-12-26-swarm-design.md`. Approved by the owner on 26.12.2026 ("go ahead").

## Why

Swarm shows *what* each session is doing. People running many agents also want to see *where their tokens go*: which project, which kind of agent, which model. And Antigravity CLI (`agy`) sessions belong on the notch next to Claude Code and Codex.

## What

1. **Antigravity as a third agent.** Hook in `~/.gemini/config/hooks.json` (official path), one named group `"swarm"`. Events: SessionStart, PreInvocation, PostInvocation, PreToolUse, PostToolUse, Stop. Mapping: PreInvocation → thinking, PreToolUse → tool (`toolCall.name`), PostToolUse → thinking (non-empty `error` counts as a failure), Stop → done (`ERROR` → failed, `USER_CANCELED` → idle). A conversation whose `conversationId` differs from `rootConversationId` is a subagent: it orbits the root session and its Stop only removes it from the orbit. Limits: agy has no permission event (its dots never turn amber) and no session-end event (dots leave when the agy process exits). The hook prints `{}` for agy, because agy treats empty output as a failed hook.
2. **Typed satellites.** Claude Code's SubagentStart carries `agent_type`. Each satellite takes its type's colour from one fixed palette (Explore, Plan, general-purpose, then custom types by a stable hash into the remaining slots). The same colours label agent types in the flow chart.
3. **Token flow.** The hover panel gets two tabs: **Sessions** (today's list, plus a 10-minute token sparkline per row) and **Flow**.
   - Flow: a headline (tokens in the window + per-minute sparkline), then **trickle bars**: three rows, Projects → Agents (lead, subagent types, Codex, Antigravity) → Models, nested so children sit under their parent. Hover a block to light its path and read its numbers. Particles trickle down the active path while tokens arrive.
   - Measure: fresh tokens (input + output) by default; a toggle adds cache reads and writes. Windows: last hour, last 24 hours.
   - Folding: at most 5 projects, 4 agent kinds per project, 3 models per agent kind; the rest fold into "other".
   - Colour: only the agent row carries colour (the satellite palette). Projects and models are neutral with labels. No money estimate in v1 (it needs a verified price table per model).
4. **Where tokens come from.** The app (never the hook) reads only number fields from each agent's own transcript: Claude Code `message.usage` deduplicated by message id (rows repeat per content block), subagent files `subagents/agent-<id>.jsonl` with type and model from `agent-<id>.meta.json`; Codex `token_count` events (deltas of `total_token_usage`, model from `turn_context`); Antigravity per-step `input_tokens`, `output_tokens`, `cache_read_tokens`, `model`. Reading is incremental (byte offsets). Minute buckets of numbers are kept 24 hours in `~/Library/Application Support/Swarm/tokens.json`; no text is ever stored.

## Non-goals

Money estimates, history beyond 24 hours, token data for agents not running while Swarm runs (beyond what their transcripts still hold within 24 hours), a Sankey (ribbons cross and turn into hairlines at notch size; the browser is the place for that).

## Privacy, restated

The hook still stores only ids, event, tool name, folder, tty and app. The app now also opens transcript files and keeps only token counts, model names and timestamps from them. The README says so.
