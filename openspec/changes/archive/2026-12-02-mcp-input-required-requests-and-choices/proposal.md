## Why

The 2026-07-28 revision gives MCP servers a new way to ask the user for input, such as an approval or
a form: the tool returns an `input_required` result, and the client retries the call with the
answers. `$mcp_input_required` already keeps these rounds out of the tool-call count, but it carries
only the request methods. A server owner can see that a tool asked, but not what it asked or whether
the user went ahead. Hosts that need the outcome send their own confirmation property on
`$mcp_tool_call` instead.

The spec kept the requests' and answers' content off the event because the user's answers can hold
personal data that the credential passes do not remove. That reason applies to the answers. The
choice the user made (`accept`, `decline`, or `cancel`) is a protocol value with no personal data, and
the questions are written by the server, like a tool result.

## What Changes

| Property | Event | Change |
|---|---|---|
| `$mcp_input_requests` | `$mcp_input_required` | New: the round's `inputRequests` without `_meta`, `task`, `requestState`, or a form's pre-filled `default` values. Only an elicitation keeps its `params`. Its `message` is sanitized as free text, the rest gets the credential passes. With response capture off, only `method` and `mode` remain |
| `$mcp_input_responses` | the retry's `$mcp_tool_call`, or the next `$mcp_input_required` | New: one entry per answer, keeping only an `action` of `accept`, `decline`, or `cancel`; any other answer is `{}` |
| `$mcp_parameters` | `$mcp_input_required` | Now also sent on a round, built as on a tool call |

- **Payload capture**: `$mcp_parameters` also goes on `$mcp_input_required`. `inputResponses` reach
  events only as `$mcp_input_responses`. Response capture also governs the content of
  `$mcp_input_requests`.
- **Manual capture**: the call step takes the request's `inputResponses`. A method that captures a
  round takes its `inputRequests`, and the SDK builds both properties from them.
- **Payload privacy** and **Event size bounds**: both cover the new properties and their keys.
- **Optional events**: the `$mcp_input_required` bullet defines both properties, with six
  scenarios.
- **Configuration** and **Property reference**: the response capture row and three property rows.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: **Payload capture**, **Manual capture**, **Payload privacy**, **Event size bounds**,
  **Optional events**, the
  **Configuration** table, and the **Property reference** table.

## Impact

Hosts get two new properties and lose nothing: no event, property, or count changes. posthog-python
implements the change in PostHog/posthog-python#1305, apart from the response capture rule, because
posthog-python has no response capture option yet. posthog-go and posthog-rs already emit
`$mcp_input_required` with the methods only. `@posthog/mcp` and posthog-ruby do not emit it yet. Tasks 5.1 to 5.6 list each SDK's follow-up.
