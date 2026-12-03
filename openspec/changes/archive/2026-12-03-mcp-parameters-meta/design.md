## Overview

`_meta` is what the client says about the call, next to the arguments the agent chose. It is captured as
it arrives, with two exceptions, and gets the same masking and limits as the arguments.

## Key Decisions

- **Copy `_meta`, do not pick from it.** Each client decides what goes in, and new keys appear without
  notice. A list of keys to keep would be out of date at once, and the SDKs would drift apart.
- **Leave out `openai/userLocation`.** OpenAI documents it as a coarse location hint with city, region,
  country, timezone, and coordinates. It is there for the tool to use, the users did not choose to share
  it with analytics, and no pass of "Payload privacy" recognizes a place.
- **Leave out the client conversation id.** This is not new. "Client conversation ids" already says the
  SDK derives `$session_id` from it and sends the value in no property. Like the rest of that
  requirement, it applies only to a recognized client, so a key such as `sessionId` stays when another
  client sends it.
- **Keep the rest, `openai/subject` included.** OpenAI documents it as an anonymized user id. It helps
  count the users of a server that identifies nobody.
- **Leave out `id` and `jsonrpc`.** `jsonrpc` is always `"2.0"`. `id` only pairs a reply with
  its request on one connection. Many clients start at `1`, and a retry gets a new one, so it links nothing.
- **Do not require the reserved keys.** MCP TypeScript SDK v2 takes the `io.modelcontextprotocol/` keys
  out of `_meta` before a handler runs. Client name, client version, and protocol version have their own
  properties either way.

## Known limitations

A client can put personal data under a key this spec does not name. Masking finds credentials, not
personal data, so it would be captured. A host that must not send it turns off parameter capture or
edits the event in the before-send hook.

## Alternatives Considered

- **Capture nothing from `_meta`**, as today. Rejected: it loses the trace id and the language.
- **Capture only the names of its keys.** Rejected: the values are the useful part.
- **A property per useful key**, such as a trace id property. Not in conflict with this change, and
  left for later.
