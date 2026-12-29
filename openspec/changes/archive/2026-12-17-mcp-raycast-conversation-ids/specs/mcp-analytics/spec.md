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
| Raycast | `gen_ai.conversation.id` | a UUID | the HTTP `User-Agent` starts with `Raycast/` or `RaycastAgents/`, or the client name is `raycast` or `Raycast Agents` | fallback |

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
never derive the same session, and SHALL NOT send the value itself in any property. A client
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

#### Scenario: Raycast ids set the session
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "Raycast/1.0.0" calls tool "search_docs" with `_meta` {"gen_ai.conversation.id": "5f0c24ec-5a9f-86ae-862f-a79354952bc0"}
- **AND** an MCP client on protocol revision "2026-07-28" with `_meta` clientInfo name "Raycast Agents" calls tool "search_docs" with `_meta` {"gen_ai.conversation.id": "5F0C24EC-5A9F-86AE-862F-A79354952BC0"}
- **THEN** neither result should contain a `conversation_id` text block
- **WHEN** the SDK is flushed
- **THEN** both "$mcp_tool_call" events' "$session_id" should be "ses_cc730e235aa9d258aa9b211b9fba615c"
- **AND** their "$mcp_session_source" should be "client_metadata"

#### Scenario: A Raycast id that is not a UUID falls back to a handle
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "RaycastAgents/1.0.0" calls tool "search_docs" with `_meta` {"gen_ai.conversation.id": "conv-example-0004"}
- **THEN** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`
- **WHEN** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's "$session_id" should not be "ses_881d659a466ca5f7ff38c86ae42f638f"
- **AND** its "$mcp_session_source" should be "conversation"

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
