## Overview

`_meta` is what the client says about the call, next to the arguments the agent chose. It is captured as
it arrives, and gets the same masking and limits as the arguments.

## Key Decisions

- **Copy all of `_meta`.** Each client decides what goes in, and new keys appear without notice. A list of
  keys to keep, or to leave out, would be out of date at once, and the SDKs would drift apart.
- **Mask it like the arguments.** The credential passes of "Payload privacy" apply, keys included. The
  personal data pass does not, as for the rest of `$mcp_parameters`.
- **Keep the client conversation id.** "Client conversation ids" kept it out because `$session_id` already
  carries the grouping, not because it is sensitive: OpenAI documents `openai/session` as an anonymized
  id. Inside `_meta` it lets a server owner match a session to the client's or their own logs. It still
  appears in no other property, and `$session_id` is derived as before.
- **Leave out `id` and `jsonrpc`.** `jsonrpc` is always `"2.0"`. `id` only pairs a reply with its request on
  one connection. Many clients start at `1`, and a retry gets a new one, so it links nothing.
- **Do not require the reserved keys.** MCP TypeScript SDK v2 takes the `io.modelcontextprotocol/` keys
  out of `_meta` before a handler runs. Client name, client version, and protocol version have their own
  properties either way.

## Known limitations

Masking finds credentials, not personal data, so personal data in `_meta` is captured. One known case is
`openai/userLocation`, which OpenAI documents as a coarse location hint with city, region, country,
timezone, and coordinates. Another is `openai/subject`, an anonymized user id. A host that must not send
them turns off parameter capture or edits the event in the before-send hook.

## Alternatives Considered

- **Capture nothing from `_meta`**, as today. Rejected: it loses the trace id and the language.
- **Leave out `openai/userLocation` and the client conversation id.** Rejected: each exception is a list
  every SDK has to keep, and a new key would be captured anyway.
- **Capture only the names of its keys.** Rejected: the values are the useful part.
- **A property per useful key**, such as a trace id property. Not in conflict with this change, and
  left for later.
