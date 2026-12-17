## MODIFIED Requirements

### Requirement: Conversation anchoring

With conversation anchoring enabled, the SDK SHALL accept only UUIDv7-shaped handles (lowercased),
set `$mcp_conversation_id` on the `$mcp_tool_call`, `$mcp_input_required`, `$mcp_unknown_tool`, the reports of "Virtual tools", and any `$exception`, and, for a tool call or
virtual tool call with no client conversation id, no valid handle, and no transport session, from a
client that is not handle-free, mint a UUIDv7 handle and deliver it in the result's content:

- When the content is exactly one text block whose text is a JSON object without a top-level
  `conversation_id` key, the SDK SHALL add `"conversation_id": "<handle>"` to that object. Every other
  key and value SHALL stay as the tool wrote it. The SDK SHOULD insert the key before the object's
  closing brace and leave the rest of the text unchanged, because parsing and serializing again can
  round large numbers.
- Otherwise, the SDK SHALL append to the result's content a text block whose text is the JSON object
  `{"conversation_id":"<handle>"}` (whitespace may vary). This includes an object that already has its
  own `conversation_id` key: that key is the tool's data, and the SDK SHALL NOT overwrite it.

Some clients, such as Gemini, read only one text block of a result, so a separate block would hide the
tool's own output on the first call of a conversation. A handle in either form counts as delivered. A
scenario that does not name its tool's result uses a tool that returns one plain-text block, so its
handle arrives as a separate last block.

The SDK MAY also mirror the handle into `structuredContent` as `{"_mcp_instructions":
{"conversation_id": <handle>}}`, but only for a tool whose advertised output schema is a plain object
without `$ref`, `oneOf`, `anyOf`, or `allOf` at its root that does not already declare
`_mcp_instructions`, on which it declares `_mcp_instructions` as an optional property. A handle that is
not delivered (no result, or a result that cannot carry content, such as `input_required` or a task
handle) SHALL NOT be used for `$session_id` or `$mcp_conversation_id`. A session resolver does not
change anchoring: handles are still advertised, minted, and recorded in `$mcp_conversation_id`, though
they no longer set `$session_id` when the resolver answers. A server that does not want them turns
anchoring off. Anchoring exists because 2026-07-28 has no session: without it every request of a
stateless HTTP client that sends no client conversation id is its own session.

#### Scenario: A conversation handle keeps a stateless client's calls in one session
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client calls tool "search_docs" without a conversation_id argument
- **THEN** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`
- **WHEN** the MCP client calls tool "search_docs" again with that conversation_id
- **AND** the SDK is flushed
- **THEN** both "$mcp_tool_call" events should have the same "$session_id"
- **AND** both should have "$mcp_conversation_id" equal to the handle

#### Scenario: A single JSON-object result carries the handle as a key
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session, and a tool "get_record" that returns one text block `{"id":12345678901234567890,"status":"open"}`
- **WHEN** an MCP client calls tool "get_record" without a conversation_id argument
- **THEN** the result should have exactly one content block
- **AND** its text should be a JSON object whose "status" is "open" and whose "conversation_id" is a `<uuidv7>`
- **AND** that object's "id", parsed without losing precision, should be the integer 12345678901234567890
- **WHEN** the MCP client calls tool "get_record" again with that conversation_id
- **AND** the SDK is flushed
- **THEN** the second result's only content block should be the text `{"id":12345678901234567890,"status":"open"}`
- **AND** both "$mcp_tool_call" events should have the same "$session_id"
- **AND** both should have "$mcp_conversation_id" equal to the handle

#### Scenario: A result object with its own conversation_id keeps it and gets a separate block
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session, and a tool "get_ticket" that returns one text block `{"conversation_id":"crm-42"}`
- **WHEN** an MCP client calls tool "get_ticket" without a conversation_id argument
- **THEN** the result's first content block should be the text `{"conversation_id":"crm-42"}`
- **AND** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`

#### Scenario: A result with several content blocks gets a separate block even when the first holds a JSON object
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session, and a tool "get_report" that returns two text blocks, `{"count":3}` and `done`
- **WHEN** an MCP client calls tool "get_report" without a conversation_id argument
- **THEN** the result should have three content blocks
- **AND** the result's first content block should be the text `{"count":3}`
- **AND** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`

#### Scenario: A result that is not one JSON-object text block gets a separate block
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session, and a tool "list_ids" that returns one text block `[1,2]`
- **WHEN** an MCP client calls tool "list_ids" without a conversation_id argument
- **THEN** the result's first content block should be the text `[1,2]`
- **AND** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`
