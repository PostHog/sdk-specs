## Why

"Event options" points to an event properties callback that the spec never defines, and nothing
covers properties taken from a tool's result. The SDKs already ship both, with different rules:

| | Runs | Sees | SDK-owned keys | Credential redaction |
|---|---|---|---|---|
| `@posthog/mcp` `eventProperties` | before the handler, every event | request | may replace `$mcp_*` | no |
| `@posthog/mcp` `resultProperties` (posthog-js#5843) | after the handler, tool calls | tool name, request, result | `$mcp_*` ignored | no |
| posthog-python `event_properties` | before the handler, every event | request | may replace `$mcp_*` and `$session_id` | no |
| posthog-go `WithProperties` | after the handler, tool calls | request, result, error | `$mcp_*`, identity, and exception keys ignored | yes |

So the same host code yields different events per SDK.

With response capture off, a result properties callback is the only way facts about a result reach
the event, such as a domain status in `structuredContent` (`no_results` is a correct answer, not an
error) or how many items came back.

## What Changes

- **Configuration**: two rows, event properties and result properties.
- **Host properties** (new requirement): the callbacks and their rules, with three scenarios.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: **Configuration** and a new **Host properties** requirement.

## Impact

Go conforms today. `@posthog/mcp` and posthog-python need follow-ups (tasks 4.1 and 4.2). A JS or
Python host that sets an `$mcp_*` key from `eventProperties` loses that override and has to move it to
the before-send hook.
