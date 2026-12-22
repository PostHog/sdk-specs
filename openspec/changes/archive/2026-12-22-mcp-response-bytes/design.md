## Overview

The size is one integer on the event the call already sends. The work is in defining it so every SDK
gives the same number for the same tool.

## Key Decisions

- **Name.** `$mcp_response_bytes`, next to `$mcp_response`, with the unit as a suffix like
  `$mcp_duration_ms`.
- **`content` and `structuredContent` only.** The first idea was the whole serialized result. The same
  tool then has two sizes: the Python MCP SDK always writes `"isError":false`, the TypeScript one writes
  only what the tool returned, and newer revisions add `resultType`. None of that is tool output.
- **Before the SDK's own changes.** Redaction and truncation shrink the payload, and the handle appears
  only on some calls, so either would make a tool's size depend on analytics settings.
- **Recorded with response capture off.** Those hosts have no other way to see the size, and it is a
  number. The cost is new work on a path the "Payload capture" rule had emptied. That rule exists because
  building a payload took about 120 ms for 0.7 MB (PostHog/posthog-python#1346). Most of that is copying,
  sanitizing, and truncating; one native serialization of a 1 MB result takes about a millisecond. The
  SDK PRs report their measurements.
- **Absent, never 0.** A zero would pull averages down and read as a tool that returns nothing.
- **Base64 counts in full.** It is what the server sends and the client receives. It overstates what a
  model reads, so a product view should be able to set media tools apart.

## Alternatives Considered

- **A token count.** Rejected: it needs a tokenizer per model, which is a heavy dependency and slow on
  large results, and the server does not know which model reads the result.
- **The length of `$mcp_response`.** Rejected: it is cut to 102,400 bytes and absent with capture off.
- **No size with response capture off, or a separate option for it.** An option can still be added if a
  host objects to the number. The before-send hook removes it until then.
- **The bytes on the wire.** Rejected: they include the JSON-RPC envelope and transport framing, and the
  SDK does not see them.

## Open Questions

None.
