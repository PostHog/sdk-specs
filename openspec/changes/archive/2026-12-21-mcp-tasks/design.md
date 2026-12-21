## Overview

Two small additions — one optional event (`$mcp_task_created`) and one boolean property
(`$mcp_is_task`) — plus explicit manual-API and no-polling rules, so task-backed tool calls are
neither miscounted as instant successes nor invisible on stateless servers.

## Key Decisions

- **No `taskId` on `$mcp_task_created` or `$mcp_tool_call`.** A server can encode internal resource
  or project identifiers inside `taskId` (just like `requestState` on `input_required`), and raw task
  IDs are unbounded high-cardinality strings. Leaving `taskId` out keeps task events safe by default
  and avoids adding a new redaction surface.
- **`$mcp_is_task: true` only on task-backed calls.** Omitting it on synchronous calls preserves
  schema stability and avoids adding a redundant `false` property to every ordinary `$mcp_tool_call`.
- **No per-poll events for `tasks/get`, `tasks/list`, `tasks/result`, or `tasks/update`.** Clients
  poll every few seconds while a task is working; capturing polls would inflate customer event bills
  with zero product signal.
- **Drop undelivered minted conversation handles on task handles.** Like `input_required`, a task
  handle has no `content` block to carry an appended `conversation_id` handle, so an undelivered
  minted handle groups nothing and must be dropped.
- **Manual API supports out-of-band task completion.** On stateless/clustered HTTP servers, the
  worker that completes a task is often a different process from the one that handled `tools/call`.
  Allowing manual capture callers to pass `isTask` lets them emit the terminal `$mcp_tool_call` from
  the worker without requiring an in-memory task-store wrapper.

## Alternatives Considered

- **Emit a separate `$mcp_task_completed` event instead of `$mcp_tool_call`.** That splits a tool's
  success/failure rate and volume across two events. Keeping the terminal outcome on `$mcp_tool_call`
  (already established by the existing spec) with `$mcp_is_task: true` keeps tool-quality queries
  unified while still letting latency percentiles filter sync vs. async calls.
- **Require task-store wrapping in every SDK.** Not every MCP framework exposes a wrappable task
  store, and stateless servers finish tasks out-of-band. Separating `@mcp_task_created_capable` from
  `@mcp_task_store_capable` lets every SDK suppress bogus tool calls and emit `$mcp_task_created`
  immediately.
