## Why

Raycast and Raycast Agents name the chat on the MCP tool calls they make for one, as Cursor does and
under the same key. The table of "Client conversation ids" recognizes neither app, so a server that
keeps no session groups their calls by the SDK's handle. The handle starts one call later and holds
only while the model copies it into each call.

What each app sends:

| Client | `User-Agent` | Client name | `_meta` key | Value |
|---|---|---|---|---|
| Raycast | `Raycast/<version> (...)` | `raycast` | `gen_ai.conversation.id` | a lowercase UUID (version 8) |
| Raycast Agents | `RaycastAgents/<version> (...)` | `Raycast Agents` | `gen_ai.conversation.id` | a lowercase UUID (version 8) |

- The key is on every `tools/call` made for a chat. A call made outside a chat carries none.
- The value is derived from the chat's id and the server's, so it is the same for every call a chat
  makes to one server and differs between servers.
- Both apps put the client name in `_meta["io.modelcontextprotocol/clientInfo"]` on every request,
  on every protocol revision, and in the `User-Agent` over HTTP.

## What Changes

- **Client conversation ids**: one row, Raycast, with Handle "fallback". It reads
  `gen_ai.conversation.id` as a UUID when the `User-Agent` starts with `Raycast/` or
  `RaycastAgents/`, or the client name is `raycast` or `Raycast Agents`.
- Scenarios: a Raycast id sets the session from either app, by `User-Agent` and by client name, and
  a value that is not a UUID falls back to a handle.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: **Client conversation ids**.

## Impact

Calls from these clients that carry an id get their `$session_id` from it, with or without
conversation anchoring. Those calls also get `$mcp_session_source: "client_metadata"`, no
`$mcp_conversation_id`, and no `conversation_id` result block, and an echoed handle no longer sets
their session. Calls without one behave as today. No other row changes.
