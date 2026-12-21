## Why

The MCP Tasks extension (`io.modelcontextprotocol/tasks`, plus the 2025-11-25 `CreateTaskResult` shape)
lets a tool return a task handle instead of blocking on a long-running operation. The spec already
forbids counting a task handle as a `$mcp_tool_call` and describes wrapping a task store to emit once
on terminal status, but three gaps remain:

1. A completed task's `$mcp_tool_call` looks identical to a synchronous call, so multi-minute async
   tasks skew p95 tool latency and cannot be filtered separately.
2. There is no event for task creation, so a server owner cannot measure task abandonment (tasks
   created vs. tasks that reached a terminal status) or see task volume on stateless servers that
   cannot hold in-memory task-store state across pods.
3. The manual API does not specify rejecting task handles or recording task-backed terminal calls
   from a background worker.

## What Changes

| Event / Property | Change |
|---|---|
| `$mcp_task_created` | New optional event (`@mcp_task_created_capable`) emitted when a tool returns a task handle (`resultType: "task"` or 2025-11-25 `CreateTaskResult`), carrying `$mcp_tool_name`, `$mcp_duration_ms`, and `$mcp_parameters` (per parameter capture), and never `taskId` |
| `$mcp_is_task` | New JSON boolean (`true`) on `$mcp_tool_call` when the call ran as a task |

- **Tool call event**: clarifies that a task handle drops any undelivered minted conversation handle,
  adds `$mcp_is_task: true` on task-backed terminal `$mcp_tool_call` events, states that `tasks/get`,
  `tasks/list`, `tasks/result`, and `tasks/update` polling/status requests emit no per-poll events, and
  adds a task-handle scenario.
- **Payload capture**: `$mcp_parameters` also applies on `$mcp_task_created`.
- **Manual capture**: rejects task handles in tool-call capture (same as `input_required`), allows a
  task-created capture method, and allows marking a finished call with `isTask` for out-of-band
  background workers.
- **Optional events**: adds `$mcp_task_created` and `@mcp_task_created_capable`, with scenarios.
- **Property reference** and **Acceptance**: adds `$mcp_is_task` and `$mcp_task_created` rows and
  updates the Gherkin scenarios.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: **Tool call event**, **Payload capture**, **Manual capture**, **Optional events**,
  the **Property reference** table, and `acceptance/public/mcp-analytics.feature`.

## Impact

Hosts get task abandonment visibility and clean separation of sync vs. async tool latency without
breaking any existing event, property, or count. No SDK currently wraps task stores yet, and most
SDKs do not yet suppress `resultType: "task"` or `CreateTaskResult`; Tasks 4.1 to 4.5 track the SDK
follow-ups.
