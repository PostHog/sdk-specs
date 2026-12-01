## MODIFIED Requirements

### Requirement: Session identity

Every MCP event SHALL carry a non-empty `$session_id` that groups one agent conversation as far as the
transport allows. A server that configured a session resolver (see "Configuration") decides this
itself: when the resolver returns a non-empty string for a request, the SDK derives `$session_id` from
that string as below, and the numbered rules do not apply; anything else, or a throw, falls through to
them. Only automatic instrumentation offers a resolver, and an SDK MAY leave it out. The server knows
what a session means for its product, and the resolver receives the request, so it can still return a
client conversation id itself; whatever it returns, including one value for many clients, is its
choice. The numbered rules never group requests from different clients, except clients whose rows in
"Client conversation ids" share a key, which names one conversation whichever of them sends it. The session comes from whoever groups the client's calls,
first match wins:

1. The client: a client conversation id (see "Client conversation ids") in the tool call's `_meta`.
2. The agent: a conversation handle (see "Conversation anchoring"), echoed by the agent or minted for this call and
   delivered in its result.
3. The transport: a transport session.
   - An id: a legacy `Mcp-Session-Id` that decodes as a PostHog session token gives its `sid` unchanged;
     any other id is derived as below. An id the framework assigns afresh to every request is not a
     transport session.
   - A one-client connection: the SDK generates a `ses_<UUIDv7>` when the connection opens (for stdio,
     when the process starts) and uses it for every request on that connection. A new connection gets a
     new one, and so does the first tool call that arrives 30 minutes or more after the previous tool
     call on that connection ended, because a desktop app can keep one stdio process alive across many
     separate chats. Every event of a call uses the id resolved when the call arrived.
4. Nobody: a stateless HTTP request carrying none of these gets a fresh `ses_<UUIDv7>` of its own.

A derived `$session_id` is `"ses_" + H(x) + H(x + "::salt")`. `H` runs two 32-bit FNV-1a lanes over the
input's characters (ASCII, so bytes, UTF-16 units, and code points agree), seeds `0x84222325` and
`0xcbf29ce4`, primes `0x1b3` and `0x193`, each step `lane = (lane XOR c) * prime mod 2^32`, and returns
the two lanes as 8 lowercase hex digits each. Derivation is deterministic so replicas, restarts, and
SDKs in different languages agree. A resolver value SHOULD be ASCII for the same reason: the SDKs read a
string's characters differently past ASCII.

Automatic instrumentation SHOULD set `$mcp_session_source` on every event to what produced its
`$session_id`: `"host"` for a session resolver, `"client_metadata"` for a client conversation id (rule 1), `"conversation"` for a
conversation handle (rule 2), `"transport"` for a transport session id or a replayed PostHog session
token (rule 3), and `"generated"` for an id the SDK generated itself, whether for a one-client
connection (rule 3) or a single request (rule 4). An event the SDK sends outside a request, such as a
server's custom event, takes the source of the session it carries. The manual API MAY set it. A server
reads fragmentation from it directly: calls whose source is `"generated"` on a stateless HTTP server
are grouped by nothing.

A custom event the server captures while a tool call runs, from its handler or from work the handler
started, SHALL carry the `$session_id` and `$mcp_session_source` that call resolved when it arrived,
even when other requests reach the same server instance meanwhile. It SHOULD carry the identity resolved
for that call (see "Person identity"), and SHALL NOT carry one resolved for a request in another session.
A custom event captured outside any call carries the session the server instance last held, which is
never one a session resolver, a client conversation id, or a handle produced.

A legacy stateless HTTP server handles each request on a fresh instance, so the SDK MAY carry the
client's session in the `Mcp-Session-Id` of the `initialize` response, which the client replays: a
PostHog session token, the unpadded base64url of the compact JSON object
`{"sid":<session id>,"cn":<client name>,"cv":<client version>,"pv":<protocol revision>}`, where only
`sid` is required. It SHALL NOT mint a token for a 2026-07-28 request or when the request or transport
already carries a session, and SHALL return it only in that response, never store it on transport state
other clients share. A token is at most 4,096 characters, and base64 padding is accepted when decoding;
a value that does not decode to an object whose `sid` is a non-empty string of at most 128 characters
is not a token.

#### Scenario: A session resolver outranks a client conversation id
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring disabled and a session resolver that returns "tenant-42" for every request
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with `_meta` {"openai/session": "v1/conv-example-0001"}
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's "$session_id" should be "ses_49f24de273ad14bdc3c6e16273c81fd9"
- **AND** its "$mcp_session_source" should be "host"

#### Scenario: A custom event captured during a call keeps that call's session while another call runs
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring disabled, served over stateless HTTP by one instance shared by every client, whose tool "search_docs" waits for a signal and then captures custom event "docs_searched"
- **WHEN** an MCP client calls tool "search_docs" with `Mcp-Session-Id` set to the PostHog session token `{"sid":"ses_first"}`
- **AND** while that call waits, another MCP client calls tool "search_docs" with no session, and that call is signalled and finishes
- **AND** the first call is signalled and finishes
- **AND** the SDK is flushed
- **THEN** each "docs_searched" event should have the "$session_id" of the "$mcp_tool_call" event of the same call
- **AND** the first call's "docs_searched" event's "$session_id" should be "ses_first"

#### Scenario: Session ids derive identically across SDKs
- **GIVEN** a conversation handle "0190f0e8-7a6b-7c3d-9e4f-5a6b7c8d9e0f"
- **WHEN** the SDK derives a session id from it
- **THEN** the result should be "ses_6df45f0102a182bcd5e8dd5dad6c65a0"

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

