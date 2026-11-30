## MODIFIED Requirements

### Requirement: Arguments the SDK injects

The SDK SHALL advertise each of these arguments that is enabled on every tool in `tools/list`, leaving
the registered tool unchanged: `context` (the agent's reason for the call), `llm_model` (the agent's
model), and `conversation_id`. The SDK SHALL:

- leave `conversation_id` out of a listing requested by a handle-free client (see "Client conversation
  ids"). That client names the conversation in `_meta`, so the argument would only add a second, weaker
  grouping key. The SDK SHOULD also leave out the `_mcp_instructions` output-schema declaration of
  "Conversation anchoring", but MAY keep it where the MCP framework validates every client's result
  against the tool schema of the latest listing, whichever client requested it: there, a handle-free
  listing without the declaration would fail the next client's result that mirrors its handle. The
  property is optional, and the SDK SHALL NOT write `_mcp_instructions` into `structuredContent` for a
  handle-free client;

- mark `context` required where it removes it before the MCP framework validates arguments, because
  models fill required arguments, and optional otherwise, so no call is rejected for omitting it.
  `llm_model` SHALL be optional: an agent that does not know its model would otherwise guess one, and
  the model a client sends in `_meta` ("Tool call event") takes precedence anyway. `conversation_id`
  SHALL be optional: the agent has no handle on its first call;
- skip injecting an argument into a tool that already declares that name, and skip all three for a
  tool whose root schema uses `$ref`, `oneOf`, `anyOf`, or `allOf` (logging a warning);
- remove injected arguments before the handler runs and keep them out of `$mcp_parameters`;
- treat an argument a server's tool declares itself as the tool's data: pass it through, capture it in
  `$mcp_parameters`, and never read it as intent, model, or handle;
- resolve ownership during `tools/call` from the tool registry or the original tool definition, even
  when the server instance did not serve `tools/list`. If the framework exposes no readable registry,
  automatic instrumentation SHALL provide a host callback that resolves the original tool by name.
  The callback returns the original schema, before SDK injection, in the same form that the host
  advertises it. Ownership learned from a listing on the current instance wins. A missing result or
  callback failure leaves ownership unknown,
  logs the failure, and does not change the MCP response. The SDK strips only arguments that it can
  prove it owns;
- preserve the order and content of the server's tool list otherwise, apart from the
  `_mcp_instructions` output-schema declaration of "Conversation anchoring".

A string `context` value becomes `$mcp_intent` (a value that is not a string is omitted) with
`$mcp_intent_source: "context_parameter"`; a server-provided fallback sets `"inferred"`. An empty
intent (blank, or `"{}"`) SHALL be omitted. When a request carries a standardized intent in `_meta`
(such as the proposed `io.modelcontextprotocol/aiInvocation` `userIntent`), the SDK SHOULD prefer it,
with `$mcp_intent_source: "client_metadata"`. The default description of every free-text argument the
SDK advertises (`context`, and the virtual tools' report arguments) SHALL tell the agent to leave out
personal and identifying information. The injected `context` one SHALL ask for a few words naming the call's
purpose, describing people and entities by role ("a customer"), and SHALL tell the agent not to quote
the user. `$mcp_intent` records why a tool was called. Quoted user text adds the conversation's
content, including names that pattern redaction misses, and says nothing more about the purpose.
This does not apply to the `context` report argument of `get_more_tools` (see "Virtual tools"),
which holds a report, not a purpose.

On every event that carries a model, the model comes from request `_meta` as `"client_metadata"` (the proposed
`io.modelcontextprotocol/aiInvocation` `model`, or a known client key such as `x-codex-turn-metadata`
`model`), else from the `llm_model` argument as `"self_reported"`. A blank or `"unknown"` model SHALL
be omitted with its source; otherwise it is sanitized per "Payload privacy".

#### Scenario: The context argument is advertised, captured, and removed
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs" whose schema declares only "query"
- **WHEN** an MCP client lists tools
- **THEN** the advertised schema for "search_docs" should declare a string property "context"
- **WHEN** the MCP client calls tool "search_docs" with arguments `{"query": "flags", "context": "find the flags docs"}`
- **AND** the SDK is flushed
- **THEN** the tool handler should receive arguments `{"query": "flags"}`
- **AND** the "$mcp_tool_call" event's property "$mcp_intent" should be "find the flags docs"
- **AND** its property "$mcp_intent_source" should be "context_parameter"

#### Scenario: Only a handle-free client's listing has no conversation_id argument
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled and a tool "search_docs" whose schema declares only "query"
- **WHEN** an MCP client with `User-Agent` "openai-mcp/1.0.0 (ChatGPT)" lists tools
- **THEN** the advertised schema for "search_docs" should declare a string property "context"
- **AND** it should not declare a property "conversation_id"
- **WHEN** an MCP client with `User-Agent` "example-client/1.0" lists tools
- **THEN** the advertised schema for "search_docs" should declare a property "conversation_id"
- **WHEN** an MCP client with `User-Agent` "codex-mcp-client/0.50.0" lists tools
- **THEN** the advertised schema for "search_docs" should declare a property "conversation_id"

#### Scenario: A fresh low-level server resolves injected argument ownership
- **GIVEN** automatic instrumentation creates a fresh low-level server for `tools/call`
- **AND** the tool "search_docs" has a strict schema that declares only "query"
- **AND** that server instance has not served `tools/list`
- **AND** a host callback resolves tool "search_docs" to its original schema before SDK injection
- **WHEN** the MCP client calls tool "search_docs" with arguments `{"query": "flags", "context": "find docs", "llm_model": "model-a"}`
- **THEN** the tool handler should receive arguments `{"query": "flags"}`
- **AND** the "$mcp_tool_call" event's property "$mcp_intent" should be "find docs"
- **AND** the "$mcp_tool_call" event's property "$mcp_llm_model" should be "model-a"
