## MODIFIED Requirements

### Requirement: Tool call event

The SDK SHALL emit exactly one `$mcp_tool_call` per tool call that reaches a final outcome: a complete
result (`resultType` `"complete"` or absent), a result with `isError: true`, or an exception from the
handler (in Go, a returned error or a panic). These are not final outcomes and SHALL NOT emit:

- an `input_required` result a client receives. The SDK SHOULD emit `$mcp_input_required` ("Optional
  events") instead; the retry that completes the call emits the `$mcp_tool_call`, and its request is
  the one `timestamp` and `$mcp_duration_ms` describe.
- a task handle (`resultType: "task"`, or a 2025-11-25 `CreateTaskResult`), which is never reported as
  a successful call. Because a task handle carries no `content` block, any conversation handle minted
  for that request is undelivered and SHALL be dropped. The SDK SHOULD emit `$mcp_task_created`
  ("Optional events") for the task handle. Where the SDK can observe the task's terminal status being
  recorded (for example by wrapping the framework's task store) and still holds every property the
  call's `$mcp_tool_call` would have carried, computed when the call arrived, and a monotonic start
  time, it SHOULD emit the `$mcp_tool_call` once with `$mcp_is_task: true` and `$mcp_duration_ms`
  running from that timestamp to the terminal status, after the store accepts the terminal status:
  `completed` takes the task's result, `failed` is a failed call with the task's error message, and
  `cancelled` is a failed call with `$mcp_error_type: "cancelled"`. The SDK keeps that context in its
  own memory, never in the task a client can read. Otherwise it SHALL NOT emit `$mcp_tool_call` for
  the task. Task polling, status, and cancellation requests (`tasks/get`, `tasks/list`,
  `tasks/result`, `tasks/update`, and `tasks/cancel`) SHALL NOT emit `$mcp_tool_call` or per-poll
  events.
- a call naming a tool the server has not registered, whether the framework or the server's own
  dispatcher rejects it. Its name is whatever the agent sent, not one of the server's tools, so it is
  not a tool call; the SDK SHOULD emit `$mcp_unknown_tool` instead. A registered tool that is disabled
  is a failed call, and an SDK that cannot tell whether the tool exists (a low-level server with no
  registry it can read) records a failed call. Invalid arguments for a tool that exists are a failed
  call; the SDK SHOULD label it `$mcp_error_type: "validation"` where it can tell, for example when it
  validates arguments itself or recognizes the framework's validation error.

#### Scenario: A task handle is never counted as a successful call
- **GIVEN** an MCP server instrumented by the SDK with a tool "export_report" that returns a result with resultType "task"
- **WHEN** an MCP client calls tool "export_report" with arguments `{}`
- **AND** the SDK is flushed
- **THEN** no event named "$mcp_tool_call" should be sent

### Requirement: Payload capture

Automatic instrumentation SHALL capture `$mcp_parameters` as
`{"request": {"method": "tools/call", "params": {"name": <tool>, "arguments": <arguments>}}}`
(`arguments` is `{}` when absent), on `$mcp_tool_call`, `$mcp_input_required`, and
`$mcp_task_created`.

### Requirement: Manual capture

A result step or lower-level tool-call capture method that receives a task handle (`resultType:
"task"` or a 2025-11-25 `CreateTaskResult`) SHALL NOT emit `$mcp_tool_call`. The manual API MAY
offer a method that captures `$mcp_task_created`, and MAY accept an `isTask` flag on a finished call
so a server whose background worker completes a task out-of-band can emit the terminal
`$mcp_tool_call` with `$mcp_is_task: true`.

### Requirement: Optional events

Automatic instrumentation SHOULD emit `$mcp_input_required`, `$mcp_task_created`, and
`$mcp_unknown_tool`, and MAY emit the others; a manual API MAY offer capture methods for any of them.
An SDK declares which of these events it emits as the acceptance capability tags
`@mcp_input_required_capable`, `@mcp_task_created_capable`, `@mcp_unknown_tool_capable`,
`@mcp_tools_list_capable`, and `@mcp_initialize_capable`, and whether it observes task stores
("Tool call event") as `@mcp_task_store_capable`.

- `$mcp_task_created` for each task handle (`resultType: "task"`, or a 2025-11-25 `CreateTaskResult`)
  a client receives: `$mcp_tool_name`, `$mcp_duration_ms` for the creation request, and
  `$mcp_parameters` as "Payload capture" builds it. It SHALL NOT capture `taskId`, which is server
  state that may embed internal identifiers.

#### Scenario: A task handle emits $mcp_task_created without its taskId (@mcp_task_created_capable)
- **GIVEN** an MCP server instrumented by the SDK with a tool "export_report" that returns a result with resultType "task" and taskId "proj-42:secret-task-1"
- **WHEN** an MCP client calls tool "export_report" with arguments `{"format": "csv"}`
- **AND** the SDK is flushed
- **THEN** no event named "$mcp_tool_call" should be sent
- **AND** exactly one event named "$mcp_task_created" should be sent
- **AND** its property "$mcp_tool_name" should be "export_report"
- **AND** its property "$mcp_duration_ms" should be a number greater than or equal to 0
- **AND** no sent event should contain "proj-42:secret-task-1"

#### Scenario: A completed task emits $mcp_tool_call with $mcp_is_task true (@mcp_task_store_capable)
- **GIVEN** an MCP server instrumented by the SDK with a tool "export_report" that returns a task and completes it later
- **WHEN** an MCP client calls tool "export_report" with arguments `{}`
- **AND** the task reaches status "completed"
- **AND** the SDK is flushed
- **THEN** exactly one event named "$mcp_tool_call" should be sent
- **AND** its property "$mcp_is_error" should be the boolean false
- **AND** its property "$mcp_is_task" should be the boolean true
