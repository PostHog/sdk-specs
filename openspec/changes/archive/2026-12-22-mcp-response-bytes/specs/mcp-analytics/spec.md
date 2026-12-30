## ADDED Requirements

### Requirement: Response size

The SDK SHALL set `$mcp_response_bytes` on every `$mcp_tool_call` that ended in a result it holds: the
number of bytes of the compact UTF-8 JSON of an object with only that result's `content` and
`structuredContent`, each left out when absent or null. `content` is a JSON array, and an empty one
counts; `structuredContent` is any other JSON value than null. A result with the one text block
`Found 3 results` counts `{"content":[{"type":"text","text":"Found 3 results"}]}`, 54 bytes. A tool can
succeed on every call and still hurt the agent by returning more than its context can hold; this is the
property that shows it.

- The SDK measures the result as the tool, or the framework on its behalf, produced it: before any
  redaction, placeholder, or limit of "Payload privacy", "Payload capture", and "Event size bounds", and
  without what the SDK itself adds (the conversation handle and `_mcp_instructions` of "Conversation
  anchoring").
- Nothing else in the result counts. `isError`, `resultType`, `_meta`, and the like are not tool output,
  and frameworks add different defaults for them, so counting them would give one tool two sizes.
- Compact JSON has no whitespace between tokens, no escape JSON does not require (`é` and `<`
  count as their UTF-8 bytes), and no key for an optional field that is not set. A null inside
  `structuredContent` counts. Two differences between platforms are allowed: numbers count as the
  platform writes them, so `1.0` can differ from `1` by two bytes, and a serializer that always escapes
  U+2028 and U+2029, such as Go's `encoding/json`, counts three more bytes for each.
- An `isError` result is measured like any other, including one the framework built from a thrown error.
  When the SDK sees only the thrown error, there is no result to measure.
- `image`, `audio`, and `blob` data counts at the full length of its base64, as it is sent, although
  `$mcp_response` replaces it with a placeholder.
- The property SHALL be absent, never 0 or an estimate, when there is no result, when the result has
  neither `content` nor `structuredContent`, and when it cannot be serialized. A failure to measure SHALL
  NOT change the response or drop the event.
- The size is taken before "Event size bounds" applies, so it can be far larger than the event. Under
  that requirement it is an optional property like any other: there is nothing in it to truncate, and
  dropping it is a last resort.

With the response capture option off, the SDK SHALL set `$mcp_response_bytes` to the size rounded up to
the next multiple of 1,024 (1 to 1,024 bytes give 1024, 1,025 give 2048), and SHALL NOT send the exact
size in any property. An exact size can give the answer away: `true` and `false` differ by one byte, and
`$mcp_parameters` may say what was asked. Rounded, short answers look the same, and a result large enough
to matter still stands out. The size has to be taken when the call happens, because nothing can work it
out later.

**This is still an addition to what is collected from a host that turned response capture off**: one
coarse number per call. It does not hide everything, because a short answer and one of several kilobytes
round to different values. SDK documentation SHALL say that the size is sent with the option off, that it
is rounded, and that the before-send hook can remove it. That hook runs after the measuring, so it
removes the number and not the work.

Bytes are a proxy for tokens, not a count of them. The ratio depends on the model, the language, and the
kind of content; base64 media overstates it most, because models do not read an image as text. Which of
`content` and `structuredContent` reaches the model is the client's choice. The number compares tools and
finds outliers. An SDK SHALL NOT add a tokenizer to refine it.

Measuring SHALL cost at most one serialization of the result.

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

#### Scenario: With response capture off, only the rounded size is recorded
- **GIVEN** an MCP server instrumented by the SDK with response capture off and a tool "search_docs" that returns the text "Found 3 results"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 1024
- **AND** the "$mcp_tool_call" event should not have property "$mcp_response"
- **AND** no sent event should contain "Found 3 results"

#### Scenario: A large result still stands out with response capture off
- **GIVEN** an MCP server instrumented by the SDK with response capture off and a tool "export" that returns a text block of 2,000,000 ASCII letters
- **WHEN** an MCP client calls tool "export"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 2000896

#### Scenario: The size is taken before truncation
- **GIVEN** an MCP server instrumented by the SDK with a tool "export" that returns a text block of 2,000,000 ASCII letters
- **WHEN** an MCP client calls tool "export"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 2000039
- **AND** its serialized properties should be at most 102400 bytes

#### Scenario: The size is taken before redaction
- **GIVEN** an MCP server instrumented by the SDK with a tool "get_user" that returns `structuredContent` `{"user":"ada","password":"hunter2"}` and the text block `{"user":"ada","password":"hunter2"}`
- **WHEN** an MCP client calls tool "get_user"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_response_bytes" should be the JSON number 138
- **AND** the "$mcp_response" should not contain "hunter2"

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
