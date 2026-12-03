## MODIFIED Requirements

### Requirement: Payload capture

Automatic instrumentation SHALL capture `$mcp_parameters` as
`{"request": {"method": "tools/call", "params": {"name": <tool>, "arguments": <arguments>, "_meta": <_meta>}}}`
(`arguments` is `{}` when absent, and `_meta` is left out when absent or empty), on `$mcp_tool_call` and
on `$mcp_input_required`. `request` SHALL hold only `method` and `params`: `jsonrpc` is the same on every
call, and `id` only pairs a reply with its request on one connection. `params` SHALL hold only `name`,
`arguments`, and `_meta`: `requestState` is server state and is never captured, and an MRTR retry's
`inputResponses` reach the event only as the choices of `$mcp_input_responses` (see "Optional events").

`_meta` SHALL be the request's `_meta` as the SDK receives it, without the client conversation id (see
"Client conversation ids") and without `openai/userLocation`, which says where the user is, and which no
pass of "Payload privacy" recognizes. A framework may take the reserved `io.modelcontextprotocol/` keys
out before the SDK sees the request, so they MAY be absent.

The response capture option governs `$mcp_response` on `$mcp_tool_call` and the content of
`$mcp_input_requests`. In `$mcp_response`, `image` and `audio` blocks and `resource` blocks with a
`blob` SHALL be replaced by text placeholders.

#### Scenario: Automatic instrumentation captures arguments in the request shape
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags", "context": "find docs"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"method": "tools/call", "params": {"name": "search_docs", "arguments": {"query": "flags"}}}}`

#### Scenario: A call's _meta is captured without the user's location
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with `_meta` {"traceparent": "00-0af7651916cd43dd8448eb211c80319c-b7ad6b7169203331-01", "openai/locale": "el-GR", "openai/userLocation": {"city": "Athens"}}
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"params": {"_meta": {"traceparent": "00-0af7651916cd43dd8448eb211c80319c-b7ad6b7169203331-01", "openai/locale": "el-GR"}}}}`
- **AND** the "$mcp_parameters" should not contain "Athens"

#### Scenario: A client conversation id is left out of the captured _meta
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with `_meta` {"openai/session": "v1/conv-example-0001", "openai/locale": "el-GR"}
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"params": {"_meta": {"openai/locale": "el-GR"}}}}`
- **AND** no event should contain "v1/conv-example-0001"

#### Scenario: A credential in _meta is redacted
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with `_meta` {"token": "hunter2", "callback": "https://svc:hunter2@internal.test/done"}
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"params": {"_meta": {"token": "[redacted]"}}}}`
- **AND** the "$mcp_parameters" should not contain "hunter2"
