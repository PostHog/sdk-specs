## Context

Neither iOS nor Android gives an SDK a hook into an app action, so the developer wraps each one. The two platforms expose different details about a run, and their error types have different names.

## Goals / Non-Goals

**Goals:**

- One event for both platforms, so one insight covers them.
- Names that still fit if another platform adds app actions.

**Non-Goals:**

- Capturing app actions automatically.
- One shared list of error labels across platforms.

## Decisions

1. **One event with a surface property.** `$app_action_surface` tells App Intents from App Functions. Two events would make every cross-platform insight a union.
2. **Platform names for the method, shared names for the data.** Developers look for the term their platform uses. Analysts work across platforms.
3. **`outcome` next to `is_error`.** `$app_action_is_error`, `$app_action_error_type` and `$app_action_duration_ms` follow `mcp-analytics`. `$app_action_outcome` adds `cancelled`, which would otherwise count as either a success or an error.
4. **Error labels stay platform-specific.** iOS `entity_not_found` and Android `resource_not_found` follow each platform's own term, so a developer can look them up. Alternative considered: a shared list. It would need a lossy mapping that changes whenever a platform adds an error.
5. **Parameters are opt-in.** Agents put what the user typed or said into parameters.
6. **Flush after each event.** The system can suspend or kill the process as soon as the action returns.

## Risks / Trade-offs

- [A breakdown by `$app_action_error_type` across both platforms splits similar failures] → Filter by `$app_action_surface` first.
- [The flush is best effort, because waiting for the upload would delay the action's result] → The event goes through the SDK's normal queue, so an event already on disk is sent on a later launch.
