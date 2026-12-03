## Why

`$mcp_parameters` is how a server owner sees what a client sent with a call. The spec allows only
`name` and `arguments`, so the request's `_meta` is lost, although clients put useful facts there: a
trace id (`traceparent`) that links the call to its trace, the user's language (`openai/locale`), and
whatever a new client adds.

The SDKs do not agree on it today. `@posthog/mcp` and posthog-ruby send the whole request, with `_meta`
and the JSON-RPC `id` and `jsonrpc`. posthog-python sends only `name` and `arguments`, as the spec says.

The spec's reason for the short list is about `inputResponses` and `requestState`, which hold the
user's answers and the server's private state. It gives no reason to leave `_meta` out.

## What Changes

| Field of the request | Before | After |
|---|---|---|
| `name`, `arguments` | captured | captured |
| `_meta` | not captured | captured, without the client conversation id and `openai/userLocation` |
| `id`, `jsonrpc` | not captured | not captured, now with the reason |
| `inputResponses`, `requestState` | not captured | not captured |

- **Payload capture**: `params` holds `name`, `arguments`, and `_meta`, with three scenarios.
- **Acceptance**: the three scenarios.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: **Payload capture**.

## Impact

No event or property is added. `$mcp_parameters` gains `_meta` in SDKs that do not send it yet, and loses
`id` and `jsonrpc` in the two that send them. A saved query that reads `id` or `jsonrpc` stops working.
Tasks 4.1 to 4.5 list each SDK's follow-up.
