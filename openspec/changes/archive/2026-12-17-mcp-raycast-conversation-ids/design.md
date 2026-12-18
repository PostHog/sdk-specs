## Context

The row comes from the two clients' source, which is not public, and not from recorded `_meta` keys
as the 2026-11-28 rows did. A server that records `$mcp_request_meta_keys` can check it against the
`Raycast/` and `RaycastAgents/` User-Agents. Neither app sends a model name in `_meta`, so the model
rule is unchanged.

## Decisions

### 1. One row for both apps

Raycast and Raycast Agents send the same key, the same value shape, and derive the value the same
way, so one row names both. `Raycast/` is not a prefix of `RaycastAgents/`, so the rule lists both
User-Agent tokens, and both client names.

### 2. The value is a UUID

Cursor's row reads the same key as a printable id, because Cursor's value has no documented shape.
Raycast's is always a UUID, so its row takes the narrower shape the table already defines for Codex
and VS Code. Anything else from a Raycast client is not an id, and the call falls back to the handle.
Both apps send the UUID lowercased, so lowercasing before derivation changes nothing they send.

The two rows share a key, so "Session identity" lets one value derive one session from either. A
Cursor conversation and a Raycast chat would have to send the same string for that to happen.

### 3. The row falls back to the handle

The key is only on calls made for a chat, and versions of either app from before the key shipped send
none. A handle-free row would leave those calls with no grouping on a stateless server, so the row
keeps the `conversation_id` argument and the handle. A call that carries the id still gets no result
block, because the id wins over the handle.

### 4. Recognition by `User-Agent` or client name

As for the other rows. Both apps call servers over HTTP, where the `User-Agent` recognizes them, and
over stdio, where only the client name does.

## Risks / Trade-offs

- Sessions for these clients get longer and fewer, matching one chat per session.
- The value differs per server, so a chat's calls to two servers never share a session, even when both
  servers report to one PostHog project. The clients do this so that two servers cannot match their
  calls to the same chat.
- The rule depends on product names. If one changes, the SDK stops reading the key and falls back to
  the handle, which is today's behavior.
