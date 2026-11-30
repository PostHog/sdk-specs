## ADDED Requirements

### Requirement: Host properties

An SDK that lets the host add its own properties to MCP events SHALL follow this requirement. It
SHOULD let the host add properties to `$mcp_tool_call` from the request and the tool's result, and MAY
also let it add properties to every event of a request from the request alone. Names follow the platform: `resultProperties` and
`eventProperties` in `@posthog/mcp`, `event_properties` in posthog-python, `WithProperties` in
posthog-go.

- **Result properties** receives the tool name, the request, and the result, and returns properties
  for that call's `$mcp_tool_call` and its `$exception`. It runs once per tool call that ends in a
  result the client receives, including `isError` results and results the MCP SDK or a framework
  built from a thrown error. It does not run for an `input_required` round, a task handle, a virtual
  tool, or an unknown tool. It receives the result as the tool produced it, before the SDK writes a
  conversation handle into it.
- **Event properties** receives the request and runs once per request. Its properties go on every MCP
  event that request produces.

An SDK MAY offer one callback in place of both, which runs once per tool call after the handler and
receives the request, and the result when there is one. Its properties go on `$mcp_tool_call` and its
`$exception`.

Properties from these callbacks follow these rules:

- Result properties win over event properties on the same key.
- Host properties SHALL NOT set a property the SDK owns: a key that starts with `$mcp_` or
  `$exception_`, or `$session_id`, `$set`, `$groups`, `$process_person_profile`, `$debug_images`, or
  `$cymbal_errors`. The SDK ignores
  such a key and keeps the rest. A host changes these through the before-send hook.
- Host property values go through the credential passes of "Payload privacy", not the personal data
  pass, and count toward "Event size bounds" as optional properties.
- An SDK whose callbacks may be asynchronous MAY require the result properties callback to be
  synchronous and ignore an asynchronous return, so the result is not delayed (see "Observer-only
  instrumentation").
- A callback that fails is handled as in "Event options": the request does not fail, and the event is
  sent without that callback's properties. A return that is not a key-value object is a failure, and a
  rejection SHALL NOT reach the host as an unhandled error.

#### Scenario: Result properties record a fact about the result with response capture off
- **GIVEN** an MCP server instrumented by the SDK with response capture off and a tool "search_slots"
  that returns structured content {"status":"no_results","slots":[]}
- **AND** a result properties callback that returns the structured content's "status" as "search_status"
- **WHEN** an MCP client calls tool "search_slots"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "search_status" should be the string "no_results"

#### Scenario: Result properties win over event properties
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs" that returns the text "ok"
- **AND** an event properties callback that returns {"plan":"free","tier":"pro"}
- **AND** a result properties callback that returns {"plan":"team"}
- **WHEN** an MCP client calls tool "search_docs"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "plan" should be the string "team"
- **AND** its property "tier" should be the string "pro"

#### Scenario: Host properties do not replace properties the SDK owns
- **GIVEN** an MCP server instrumented by the SDK with a tool "get_record" that returns a result with
  isError true
- **AND** a result properties callback that returns {"$mcp_is_error":false,"$session_id":"host","plan":"pro"}
- **WHEN** an MCP client calls tool "get_record"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_is_error" should be the boolean true
- **AND** its property "$session_id" should not be the string "host"
- **AND** its property "plan" should be the string "pro"
- **AND** the "$exception" event's property "plan" should be the string "pro"

#### Scenario: A failing result properties callback drops only its properties
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs" that returns the text "ok"
- **AND** a result properties callback that throws
- **WHEN** an MCP client calls tool "search_docs"
- **AND** the SDK is flushed
- **THEN** the MCP client should receive the text "ok"
- **AND** exactly one event named "$mcp_tool_call" should be sent
