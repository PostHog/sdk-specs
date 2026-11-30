## Why

"Event options" points to an event properties callback that the spec never defines, and nothing
covers properties taken from a tool's result. The SDKs already ship both, with different rules:

| | Runs | Sees | SDK-owned keys | Credential redaction |
|---|---|---|---|---|
| `@posthog/mcp` `eventProperties` | every event | request | may replace `$mcp_*`, `$session_id`, and `$set` | no |
| `@posthog/mcp` `resultProperties` (posthog-js#5843) | tool calls | tool name, request, result | `$mcp_*` ignored; `$session_id` and `$exception_list` replaced | no |
| posthog-python `event_properties` | every event, after the handler on tool calls | request | may replace `$mcp_*`, `$session_id`, and `$set` | no |
| posthog-go `WithProperties` | tool calls, after the handler | request, result, error | `$mcp_*`, identity, and a fixed list of exception keys ignored | key, token, and URL passes only |

So the same host code yields different events per SDK.

With response capture off, a result properties callback is the only way facts about a result reach
the event, such as a domain status in `structuredContent` (`no_results` is a correct answer, not an
error) or how many items came back.

## What Changes

- **Configuration**: two rows, event properties and result properties.
- **Host properties** (new requirement): the callbacks and their rules, with four scenarios.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: **Configuration** and a new **Host properties** requirement.

## Impact

No SDK conforms fully today. posthog-go is closest. Tasks 4.1 to 4.4 list each SDK's gaps.

Once the SDKs follow, a JS or Python host that sets any SDK-owned key from `eventProperties` or
`resultProperties` loses that override: `$mcp_*`, `$session_id`, `$set`, `$groups`,
`$process_person_profile`, or an `$exception_*` key. It has to move to the before-send hook. A Go
host that sets an `$exception_*` key outside Go's fixed list loses it too.
