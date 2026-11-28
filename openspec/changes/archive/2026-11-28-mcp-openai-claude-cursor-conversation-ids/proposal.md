## Why

A server listed in a public app directory may have to turn off the injected `conversation_id`
argument. Its sessions then survive only where the SDK reads the client's own conversation id, and
the table reads one for ChatGPT, Codex, and VS Code. PostHog's own MCP server records which `_meta`
keys each client sends (PostHog/posthog#139366). Over the 24 hours to 2026-11-28, clients the table
does not recognize sent a per-conversation key on most calls:

| Client | `User-Agent` / client name | `_meta` key | Calls carrying it |
|---|---|---|---|
| OpenAI clients without a ChatGPT parenthetical | `openai-mcp/1.0.0` | `openai/session` | 100% |
| Codex through OpenAI's hosted connector | `openai-mcp/1.0.0 (Codex)` | `openai/session` | 97% |
| Claude.ai | `Claude-User` / `Anthropic/ClaudeAI` | `com.anthropic/session` | 92% |
| Claude Code | `claude-code/<version>` / `claude-code` | `com.anthropic/session` | 39% |
| Cursor | `Cursor/<version>` / `Cursor`, `cursor-vscode` | `gen_ai.conversation.id` | 99.8% |

## What Changes

- **Client conversation ids**: three rows, each with Handle "fallback": other OpenAI clients
  (`openai/session` from any `openai-mcp/` User-Agent, after the ChatGPT row), Claude
  (`com.anthropic/session`), and Cursor (`gen_ai.conversation.id`).
- A *printable id* names the value shape ChatGPT's row already used, so the new rows share it.
- Scenarios: an id from each new row sets the session, a Claude client named in `_meta` is
  recognized, and a fallback client's call without its id gets a handle.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: **Client conversation ids**.

## Impact

Calls from these clients that carry an id get their `$session_id` from it, with or without
conversation anchoring. Those calls also get `$mcp_session_source: "client_metadata"`, no
`$mcp_conversation_id`, and no `conversation_id` result block, and an echoed handle no longer sets
their session. Calls without one behave as today. ChatGPT stays handle-free. A hosted Codex request
with an `openai-mcp/` User-Agent reads `openai/session` and no longer `sessionId`.
