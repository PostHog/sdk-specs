## MODIFIED Requirements

### Requirement: Payload capture

Automatic instrumentation SHALL capture `$mcp_parameters` as
`{"request": {"method": "tools/call", "params": {"name": <tool>, "arguments": <arguments>}}}`
(`arguments` is `{}` when absent), on `$mcp_tool_call` and on `$mcp_input_required`. `params` SHALL
hold only `name` and `arguments`: `requestState` is server state and is never captured, and an MRTR
retry's `inputResponses` reach the event only as the choices of `$mcp_input_responses` (see "Optional
events"). The response capture option governs `$mcp_response` on `$mcp_tool_call` and the content of
`$mcp_input_requests`. In `$mcp_response`, `image` and `audio` blocks and `resource` blocks with a
`blob` SHALL be replaced by text placeholders.

With parameter capture off the SDK SHALL NOT send `$mcp_parameters` on any event, and with response
capture off it SHALL NOT send `$mcp_response` on `$mcp_tool_call`. An option that is off SHALL skip the
work that builds its payload, not only the property: the SDK SHALL NOT copy, serialize, sanitize, or
truncate the argument values to build `$mcp_parameters`, nor the result to build `$mcp_response`. A
payload has no size limit before "Event size bounds" applies, so work on one that is then discarded is
avoidable latency ("Observer-only instrumentation") that grows with data the host chose not to send.
An SDK SHALL NOT implement either option by removing the property from a built event; the before-send
hook runs after that work and is not a substitute. For `$mcp_input_requests` with response capture
off, the SDK SHOULD read only each request's `method` and an elicitation's `mode`, without serializing
the request.

This rule covers only the work done for those payloads. Work another requirement asks for is
unchanged, such as reading the top-level argument names for `$mcp_input_keys` and
`$mcp_input_aliases_used`, reading the injected arguments, reading an `isError` result's text for
`$mcp_error_message` while error message capture is on ("Failure capture"), and passing the request or
the result to a host callback.

#### Scenario: Automatic instrumentation captures arguments in the request shape
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags", "context": "find docs"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"method": "tools/call", "params": {"name": "search_docs", "arguments": {"query": "flags"}}}}`

#### Scenario: With parameter and response capture off, a call is recorded without its payloads
- **GIVEN** an MCP server instrumented by the SDK with parameter capture off and response capture off and a tool "search_docs" that returns the text "Found 3 results"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags"}`
- **AND** the SDK is flushed
- **THEN** exactly one event named "$mcp_tool_call" should be sent
- **AND** the "$mcp_tool_call" event should not have property "$mcp_parameters"
- **AND** the "$mcp_tool_call" event should not have property "$mcp_response"
- **AND** its property "$mcp_tool_name" should be "search_docs"
- **AND** its property "$mcp_is_error" should be the boolean false
- **AND** no sent event should contain "flags" or "Found 3 results"

