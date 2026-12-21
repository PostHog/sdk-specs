## 1. Spec delta

- [x] 1.1 Update **Tool call event**, **Payload capture**, **Manual capture**, and **Optional events** for task handles, `$mcp_task_created`, `$mcp_is_task`, and no-polling rules

## 2. Canonical spec

- [x] 2.1 Property reference: add `$mcp_is_task` and include `$mcp_task_created` on shared properties
- [x] 2.2 Acceptance: add `@mcp_task_created_capable` scenario and assert `$mcp_is_task: true` on completed tasks in `acceptance/public/mcp-analytics.feature`

## 3. Validation

- [x] 3.1 Run `openspec validate --specs --strict`
- [x] 3.2 Sync the delta and archive the change

## 4. Downstream follow-ups (separate changes, not this one)

- [ ] 4.1 posthog-js: suppress `$mcp_tool_call` on task handles (`resultType: "task"` and `CreateTaskResult`), emit `$mcp_task_created`, and add `isTask` + `captureTaskCreated` to `PostHogMCP`
- [ ] 4.2 posthog-python: suppress `$mcp_tool_call` on task handles, emit `$mcp_task_created`, and add `is_task` + `capture_task_created` to `PostHogMCP`
- [ ] 4.3 posthog-go, posthog-ruby, posthog-rs: suppress `$mcp_tool_call` on task handles, emit `$mcp_task_created`, and support `isTask` in the manual API
- [ ] 4.4 posthog and posthog.com: register `$mcp_task_created` and `$mcp_is_task` in taxonomy and docs
- [ ] 4.5 posthog-sdk-test-harness: step bindings for `@mcp_task_created_capable` and `$mcp_is_task`
