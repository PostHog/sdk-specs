## Why

A server author who builds on an optional client feature, such as a form elicitation that confirms a
destructive tool, needs to know which calls came from a client that supports it. Without that, a call
that was not confirmed looks the same whether the client could not be asked or the server did not ask.
Servers record this today as custom properties of their own, each with its own name and rule.

MCP revision 2026-07-28 makes the answer available on every request: the client declares its
capabilities in `_meta` under `io.modelcontextprotocol/clientCapabilities`, and there is no handshake
to remember them from. No SDK reads that key, and no `$mcp_*` property carries it.

## What Changes

- Add the property `$mcp_client_capabilities`: the keys the client declared in the request's `_meta`,
  as a sorted array of tokens such as `["elicitation", "elicitation.form", "sampling"]`. `$exception`
  does not carry it.
- Add the requirement **Client capabilities**: where the value is read from, how the tokens are built,
  which events carry it, and that a request without the key carries no such property.
- Say that every manual capture method that records a client request accepts that request's `_meta`.
- Add acceptance scenarios for a declared set, a bare `elicitation`, a URL-only `elicitation`, and an
  empty object.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: adds the **Client capabilities** requirement and one row of **Property reference**.

## Impact

One property is added and no event changes. It is absent for a request that does not carry the key,
which in practice includes every request of an earlier revision: capabilities a client declared in an `initialize`
handshake are not read, and a later change can add them without changing what this one sends. Manual
capture methods for `tools/list` and the other optional events gain a `_meta` input where they lack
one. Tasks 4.1 to 4.6 list the follow-ups.
