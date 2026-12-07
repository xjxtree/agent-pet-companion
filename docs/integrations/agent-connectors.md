# Agent Connectors

Agent Pet Companion supports Codex, Claude Code, Pi Coding Agent, OpenCode, and DeepSeek Harness through host-native managed adapters. They emit a bounded local event contract; only Codex App Server is an in-App AI Pet Maker backend.

## Integrations

| Source | Managed integration | Product role |
|---|---|---|
| Codex | User plugin and hooks using `petcore-cli` | Activity plus Codex App Server generation |
| Claude Code | Managed hook settings fragment | Activity only |
| Pi Coding Agent | Managed TypeScript extension | Activity only |
| OpenCode | Managed JavaScript plugin | Activity only |
| DeepSeek Harness | Managed Cordis plugin | Activity only |

Templates live in [plugins](../../plugins/); the stable check/repair/refresh/uninstall interface and shared managed-tree engine live in [connections](../../crates/petcore/src/connections/), while each host's audited constants and templates are isolated under `connections/adapters/`.

```mermaid
flowchart LR
    Host["Agent host event"] --> Adapter["Host adapter"]
    Adapter -->|"allowlisted fields"| CLI["petcore-cli"]
    CLI --> Core["PetCore ingest"]
    Core --> Filter["bound · redact · deduplicate · suppress"]
    Filter --> Projection["session/activity projection"]
    Projection --> App["bubble and pet"]
```

Managed commands resolve `runtime/current/petcore-cli`, so runtime replacement does not leave stale executable paths. Adapters that cannot use UDS may use the capability-token-protected `127.0.0.1` ingress; both paths share normalization and persistence.

Connections and bubbles are Agent/session scoped across all projects. Project paths may be bounded correlation input but are never connection settings, display filters, or user-facing session identity.

## Host and return routing

Adapters record the actual App or CLI origin. Audited App markers override inherited terminal variables for Codex and OpenCode; Claude requires live process corroboration because its App markers also reach nested CLI calls. Prompts, titles, project paths, and previous card order never infer origin. / 适配器记录实际 App 或 CLI 来源。Codex 和 OpenCode 使用经审核的 App 标记；Claude 的 App 环境标记会被嵌套 CLI 继承，因此必须由实时进程链佐证。提示词、标题、项目路径和卡片顺序均不用于猜测来源。

| Source | App surface | CLI surface |
|---|---|---|
| Codex | Exact ChatGPT/Codex session for a canonical routable UUID | Exact Warp URL when present; otherwise known terminal host |
| Claude Code | Claude App host activation only | Exact Warp URL when present; otherwise known terminal host |
| OpenCode | OpenCode App host activation only | Exact Warp URL when present; otherwise known terminal host |
| Pi | No App surface | Exact Warp URL when present; otherwise known terminal host |
| DeepSeek Harness | Web UI; exact-session return unavailable | Headless is one-shot and has no return target |

Claude hook UUIDs identify CLI transcripts, not existing Claude Desktop sessions, so they are never published as exact Desktop routes. Unknown terminals, malformed targets, source/surface mismatches, and ambiguous historical origins are unavailable rather than guessed. A source-matching audited App origin remains authoritative within one activity epoch even if a later terminal hook loses the marker; a genuine new activation may select a different surface.

The managed DeepSeek Harness connector runs in the default Web profile. DSH's
browser client selects a session through page-local `sessions.open(sessionId)`
state and currently exposes only the Web UI root URL, not an externally
addressable session URL or command. DSH events therefore publish an unknown
surface with unavailable navigation: inherited `TERM_PROGRAM` and Warp focus
metadata from the shell that launched the Web server are deliberately ignored,
because returning to that terminal cannot locate the browser session.

Rows expose `exact_session`, `agent_host`, or `unavailable`. After the declared route succeeds, the App acknowledges a completed row or persistently closes a failed row through `agent.session.dismiss`; either stays hidden after App restart. Opening a host after an exact deep-link failure is recovery assistance, not proof that the session opened, so the row remains visible. Unavailable, failed, and degraded navigation notices last three seconds, then reveal the latest retained session message; another attempt restarts that interval. A newer session event clears the old notice immediately. Rows without a successful declared route still require manual close. / 会话按声明的目标成功跳转后，已完成气泡保存完成确认，失败气泡通过 `agent.session.dismiss` 持久关闭，重启 App 后均不恢复。精确跳转失败后仅打开 Agent App 不算成功到达会话，气泡继续保留。无法跳转、打开失败和降级提示显示三秒后恢复会话最新消息，再次尝试重新计时；新的会话事件会立即清除旧提示。未成功到达声明目标的气泡仍需用户手动关闭。

## Session display fields

Each projected session carries separate bounded fields for title, latest user message, Agent message, and normalized activity. The title is the latest explicit title, falling back to the first user message only until one exists. Later prompts update context without renaming the session. Anonymous fallback identity is stable and content-free, never display-order numbering or project data. The bubble body selects only the newest Agent message or explicit thinking/plan text and retains it across user, tool, and lifecycle activity. Tool and other activity still update the closed status summary but do not enter or clear the body. Navigation notices remain a separate higher-priority presentation.

Only root Agent sessions enter the session projection. Connectors use explicit host lineage—not user-facing titles or display order—to suppress child sessions: OpenCode `parentID`, Codex App Server sub-Agent source kinds and `parentThreadId`, Pi session-header `parentSession`, Claude sidechain markers, and DeepSeek Harness `session.header.origin === 'subagent'` / `parentSession`. Pi parallel subagent runners that omit `parentSession` are additionally recognized only through Pi's closed, host-reserved `subagent-*` session-name namespace; arbitrary session names are not classified. The suppression marker contains only the child session identity; it deletes any earlier projection for that identity, blocks later events, and never persists the parent identity or reserved name. Sub-Agent lifecycle may still update the owning root session's status, but it never creates another desktop card.

Claude hooks query PetCore's `agent.claude_context` while the hook process is alive, before transcript recovery and ordinary event ingestion. PetCore walks at most 32 same-user process ancestors using only executable paths, parent PIDs and kernel start identities. It associates native `claude` / `claude.exe` executables (including version-named native installations) with hashed session identities in a 256-entry memory registry. A different session under an already registered, still-matching Claude process becomes the existing `session.child` marker; neither its reply nor its failure creates a bubble. An actual `Claude.app/Contents/MacOS/Claude` ancestor, before any additional Claude engine, corroborates the App surface. Environment markers alone never do. / Claude Hook 在自身进程仍存活时，先通过 `agent.claude_context` 查询 PetCore，再补读消息并写入普通事件。PetCore 最多检查 32 层同用户祖先进程，只读取可执行文件路径、父 PID 和内核启动标识，以最多 256 条内存记录关联原生 Claude 进程与会话标识的哈希。若不同会话位于已登记且启动标识仍匹配的 Claude 父进程下，则转换为现有 `session.child` 标记，回复和失败均不生成气泡。在遇到另一个 Claude 引擎之前发现真实 Claude App 主进程，才确认 App 来源；仅有环境标记不够。

Standalone CLI calls remain eligible even with `-p`, a short prompt such as `x`, a temporary directory, or an authentication error. Missing/reused/exited processes, an incomplete ancestry walk, unrecognized executables, multiplexed process ownership, or a parent not yet registered after PetCore restart never prove a child. Diagnostic probes and explicit sidechain markers do not register process ownership. The registry is transient: it cannot retrospectively classify already-exited historical calls. No process arguments, environment blocks, parent session IDs or process registry enter persistence or diagnostics; transcript `bridge-session` absence is not a classification rule. / 独立 CLI 即使使用 `-p`、短提示词 `x`、临时目录或发生认证错误，仍可正常显示。进程缺失、复用或退出，祖先链不完整，可执行文件无法识别，同一进程对应多个会话，或 PetCore 重启后父会话尚未登记时，都不会据此隐藏消息。诊断探针及显式 sidechain 标记不登记进程归属。关联仅保存在内存中，不能追溯识别已经退出的历史调用；不读取进程参数或完整环境，不持久化或记录父会话标识与进程关联表，也不以缺少 `bridge-session` 判定子会话。

OpenCode uses one auto-discovered plugin file. V1 calls its hook factory and defers bounded session discovery until activation returns. V2 subscribes to the public event stream in `setup` and checks an existing session’s parent before forwarding its first event. Admitted user prompts, tool activity, input requests and execution results feed the same PetCore contract. V2 forms contribute their waiting or answered status. Form fields, answers, token deltas and provider metadata stay in OpenCode. / OpenCode 自动发现同一个插件文件。V1 调用 Hook 工厂，激活完成后再查询有界的会话列表。V2 在 `setup` 中订阅公共事件，首次转发现有会话的事件前先核对父会话。已接收的用户输入、工具活动、交互请求和执行结果沿用同一 PetCore 契约。V2 表单只提供等待或已处理状态，表单字段、答案、增量文本和供应商元数据保留在 OpenCode 内。 [OpenCode plugin migration](https://opencode.ai/docs/build/plugins/migrate-v1)

Codex, Pi, and OpenCode publish available display fields in their managed event paths. Codex may also hydrate current bounded display state through a read-only App Server thread read. For Codex, an `interrupted` turn with a persisted `completedAt` boundary is terminal and refreshes the session bubble to done; an externally running turn reloaded by another App Server as `interrupted` without that boundary remains active under the bounded activity lease.

Claude Desktop hooks omit the message-bearing prompt/stop events needed for a useful bubble. When a Claude hook supplies `transcript_path`, the adapter may read a fixed tail of that one file to recover only title, latest user prompt, and the latest visible Agent reply or thinking/progress summary. Nonempty string `thinking` blocks are eligible display copy; empty omitted thinking, encrypted `signature` fields, and `redacted_thinking` data are excluded. Newer summaries replace older replies, replies win within the same record, and recovery preserves the hook’s tool/activity status. The path must be absolute, current-user-owned, regular, and not a symlink; the read is size bounded. Tool results, structured message envelopes, sub-Agent turns, and transcript history are excluded. Failure leaves fields absent and never changes connector health.

Claude 的可见进度更新和思考摘要可能以非空 `thinking` 字符串保存；气泡按会话记录顺序选择最新可见内容，同一记录内优先正式回复。补读不改变工具活动状态，不解析或展示加密签名及隐藏思考内容，保留原有尾部读取、长度及根会话边界。会话记录没有提供已验证的 thinking display 模式，因此这里同时接受可见进度更新与思考摘要，不根据块序号将它们推断为仅含进度的消息。该格式依据 [Claude thinking display](https://platform.claude.com/docs/en/build-with-claude/thinking#progress-updates-between-tool-calls)。 / The visible-summary format follows the linked Claude thinking-display contract. The transcript does not establish a verified thinking display mode, so recovery accepts both visible progress updates and thinking summaries without inferring a progress-only classification from block positions.

Activity normalization selects only bounded semantic scalars such as reasoning, command, tool input/output, error, compaction, or sub-Agent detail. Only explicit reasoning/plan text is eligible to become retained bubble-body copy; commands, tools, errors, compaction, sub-Agent activity, and generic lifecycle copy remain status-only. Host-specific availability is summarized below:

| Source | Concrete activity available |
|---|---|
| Codex | App Server reasoning/tool items and managed-hook command/tool detail |
| Claude Code | Tool descriptions, commands/results/errors, permission/input requests, sub-Agent and compaction hooks; explicit visible thinking/progress summaries from the hook-named transcript, never private model reasoning |
| Pi | Tool input/output, bounded Agent reply, and explicit finalized `ThinkingContent.thinking`; no inference from token/timestamp churn |
| OpenCode | Stable reasoning/plan boundaries, command/tool data, compaction, errors, and session steps |
| DeepSeek Harness | Reasoning `block-start` boundaries, final-message visible text and explicit reasoning, clean tool names, single-line plan/todo projections, approval requests/decisions, and subagent lifecycle |

## Event mapping

Connectors preserve an allowlisted source event for audit and map only stable user-meaningful boundaries:

| Event | Required meaning | Pet action |
|---|---|---|
| `start` | Explicit request admission or activation start | `idle` |
| `thinking` | Explicit supported reasoning boundary; never generic timestamp/token churn | `thinking` |
| `plan` | Explicit supported plan/review boundary | `thinking` |
| `tool` | Command, tool, file, search, network, or sub-Agent activity; recoverable tool failure stays `tool` | `tool` |
| `waiting` | Blocked on approval, answer, or decision | `waiting` |
| `done` | Supported successful settled boundary with required prior activation | `done` |
| `failed` | Terminal task/session failure | `failed` |

Local package actions `acknowledge`, `drag_left`, and `drag_right` never emit events or change semantic state. Event labels remain distinct even when two events share one pet action. Badge copy may refine `tool` only through a closed stable activity subtype. Never infer `thinking` from `start` or generic timestamp churn.

Ordinary `session_active` is a bounded observation, not a permanent heartbeat. `waiting` and `failed` remain until a newer event resolves them or the user explicitly closes the displayed message; a failed row also closes persistently after successful navigation as described above. Manual close is persisted for all sources and statuses as specified in the [data model](../architecture/data-model.md#agent-events-and-session-projection); it does not delete the Agent session or history. / 等待和失败状态持续显示，直到新事件解除状态或用户手动关闭当前消息；失败气泡成功跳转后也按上述规则持久关闭。所有来源、所有状态的手动关闭均按数据模型持久保存，不删除 Agent 会话或历史。 Repeated terminal notifications in one activity epoch share one completion acknowledgement identity; a later true activation creates a new scope.

Claude Code's delayed `idle_prompt` notification completes an ordinary turn only when the current session has no unresolved background-work fence. A `Stop` that reports `background_tasks` or `session_crons` opens that fence; the notification remains in bounded audit history but cannot replace the running projection or reject later same-turn tool/sub-Agent activity. A new Claude process boundary or an explicit `Stop`, `StopFailure`, `SessionEnd`, or `agent_completed` edge settles the fence. This distinction is Claude-specific and does not change ordinary `idle_prompt` completion or any other Agent's terminal mapping.

Pi emits `input` before it validates the interactive session's selected model. When the public Extension context has no model at that boundary, the managed adapter closes that admitted input directly as `failed` with the closed `model_unavailable` outcome; it never inspects provider credentials or auth storage. Other Pi failures continue to settle only on a stable terminal host boundary.

DeepSeek Harness emits stream chunks and lifecycle broadcasts through Cordis. The managed plugin subscribes only to the four session-scoped broadcast `emit` events (`session/event`, `subagent/start`, `subagent/end`, and `session/disposed`); `agent/status` is audited but intentionally not subscribed because it has no session identity. It explicitly avoids waterfall/interception events (`agent/pre-step`, `tools/pre-execute`, etc.) to prevent pure observers from stalling the driver chain. `assistant/chunk` events are filtered so only explicit `block-start{blockType:'reasoning'}` boundaries emit `thinking`, while all delta chunks and usage data are dropped locally. At each final `assistant/message` boundary the plugin projects the assembled message at once: visible `text` blocks become bounded Agent body copy and explicit, non-redacted string `reasoning` blocks become bounded thinking body copy. This is a display-only edge that refreshes the bubble body during execution without restarting a thinking animation or pulling an in-progress tool state back to start/thinking; when one final message carries both, the visible text wins the same-sequence body selection. A text-less final step clears the cached assistant text so a later terminal edge cannot resurrect stale body over newer thinking. User messages arrive as a direct `user/message` payload (`event.data` is the `UserMessage`); only a real `source.kind === 'user'` counts as user context, with a bounded historical nested `{ message }` fallback. `todo/write` projects exactly one closed, user-readable plan line (first in-progress, else first pending, else last completed) and never serializes the whole list. Stable host sequence numbers become opaque event identities so repeated same-tool events do not collapse. Bounded user/assistant text and title caches are attached only to semantic start/terminal edges as a delivery fallback. Active child subagents tracked via `subagent/start`/`subagent/end` maintain a per-parent background fence: a parent `turn/end{completed}` while subagents are running emits `background_active`, and the terminal `done/completed` is deferred until all child runs in that parent's fence settle. Root `session/disposed` is an explicit close and immediately removes any waiting, completed, or failed bubble for that session.

## Managed connection operations

The App offers Agent-scoped operations:

- **Check** inspects supported runtime and App-owned artifacts without reading credentials.
- **Set Up or Repair** installs or updates only attributable managed artifacts.
- **Test** emits a local diagnostic event; it does not prove provider authentication or model execution.
- **Uninstall** removes only Agent Pet Companion-managed artifacts.

PetCore supplies typed capabilities for safe repair and removal; the App never infers mutation authority from text. Missing capability denies mutation. Operations are serialized, publish inline progress/result, and do not prevent switching Agent rows.

Every authoritative App snapshot includes a bounded light check for all five
Agents. Agent Connections presents a healthy light result as **Basic check
complete** and immediately exposes specific missing-host or managed-repair
findings; it never labels an available light result as if no check ran. Every
App launch schedules one full five-Agent runtime check after the authoritative
light projections are loaded and release connector convergence is idle. This
check runs even when a prior runtime projection is available, but remains
outside the launch-critical snapshot and window-presentation path because host
probes may cold-start Agent hosts, load plugins, or encounter host trust and
protected-folder prompts. **Check All** remains the explicit retry path.

The control-center shell shows the launch check while it runs. After completion,
managed plugin/connector setup or version mismatch, managed path conflict, Hook
authorization, host permission/restart requirement, local event-channel
failure, incomplete result, or failed connection operation is a global in-App
notice outside Agent Connections. An Agent App or CLI that is not installed is
a normal optional state: only Agent Connections shows its informational setup
guidance, and the missing host never enters the global issue notice. The notice
names each affected Agent and its closed issue category and opens Agent
Connections for the exact typed recovery steps. Post-update connector
convergence keeps its existing higher-priority scoped notice so the App never
duplicates the same problem. Healthy local integration that only awaits an
ordinary real Agent task remains neutral and does not create a global failure
notice. When the bounded runtime result cache expires, a complete healthy light
snapshot is likewise neutral; normal cache expiry never reclassifies a
successful full check as an incomplete result. Other concrete light-check
findings remain actionable and keep the notice.

Agent Connections distinguishes local integration health from evidence of a real provider task. It lists only App-owned plugins, connectors, extensions, and bundled Skills with safe names and verified active/required release versions. Paths, digests, internal contract IDs, user-managed components, and unrelated runtime diagnostics remain hidden. A detected Agent host version is diagnostic context only and never gates compatibility. Health is decided by the exact App-managed connector contract, host runtime probe, local event channel, and current connector receipts, so a host upgrade does not require a new hardcoded version allowance.

Codex Hook configuration uses only the host-supported top-level `description` and `hooks` fields; Codex rejects unknown metadata fields. The plugin manifest owns the bundle version, each separately parsed Skill repeats that version in front matter, and an installed Hook is bound to the manifest version only after its complete rendered content matches the current Hook template. Active-cache convergence computes and compares the current App, managed-source, and active-cache digests in the same check; it does not look up the Hook in a historical digest registry. A Hook load/configuration failure is action-required or repairable connector state, never evidence that a restart alone will fix the connection.

Native diagnostic canaries prove only that the host loaded the expected managed adapter and that a bounded event reached the local channel; they never claim that an ordinary provider task ran. Pi sends its current `connector.probe` as soon as the real host executes the Extension factory, before a missing model can end a non-interactive probe and before the normal `session_start` fallback. That current canary is authoritative Extension-load evidence even when the probe host subsequently exits because its separate model/runtime configuration is unavailable. Codex additionally requires the authoritative `hooks/list` result to report every managed hook trusted, so modified hooks remain an explicit user-authorization and restart action. OpenCode V1 requires the exact file path from `debug info` and a fresh probe receipt. On V2, `debug agents --standalone` loads the plugin in a private server. The plugin compares its loaded module path with the managed file before sending the receipt for this check. / OpenCode V1 同时核对宿主报告的文件路径和本次回执；V2 通过独立宿主加载插件，只有实际加载路径与受管文件一致时才发送本次回执。 Claude Code, Pi, OpenCode, and DeepSeek Harness remain `unverified` until a current-contract ordinary task event exists, even when their no-model host probes pass.

The ordinary Agent card preserves local connector health as a separate internal fact, but projects a healthy connector without ordinary-task evidence as a neutral **Awaiting verification** state. It must not show a green **Connected** badge until that real-task evidence is current, and it must not offer repair merely because verification is pending.

Snapshot evidence is projected from the bounded retained event history through a
per-source cache. Incoming hooks mark that source dirty but are coalesced for a
maximum of five seconds; explicit connection operations and managed-artifact
changes invalidate immediately. Evidence parsing selects only `source_event`,
`contract_version`, `diagnostic`, `affects_activity`, `session_active`, and
`outcome`, never the arbitrary nested content of tool payloads.

A fresh manual runtime check may resolve stale post-update connector attention
only for the checked source when its connector is installed, verification is
exact, the contract is nonempty, its managed connector is healthy, and every
reported item is `ok` or `not_required`. Once all affected sources pass, the
App reruns the authoritative five-Agent convergence flow so a real receipt can
be persisted and the warning does not return at the next launch. The scoped
runtime check itself does not mutate other Agents or synthesize that receipt.

Connector JSON, required event types, and selected display/activity fields are parsed at the bounded adapter boundary. Invalid JSON, missing required fields, wrong field types, unsupported shapes, contract mismatches, and normalized-envelope failures emit content-free structured diagnostics containing only the Agent source, closed field category, and closed failure category. Raw values, messages, tool arguments, paths, identifiers, and credentials are never copied into those warnings or persisted with the Agent event.

After an App replacement, PetCore refreshes only previously managed integrations. One failed Agent remains repairable without rolling back the core runtime or healthy Agents.

The post-update notice preserves a closed App-side reason for each failed Agent: managed-path conflict, unavailable host command, refresh failure, or incomplete runtime verification. It names the affected Agent, gives the corresponding user recovery steps, and opens that Agent expanded in Agent Connections. After repair, authorization, installation, or a full host restart, the notice first runs a scoped runtime check for only the affected sources. Once all of them pass, the App reruns authoritative convergence to persist the exact receipt instead of blindly repeating the entire update as the first response. Missing bundled pets instead direct the user to replace the incomplete App copy, while service verification failure directs them through Service & Diagnostics recovery before rechecking.

## Security and privacy boundary

- Never read or export Agent auth stores, tokens, cookies, API keys, secrets, authorization headers, or complete environment dumps.
- Forward only allowlisted bounded fields. Arbitrary host objects and arrays are not stringified; JSON-encoded structured strings pass through the same semantic and credential filter.
- Explicit title/user/Agent display messages and selected session activity are product data. Complete transcripts and high-frequency token streams are not.
- Claude transcript hydration reads only the hook-supplied safe file and returns three bounded display strings; it never becomes a general transcript reader.
- Project paths and raw session IDs are correlation data and are removed or redacted from diagnostics.
- Connector parse warnings contain only closed source/field/failure categories; the rejected host value is never logged.
- Internal Codex suggestion/Studio sessions are suppressed from ordinary desktop activity. Pet Studio persists its exact thread/job link before the first turn; Maker history is the only App projection for those threads, and its exact ChatGPT route is exposed only after live unarchived verification.
- Host-declared child Agent sessions and subsessions are suppressed before projection; parent lineage is inspected locally and never persisted.
- DeepSeek Harness plugin never reads `~/.dsh/.credentials.yaml`, `settings.yaml` provider credentials, or profile credentials; `subagent/end.lastAssistantMessage` (child content) is never forwarded; all `*-delta` chunks are dropped locally.
- Managed connector files must be attributable, atomically replaced, and removable without modifying unrelated user configuration. Foreign or customized commands remain untouched and create a managed-path conflict.
- UDS and loopback ingress are local-only; loopback requires the private App-managed capability token.

## Codex capability convergence

Codex receives one App-managed plugin containing its hook and the bundled Studio and Maker Skills. Any content change under those three areas requires a strictly greater plugin version. Repair and post-update refresh verify the active cache content, not only installed/enabled flags.

Repair authorization does not depend on a registry of historical plugin or Skill digests. A safe managed root is attributed structurally by its Agent Pet Companion manifest, Hook commands, or recognized Skill identity; within that proven root, repair may replace stale regular files at the App's fixed paths, while symlinks, directories, unreadable entries, and foreign roots still fail closed. Exact digests are post-repair convergence evidence: the current App computes its expected bundle, verifies the managed source and active cache against it, and may recognize the exact Studio revision bound into that installation's last successful verification receipt. A missing digest from some separate release list therefore cannot strand an owned install. A running generation retains the capability version with which it started.

## Changing a connector

1. Add or update the typed host adapter and versioned runtime contract.
2. Keep raw input allowlisted, byte-bounded, and covered by negative security fixtures.
3. Normalize into the shared event/session model; do not add host-specific parsing to Swift UI.
4. Implement typed check, repair, refresh, test, receipt, and uninstall behavior for owned artifacts.
5. Keep transport local and managed commands pointed at `runtime/current/petcore-cli`.
6. Update simulated and real-host validation, runtime manifest, this document, and the changelog when the supported user surface changes.
7. If the Codex bundle changes, increase its plugin version; do not add a historical digest registry as an ownership dependency.
