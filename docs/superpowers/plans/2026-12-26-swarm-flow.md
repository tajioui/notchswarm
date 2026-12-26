# Swarm flow addendum Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Antigravity sessions on the notch, satellites coloured by subagent type, and a live token-flow view (trickle bars + sparklines).

**Architecture:** The hook learns a third agent and stores two more fields (subagent types, transcript path). The app reads token numbers from transcripts incrementally into minute buckets, aggregates them into a 3-level tree, and lays it out as nested bars in the hover panel.

**Tech Stack:** Swift 6.3 toolchain (language mode 5), SwiftUI + AppKit, swift-testing, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-26-swarm-flow-design.md` (addendum to `2026-12-26-swarm-design.md`); facts in `docs/superpowers/probes.md`.

## Global Constraints

- Everything in the base plan's Global Constraints still holds (silent hook, exit 0, no network, no prompt text stored, no Co-Authored-By, no push without OK).
- Exception to "silent": for `--agent agy` the hook prints exactly `{}` on stdout.
- agy config: `~/.gemini/config/hooks.json`, group key `"swarm"`; detection: `~/.gemini/antigravity-cli` exists.
- Token measure default: fresh = input + output. "All" adds cache read + cache write. Windows: 3600 s and 86400 s.
- Folding: ≤5 projects, ≤4 agent kinds per project, ≤3 models per agent kind, rest "other".
- Buckets: 60 s, kept 24 h, file `~/Library/Application Support/Swarm/tokens.json` (numbers, model names, project names, layer names only).
- Type palette: fixed order Explore, Plan, general-purpose, then custom types hashed (stable) into the remaining slots; lead/codex/agy have their own fixed colours; palette validated with the dataviz validator against black.

## Review Focus

1. A Claude transcript with repeated usage rows per message → counted once (`claudeUsageDedupesByMessageID`).
2. A transcript that grows between reads, or ends mid-line → no double count, no lost line (`readerIsIncremental`, `readerWaitsForPartialLine`).
3. An agy subagent's Stop → the root session stays working (`agySubagentStopKeepsRootWorking`).
4. An old session file without the new fields → still loads (`recordDecodesWithoutNewFields`).
5. A user's agy hooks.json with other groups → kept intact on connect and undo (`agyInstallKeepsOtherGroups`).

---

### Task 1: Antigravity as a third agent

**Files:** Modify `Sources/SwarmCore/{Agent.swift,HookEvent.swift,Reducer.swift,ProcessTree.swift,HookInstaller.swift,Paths.swift}`, `Sources/swarm-hook/main.swift`, app `Onboarding.swift`/`HookBinary.swift` labels. Tests: `Tests/SwarmCoreTests/AgyTests.swift`, fixtures `agy-*.json` built from the probe's key set (synthetic values).

**Interfaces:**
- Produces: `Agent.agy` (label "Antigravity"); `HookEvent` gains `rootID: String?`, `failed: Bool`, `stopReason: String?`; decode for `.agy` maps `conversationId`/`rootConversationId`/`hookEventName`/`cwd`/`toolCall.name`/`error`/`terminationReason`; sessionID = root id; agentID = conversationId when it differs from root.
- `HookInstaller.events(for: .agy)` = the 6 agy events; `merged`/`removed`/`isInstalled` handle the agy group format.

- [ ] Tests first: `decodeAgyEvent`, `agyDecodeDropsPromptAndResult`, `agyPreInvocationMeansThinking`, `agyToolEvents`, `agyToolErrorCountsAsFailure`, `agyStopReasons` (NO_TOOL_CALL→done, ERROR→failed, USER_CANCELED→idle), `agySubagentOrbitsRoot`, `agySubagentStopKeepsRootWorking`, `pickFindsAntigravityAgent`, `agyInstallAddsSwarmGroup`, `agyInstallKeepsOtherGroups`, `agyUninstallRemovesOnlySwarm`, `agyInstallIsIdempotent`, `hookPrintsBracesForAgy` (binary test), `detectsAgy`.
- [ ] Run → fail; implement; run → pass. Commit "feat: antigravity sessions".

### Task 2: Typed satellites

**Files:** Modify `HookEvent.swift` (`agentType`), `SessionRecord.swift` (`subagentTypes: [String: String]`, decoded with default `[:]`), `Reducer.swift`; create `Sources/SwarmCore/TypePalette.swift`; app `PulseDot.swift` satellites. Tests: `TypePaletteTests.swift`, additions to `ReducerTests.swift`.

**Interfaces:** `enum AgentKind` is not needed; `TypePalette.slot(for type: String) -> Int` (0 Explore, 1 Plan, 2 general-purpose, 3…5 hashed custom), `TypePalette.lead`, `.codex`, `.agy` slots 6, 7, 8; app maps slots to colours.

- [ ] Tests first: `decodeReadsAgentType`, `subagentStartStoresType`, `subagentStopKeepsTypeForTokens`, `recordDecodesWithoutNewFields`, `paletteFixedSlots`, `paletteCustomTypesAreStable`.
- [ ] Validate the 9 colours with the dataviz validator (`--mode dark --surface #000000`); ledger the result.
- [ ] Commit "feat: satellites coloured by subagent type".

### Task 3: Token reader

**Files:** Create `Sources/SwarmCore/TokenReader.swift`; modify `SessionRecord.swift` (`transcriptPath: String?`), `HookEvent.swift` (`transcriptPath`), `main.swift` fills it once. Tests: `TokenReaderTests.swift` with synthetic transcript fixtures.

**Interfaces:**
- `struct TokenEntry: Equatable { time: Date; sessionKey: String; project: String; layer: String; model: String; input: Int; output: Int; cacheRead: Int; cacheWrite: Int }` (layer: "lead", a subagent type, "codex", "antigravity").
- `final class TokenReader { init(); func read(_ r: SessionRecord) -> [TokenEntry] }` keeps per-file offsets and seen message ids; reads the main transcript plus (Claude) `subagents/agent-*.jsonl` with type/model from the meta file.

- [ ] Tests first: `claudeUsageDedupesByMessageID`, `claudeSubagentTokensUseMetaType`, `codexTokenCountDeltas`, `agyStepTokens`, `readerIsIncremental`, `readerWaitsForPartialLine`, `readerSkipsGarbageLines`, `readerIgnoresMissingFile`.
- [ ] Commit "feat: read token counts from transcripts".

### Task 4: Token ledger

**Files:** Create `Sources/SwarmCore/TokenLedger.swift`. Tests: `TokenLedgerTests.swift`.

**Interfaces:**
- `enum TokenMeasure { case fresh, all }`
- `struct TokenLedger: Codable { mutating func add(_ e: [TokenEntry]); mutating func prune(now: Date); func total(window:, measure:, now:) -> Int; func perMinute(window:, measure:, now:, sessionKey: String? = nil) -> [Int]; func tree(window:, measure:, now:) -> FlowNode; func save(to:) throws; static func load(from:) -> TokenLedger }`
- `struct FlowNode: Equatable { name: String; value: Int; children: [FlowNode] }` root → projects → layers → models, sorted by value, folded per the Global Constraints.

- [ ] Tests first: `ledgerBucketsByMinute`, `ledgerWindowExcludesOld`, `ledgerMeasureFreshVsAll`, `ledgerPerMinuteSeries`, `ledgerPerSessionSeries`, `ledgerTreeFoldsIntoOther`, `ledgerPrunesAfter24h`, `ledgerRoundTripsAndCorruptLoadsEmpty`.
- [ ] Commit "feat: token ledger".

### Task 5: Trickle layout

**Files:** Create `Sources/SwarmCore/TrickleLayout.swift`. Tests: `TrickleLayoutTests.swift`.

**Interfaces:** `struct TrickleBlock: Equatable { row: Int; path: [String]; x: Double; width: Double; value: Int }`; `func trickleLayout(_ root: FlowNode, width: Double, gap: Double = 2) -> [TrickleBlock]` — row 0 projects, 1 layers, 2 models; children laid inside the parent's span; gaps of 2 pt between siblings; zero-value nodes dropped.

- [ ] Tests first: `layoutRowsSpanTheWidth`, `layoutChildrenStayInsideParent`, `layoutKeepsGaps`, `layoutDropsZeroNodes`, `layoutEmptyTreeIsEmpty`.
- [ ] Commit "feat: trickle layout".

### Task 6: Flow tab and sparklines

**Files:** Create `Sources/SwarmApp/FlowView.swift`, `Sources/SwarmApp/Sparkline.swift`; modify `SwarmModel.swift` (reader + ledger driven from `tick`, save throttled 30 s, `peekTab`), `PeekPanel.swift` (tabs, row sparkline), `AppDelegate.swift` (sizes).

- [ ] Implement: tabs "Sessions | Flow"; Flow = headline + sparkline + window (1h/24h) + measure (fresh/all) toggles, trickle bars (agent row coloured by palette, others neutral, labels when they fit), hover path highlight + detail line, particles while the last minute had tokens. Sessions rows: 10-minute sparkline + "k/min".
- [ ] Verify with screenshots: synthetic transcripts in a scratch `SWARM_STATE_DIR` (records pointing at fixture transcripts that grow during the capture); privacy grep of `tokens.json` for a codeword placed in the fixture prompt → none.
- [ ] Commit "feat: token flow view".

### Task 7: Docs

- [ ] README: Antigravity, typed satellites, Flow tab, privacy section (what the app reads from transcripts), agy limits. Commit "docs: flow, antigravity, privacy".
