## Overview

One array property, read from the request that produced the event. The design favours a value a
person can filter on in an insight and a rule two SDKs implement identically.

## Key Decisions

- **An array of tokens, not booleans and not the object.** A fixed set of booleans freezes today's
  capability list into the spec. The object is not filterable in an insight, and its keys
  (`io.modelcontextprotocol/ui`) are awkward in a property path. An array is filtered with "contains"
  and expanded with `arrayJoin`, as `$mcp_listed_tool_names` already is.
- **Keys only.** The values are open settings objects, and `experimental` and `extensions` values are
  whatever a client puts there. Sending keys needs no privacy pass.
- **Parents are tokens too.** `elicitation` is present whenever `elicitation.form` is, so "supports
  elicitation at all" is one token.
- **Two levels, objects only.** The revision's capabilities are at most two levels deep
  (`sampling.tools`, `extensions.<name>`). A fixed depth bounds the work on a hostile object. A key
  with a non-object value is a setting, not a declaration: `roots.listChanged` is a boolean, and a
  token for it would read the same for `true` and `false`.
- **A bare `elicitation` adds `elicitation.form`.** The revision says an empty `elicitation` object
  means form mode only. Without this a form-capable client that sends the short form reads as
  unsupported, in the one filter the feature exists for.
- **The request only.** The revision forbids inferring capabilities from earlier requests, and a
  value remembered on a shared server instance can land on another client's event. A handshake's
  capabilities are a separate source with separate rules, which a later change may revisit.
- **No protocol revision check.** The key is in the reserved `io.modelcontextprotocol/` namespace, so
  a client that sends it is declaring capabilities. A manual-capture caller may not pass the revision
  at all, and an equality check would break at the next revision.
- **The raw object over a parsed model.** MCP Python SDK 2.3 parses the capabilities into a model that
  drops keys it does not know. The request's `_meta` still holds them.
- **`$exception` does not carry it.** Failure analysis reads `$mcp_tool_call` with `$mcp_is_error`, and
  that event carries the property. Leaving `$exception` alone keeps the change to the `$mcp_*` events.
- **The envelope before `_meta`.** Where a framework lifts the reserved keys out, `_meta` no longer has
  them, so the lifted copy is read first.
- **Code point order.** JavaScript's default sort compares UTF-16 units and orders some characters
  differently from Python's `sorted`. The order decides which tokens survive the cap, so it is named.
- **Independent of parameter capture.** The value is not part of `$mcp_parameters`, and a host that
  turns payloads off still needs it.

## Alternatives Considered

- **Read it from `$mcp_parameters`.** It is off when parameter capture is off, MCP TypeScript SDK v2
  takes the reserved keys out of `_meta` before the SDK sees the request, and a nested object is not
  filterable in an insight.
- **Tool calls only.** Every request carries the key, and the listing and report events are where a
  server author sees clients that never call a tool.

## Known limits

- Two different objects can give the same token when a key contains a dot: `{"a.b": {}}` and
  `{"a": {"b": {}}}`. Tokens are matched whole, never split.
- MCP TypeScript SDK v1 rejects a 2026-07-28 request over HTTP before any handler runs, so there the
  property appears only on transports without that check, such as stdio. The SDK does not parse the
  raw body to work around it.
- The privacy passes do not run on the tokens. A client that puts a secret in a capability key name
  sends it; the key is in a reserved protocol object the client wrote for the server to read, and
  redacting it would make the array differ between SDKs.
- An event with no client request behind it, such as one a host sends through `capture` outside a
  request, does not carry the property.
