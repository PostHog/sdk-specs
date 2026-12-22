## ADDED Requirements

### Requirement: Response size

The SDK SHALL set `$mcp_response_bytes` on every `$mcp_tool_call` that ended in a result it holds: the
number of bytes of the compact UTF-8 JSON of an object with only that result's `content` and
`structuredContent`, each left out when absent or null. A result with the one text block
`Found 3 results` counts `{"content":[{"type":"text","text":"Found 3 results"}]}`, 54 bytes. A tool can
succeed on every call and still hurt the agent by returning more than its context can hold; this is the
property that shows it.

- The SDK measures the result as the tool, or the framework on its behalf, produced it: before any
  redaction, placeholder, or limit of "Payload privacy", "Payload capture", and "Event size bounds", and
  without what the SDK itself adds (the conversation handle and `_mcp_instructions` of "Conversation
  anchoring").
- Nothing else in the result counts. `isError`, `resultType`, `_meta`, and the like are not tool output,
  and frameworks add different defaults for them, so counting them would give one tool two sizes.
- Compact JSON has no whitespace between tokens, no escape JSON does not require (`é`, `<`, and U+2028
  count as their UTF-8 bytes), and no key for an optional field that is not set. A null inside
  `structuredContent` counts. Numbers count as the platform writes them, so `1.0` can differ from `1` by
  two bytes between languages.
- An `isError` result is measured like any other, including one the framework built from a thrown error.
  When the SDK sees only the thrown error, there is no result to measure.
- `image`, `audio`, and `blob` data counts at the full length of its base64, as it is sent, although
  `$mcp_response` replaces it with a placeholder.
- The property SHALL be absent, never 0 or an estimate, when there is no result, when the result has
  neither `content` nor `structuredContent`, and when it cannot be serialized. A failure to measure SHALL
  NOT change the response or drop the event.
- The property is a number, so "Event size bounds" never shrinks or drops it.

The SDK SHALL set `$mcp_response_bytes` with the response capture option off too. **This is a small
addition to what is collected from a host that turned response capture off**: one number per call, and
no part of the content. The size has to be taken when the call happens, because nothing can work it out
later, and hosts with large results are the likeliest to turn capture off. A host that does not want it
removes it in the before-send hook.

Bytes are a proxy for tokens, not a count of them. The ratio depends on the model, the language, and the
kind of content; base64 media overstates it most, because models do not read an image as text. Which of
`content` and `structuredContent` reaches the model is the client's choice. The number compares tools and
finds outliers. An SDK SHALL NOT add a tokenizer to refine it.

Measuring SHALL cost at most one serialization of the result, and the SDK SHOULD reuse one it already
makes of the same value.

A lower-level manual method ("Manual capture") measures the response its caller passes, so the caller
SHOULD pass the tool's own result, before the handle is added. A caller that passes no response, or one
that is not a tool result, gets no `$mcp_response_bytes`.

#### Scenario: A plain-text result is measured
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs" that returns the text "Found 3 results"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 54

#### Scenario: Text is measured in bytes, not characters
- **GIVEN** an MCP server instrumented by the SDK with a tool "greet" that returns the text "Olá 👋 世界"
- **WHEN** an MCP client calls tool "greet"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 55

#### Scenario: Structured content counts next to the text
- **GIVEN** an MCP server instrumented by the SDK with a tool "count" that returns `structuredContent` `{"count":3,"note":null}` and the text block `{"count":3,"note":null}`
- **WHEN** an MCP client calls tool "count"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 110

#### Scenario: An isError result is measured
- **GIVEN** an MCP server instrumented by the SDK with a tool "get_record" that returns a result with isError true and the text "record not found"
- **WHEN** an MCP client calls tool "get_record"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_is_error" should be the boolean true
- **AND** its property "$mcp_response_bytes" should be the JSON number 55

#### Scenario: With response capture off, only the size is recorded
- **GIVEN** an MCP server instrumented by the SDK with response capture off and a tool "search_docs" that returns the text "Found 3 results"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 54
- **AND** the "$mcp_tool_call" event should not have property "$mcp_response"
- **AND** no sent event should contain "Found 3 results"

#### Scenario: The conversation handle is not counted
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session, and a tool "search_docs" that returns the text "Found 3 results"
- **WHEN** an MCP client calls tool "search_docs" without a conversation_id argument
- **AND** the SDK is flushed
- **THEN** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`
- **AND** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 54

#### Scenario: Media counts in full although its placeholder is sent
- **GIVEN** an MCP server instrumented by the SDK with a tool "screenshot" that returns one image block with mimeType "image/png" and 20,000 characters of base64 data
- **WHEN** an MCP client calls tool "screenshot"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 20063
- **AND** the "$mcp_response" should not contain image data

## MODIFIED Requirements

### Requirement: Payload capture

Automatic instrumentation SHALL capture `$mcp_parameters` as
`{"request": {"method": "tools/call", "params": {"name": <tool>, "arguments": <arguments>}}}`
(`arguments` is `{}` when absent), on `$mcp_tool_call`, `$mcp_input_required`, and
`$mcp_task_created`. `params` SHALL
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
`$mcp_error_message` while error message capture is on ("Failure capture"), measuring the result once for
`$mcp_response_bytes` ("Response size"), and passing the request or the result to a host callback.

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
