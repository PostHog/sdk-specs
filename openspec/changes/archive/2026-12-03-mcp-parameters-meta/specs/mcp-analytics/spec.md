## MODIFIED Requirements

### Requirement: Client conversation ids

The SDK SHALL read a row's key only from a request that row's recognition rule recognizes, so an
unprefixed key such as `sessionId` is read only from the client that defines it. This table lists every
key the SDK reads for a client conversation id, and a request comes from a recognized client when it
matches a row's recognition rule:

| Client | `_meta` key | Value | Recognized client when | Handle |
|--------|-------------|-------|------------------------|--------|
| ChatGPT | `openai/session` | a printable id | the HTTP `User-Agent` matches `^openai-mcp/[^\s(]*\s*\(\s*chatgpt\s*[;,)]`, ignoring case | none |
| Other OpenAI clients | `openai/session` | a printable id | the HTTP `User-Agent` starts with `openai-mcp/` | fallback |
| OpenAI Codex | `sessionId` | a UUID | the HTTP `User-Agent` starts with `codex-mcp-client/`, or the client name is `codex-mcp-client` | fallback |
| VS Code | `vscode.conversationId` | a UUID | the HTTP `User-Agent` starts with `Visual Studio Code/` or `Visual Studio Code - Insiders/`, or the client name is `Visual Studio Code` or `Visual Studio Code - Insiders` | fallback |
| Claude | `com.anthropic/session` | a printable id | the HTTP `User-Agent` is `Claude-User` or starts with `claude-code/`, or the client name is `Anthropic/ClaudeAI` or `claude-code` | fallback |
| Cursor | `gen_ai.conversation.id` | a printable id | the HTTP `User-Agent` starts with `Cursor/`, or the client name is `Cursor` or `cursor-vscode` | fallback |

The client name is `$mcp_client_name` as "Client and server identity" resolves it for the request.
Every recognition rule ignores case. Rows are checked in table order, and the first row that
recognizes a request is its client's row: the SDK reads only that row's key and applies only that
row's Handle. A printable id is 1 to 128 printable ASCII characters (0x20 to 0x7E), compared and
derived as sent. A UUID is 32 hexadecimal digits in the 8-4-4-4-12 hyphenated form, of any version, compared and derived
lowercased; the nil UUID (all zeros) is not one.

So `openai-mcp/1.0.0 (ChatGPT)` and `openai-mcp/1.0.0 ( chatgpt; web)` are ChatGPT,
`openai-mcp/1.0.0`, `openai-mcp/1.0.0 (Codex)`, and `openai-mcp/1.0.0 (ChatGPT-Agent)` are other
OpenAI clients, and `Mozilla/5.0 openai-mcp/1.0.0 (ChatGPT)` is neither. An `openai-mcp/` request is
an other OpenAI client whatever its client name, so it never reads `sessionId`.

A value that is not a string of its row's value shape is not a client conversation id. The SDK SHALL derive `$session_id` from `<key> + ":" + <value>`, so ids under two keys
never derive the same session, and SHALL NOT send the value itself in any property but the `_meta` of
`$mcp_parameters` (see "Payload capture"). A client
conversation id wins over a conversation handle, because the client sends its id on every call while a
handle groups calls only while the agent copies it into each one: when a call carries both, the SDK
SHALL ignore the handle for `$session_id` and `$mcp_conversation_id`. A call with a client conversation
id SHALL NOT set `$mcp_conversation_id`, which holds only SDK-minted handles.
The SDK SHALL read client conversation ids whether or not conversation anchoring is enabled: reading
one adds nothing the client sees. A handle-free client is a recognized client whose row's Handle is
"none": the SDK leaves `conversation_id` out of its listing (see "Arguments the SDK injects") and mints
it no handle. A row reads "none" only when its client sends an id on every call, and "fallback" when
some versions or kinds of conversation send none, which keep the handle. Being handle-free changes
only what the SDK advertises and mints; a valid handle such a client echoes counts like any other.

#### Scenario: A client conversation id sets the session and adds no conversation_id block
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with `_meta` {"openai/session": "v1/conv-example-0001"}
- **THEN** the result should contain no `conversation_id` text block
- **WHEN** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's "$session_id" should be "ses_2f5d35b7108d17c807766f2f769a1e8c"
- **AND** it should have no "$mcp_conversation_id"
- **AND** its "$mcp_session_source" should be "client_metadata"

#### Scenario: A client conversation id wins over a conversation handle
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with arguments `{"query": "flags", "conversation_id": "0190f0e8-7a6b-7c3d-9e4f-5a6b7c8d9e0f"}` and `_meta` {"openai/session": "v1/conv-example-0001"}
- **AND** the SDK is flushed
- **THEN** the tool handler should receive arguments `{"query": "flags"}`
- **AND** the "$mcp_tool_call" event's "$session_id" should be "ses_2f5d35b7108d17c807766f2f769a1e8c"
- **AND** it should have no "$mcp_conversation_id"

#### Scenario: A client conversation id sets the session with conversation anchoring disabled
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring disabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with `_meta` {"openai/session": "v1/conv-example-0001"}
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's "$session_id" should be "ses_2f5d35b7108d17c807766f2f769a1e8c"

#### Scenario: An invalid client conversation id falls back to a handle
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "codex-mcp-client/0.50.0" calls tool "search_docs" with `_meta` {"sessionId": "not-a-uuid"}
- **THEN** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`

#### Scenario: An invalid id from a handle-free client gets no handle
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with `_meta` {"openai/session": ""} twice
- **THEN** neither result should contain a `conversation_id` text block
- **WHEN** the SDK is flushed
- **THEN** the two "$mcp_tool_call" events should have different "$session_id" values

#### Scenario: Codex and VS Code ids set the session
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "codex-mcp-client/0.50.0" calls tool "search_docs" with `_meta` {"sessionId": "019A4F2E-1C3D-7B8A-9E0F-1A2B3C4D5E6F"}
- **AND** an MCP client on protocol revision "2026-07-28" with `_meta` clientInfo name "Visual Studio Code" calls tool "search_docs" with `_meta` {"vscode.conversationId": "3f1c2b7e-8d4a-4c6b-9a1e-5f2d7c8b9a0e"}
- **THEN** neither result should contain a `conversation_id` text block
- **WHEN** the SDK is flushed
- **THEN** the Codex call's "$session_id" should be "ses_0fdf126b8e2c1f9689ca12f3dd3383e6"
- **AND** the VS Code call's "$session_id" should be "ses_0571acb894e6753d33e37e5c2b327c59"

#### Scenario: Other OpenAI, Claude, and Cursor ids set the session
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (Codex)" calls tool "search_docs" with `_meta` {"openai/session": "v1/conv-example-0002"}
- **AND** an MCP client with `User-Agent` "Claude-User" calls tool "search_docs" with `_meta` {"com.anthropic/session": "conv-example-0003"}
- **AND** an MCP client with `User-Agent` "Cursor/2.0.0" calls tool "search_docs" with `_meta` {"gen_ai.conversation.id": "conv-example-0004"}
- **THEN** no result should contain a `conversation_id` text block
- **WHEN** the SDK is flushed
- **THEN** the OpenAI call's "$session_id" should be "ses_2f5d376a108d1c81981437baef65d7fd"
- **AND** the Claude call's "$session_id" should be "ses_c17a08a8c1b6d9f73938338cab87f78f"
- **AND** the Cursor call's "$session_id" should be "ses_881d659a466ca5f7ff38c86ae42f638f"

#### Scenario: A Claude client named in _meta is recognized
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client on protocol revision "2026-07-28" with `_meta` clientInfo name "claude-code" calls tool "search_docs" with `_meta` {"com.anthropic/session": "conv-example-0003"}
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's "$session_id" should be "ses_c17a08a8c1b6d9f73938338cab87f78f"

#### Scenario: A fallback client's call without its id gets a handle
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "Claude-User" calls tool "search_docs" without `_meta` "com.anthropic/session"
- **THEN** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`

#### Scenario: A key is read only from the client that defines it
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "example-client/1.0" calls tool "search_docs" with `_meta` {"sessionId": "019a4f2e-1c3d-7b8a-9e0f-1a2b3c4d5e6f", "openai/session": "v1/conv-example-0001"}
- **THEN** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`
- **WHEN** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's "$session_id" should not be "ses_0fdf126b8e2c1f9689ca12f3dd3383e6" or "ses_2f5d35b7108d17c807766f2f769a1e8c"
- **AND** its "$mcp_session_source" should be "conversation"

#### Scenario: A handle-free client's call gets no conversation_id block without its id
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" without `_meta` "openai/session"
- **THEN** the result should contain no `conversation_id` text block

### Requirement: Payload capture

Automatic instrumentation SHALL capture `$mcp_parameters` as
`{"request": {"method": "tools/call", "params": {"name": <tool>, "arguments": <arguments>, "_meta": <_meta>}}}`
(`arguments` is `{}` when absent, and `_meta` is left out when absent or empty), on `$mcp_tool_call` and
on `$mcp_input_required`. `request` SHALL hold only `method` and `params`: `jsonrpc` is the same on every
call, and `id` only pairs a reply with its request on one connection. `params` SHALL hold only `name`,
`arguments`, and `_meta`: `requestState` is server state and is never captured, and an MRTR retry's
`inputResponses` reach the event only as the choices of `$mcp_input_responses` (see "Optional events").

`_meta` SHALL be the request's whole `_meta` as the SDK receives it, the client conversation id included,
with the passes of "Payload privacy" and the limits of "Property reference" applied as to `arguments`. A
framework may take the reserved `io.modelcontextprotocol/` keys out before the SDK sees the request, so
they MAY be absent.

The response capture option governs `$mcp_response` on `$mcp_tool_call` and the content of
`$mcp_input_requests`. In `$mcp_response`, `image` and `audio` blocks and `resource` blocks with a
`blob` SHALL be replaced by text placeholders.

#### Scenario: Automatic instrumentation captures arguments in the request shape
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags", "context": "find docs"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"method": "tools/call", "params": {"name": "search_docs", "arguments": {"query": "flags"}}}}`

#### Scenario: A call's whole _meta is captured
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with `_meta` {"traceparent": "00-0af7651916cd43dd8448eb211c80319c-b7ad6b7169203331-01", "openai/locale": "el-GR", "openai/userLocation": {"city": "Athens"}}
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"params": {"_meta": {"traceparent": "00-0af7651916cd43dd8448eb211c80319c-b7ad6b7169203331-01", "openai/locale": "el-GR", "openai/userLocation": {"city": "Athens"}}}}}`

#### Scenario: A client conversation id stays in the captured _meta and still sets the session
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with `_meta` {"openai/session": "v1/conv-example-0001"}
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"params": {"_meta": {"openai/session": "v1/conv-example-0001"}}}}`
- **AND** its "$session_id" should be "ses_2f5d35b7108d17c807766f2f769a1e8c"

#### Scenario: A credential in _meta is redacted
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with `_meta` {"token": "hunter2", "callback": "https://svc:hunter2@internal.test/done"}
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"params": {"_meta": {"token": "[redacted]"}}}}`
- **AND** the "$mcp_parameters" should not contain "hunter2"
