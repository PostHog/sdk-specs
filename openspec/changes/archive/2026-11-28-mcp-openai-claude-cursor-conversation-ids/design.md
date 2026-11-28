## Context

The rows and percentages come from `$mcp_request_meta_keys` on PostHog's own MCP server (proposal).
No client in that window sent a model name in `_meta` except Codex, so the model rule is unchanged.

## Decisions

### 1. Every new row falls back to the handle

None of the new keys arrives on every call. Claude Code sends its key on 39% of calls and Claude.ai on
92%. A handle-free row would leave the rest with no grouping on a stateless server, so each new row
keeps the `conversation_id` argument and the handle. A call that carries the id still gets no result
block, because the id wins over the handle.

### 2. `openai/session` from any `openai-mcp/` client, after ChatGPT

OpenAI's surfaces share the `openai-mcp/` token (the 2026-11-04 design), and the key is
vendor-prefixed, so reading it from any of them cannot pick up another vendor's meaning. ChatGPT's row
stays first and handle-free. The new row recognizes what the ChatGPT pattern leaves out: no
parenthetical, `(Codex)`, `(Agent Builder)`. Both rows share the key, so one value derives one session
from either, and "Session identity" allows that grouping for rows that share a key. Claude.ai and
Claude Code share theirs the same way.

The row sits above Codex's, so a hosted Codex request with an `openai-mcp/` User-Agent reads
`openai/session` even if its client name is `codex-mcp-client`. That request carries `openai/session`
on 97% of calls, and its `sessionId` is not observed. Placing the row below Codex's would lose the 97%
whenever such a request also names itself `codex-mcp-client`.

### 3. Recognition by `User-Agent` or client name

As for Codex and VS Code. Claude.ai calls over HTTP; Claude Code and Cursor also run servers over
stdio, where only the client name recognizes them. Claude.ai's `User-Agent`, `Claude-User`, carries no
version, so the rule matches it whole. The earlier design's `claude-ai` client name came from local
servers in the desktop app, which run over stdio, where the transport session already groups calls.

### 4. Values are printable ids

`com.anthropic/session` and `gen_ai.conversation.id` are opaque strings with no documented shape.
They get the bound ChatGPT's row uses: 1 to 128 printable ASCII characters, derived as sent. The
bound keeps derivation identical across languages and caps what an untrusted client can put through
the hash. A longer or non-ASCII value is not an id, and the call falls back to the handle.

## Risks / Trade-offs

- Sessions for these clients get longer and fewer, matching one conversation per session.
- A conversation whose calls carry the key only some of the time splits in two: calls with the key
  join the key's session, and calls without it join the handle's. Claude Code's 39% may be per
  version or per server rather than per call, which the recorded keys cannot tell apart.
- The rules depend on product names. If one changes, the SDK stops reading the key and falls back
  to the handle, which is today's behavior.
