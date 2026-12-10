## ADDED Requirements

### Requirement: Client capabilities

Every MCP event the SDK sends for a client request SHALL carry `$mcp_client_capabilities` when the SDK
can read that request's `_meta` and it holds a JSON object under
`io.modelcontextprotocol/clientCapabilities`, and SHALL NOT carry it otherwise. Revision 2026-07-28
puts the client's capabilities there on every request. The SDK SHALL NOT check the request's protocol
revision before reading the key. An `$exception` SHALL NOT carry the property: a failed call's
`$mcp_tool_call` already does.

The SDK SHALL read the object from the request that produced the event: the place the MCP framework
moved the reserved `io.modelcontextprotocol/` keys to before the handler ran (the request envelope in
MCP TypeScript SDK v2), and otherwise the request's `_meta` as the client sent it. It SHALL prefer that
object to a model the framework parsed it into, which can drop keys the framework does not know. Where
a framework rejects the request or hides its `_meta` before the SDK runs, the SDK sends no such
property and SHALL NOT parse the transport's raw body to find it. It SHALL NOT take the value from an
`initialize` request's `params.capabilities`, a session token, an earlier request, or state kept on the
server instance: an event carries only what its own request's `_meta` declared, and that holds for
`$mcp_initialize` too. Where the SDK cannot observe a legacy `initialize` and builds `$mcp_initialize`
from another request of that session, that request is the event's own.

The value SHALL be an array of tokens built from the object's keys, never from its values:

1. Each top-level key that is a non-empty string and whose value is a JSON object is a token.
2. Each key of such an object that is a non-empty string and whose own value is a JSON object is the
   token `<key>.<child>`.
3. Nothing deeper is read. A key whose value is not a JSON object (a boolean, number, string, array, or
   `null`) is not a token.
4. When the value of the top-level key `elicitation` is an object with no keys, `elicitation.form` is a token too, since
   the revision reads an empty `elicitation` as form mode only.
5. A token longer than 128 Unicode code points is left out. The remaining tokens are sorted by Unicode
   code point without duplicates, and only the first 32 are sent.

An object that yields no token gives `[]`, which says this request declared no optional capability:
the revision has a client declare the capabilities relevant to each request, so the value describes
the request and not everything the client supports. An absent property says the request did not
declare its capabilities this way, and SHALL NOT be read as
"unsupported". The property does not depend on the parameter capture option. The passes of "Payload
privacy" do not apply to the tokens: they are key names, sent as the client wrote them, so that every
SDK sends the same array. Under "Event size bounds" the property is optional and is dropped whole,
never shortened.

Every manual capture method that records a client request SHALL accept that request's `_meta`, and the
SDK SHALL set the property from it by the same rules. The caller passes the `_meta` as the client sent
it, reserved keys included.

#### Scenario: A request's declared capabilities are recorded as tokens
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client on protocol revision "2026-07-28" calls tool "search_docs" with `_meta` clientCapabilities `{"sampling": {"tools": {}}, "elicitation": {"form": {}, "url": {}}, "extensions": {"io.modelcontextprotocol/ui": {"mimeTypes": ["text/html"]}}, "roots": {"listChanged": true}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `["elicitation", "elicitation.form", "elicitation.url", "extensions", "extensions.io.modelcontextprotocol/ui", "roots", "sampling", "sampling.tools"]`

#### Scenario: A bare elicitation declares form mode
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client calls tool "search_docs" with `_meta` clientCapabilities `{"elicitation": {}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `["elicitation", "elicitation.form"]`

#### Scenario: A URL-only elicitation does not declare form mode
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client calls tool "search_docs" with `_meta` clientCapabilities `{"elicitation": {"url": {}}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `["elicitation", "elicitation.url"]`

#### Scenario: A client that declares nothing gets an empty array
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client calls tool "search_docs" with `_meta` clientCapabilities `{}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `[]`

#### Scenario: A capability the SDK does not know is still recorded
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client calls tool "search_docs" with `_meta` clientCapabilities `{"futureThing": {"mode": {}}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `["futureThing", "futureThing.mode"]`

#### Scenario: A request without the key carries no capabilities
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client calls tool "search_docs" with no `io.modelcontextprotocol/clientCapabilities` in `_meta`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event should not have property "$mcp_client_capabilities"

#### Scenario: Capabilities are not carried from one request to the next
- **GIVEN** an MCP server instrumented by the SDK that serves two requests on one instance
- **WHEN** an MCP client calls tool "search_docs" with `_meta` clientCapabilities `{"sampling": {}}`
- **AND** a second MCP client calls tool "search_docs" with no `io.modelcontextprotocol/clientCapabilities` in `_meta`
- **AND** the SDK is flushed
- **THEN** the first "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `["sampling"]`
- **AND** the second "$mcp_tool_call" event should not have property "$mcp_client_capabilities"

#### Scenario: Capabilities are recorded with parameter capture off
- **GIVEN** an MCP server instrumented by the SDK with parameter capture off
- **WHEN** an MCP client calls tool "search_docs" with `_meta` clientCapabilities `{"elicitation": {"form": {}}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `["elicitation", "elicitation.form"]`
- **AND** it should not have property "$mcp_parameters"

#### Scenario: A failed call's exception does not carry the capabilities
- **GIVEN** an MCP server instrumented by the SDK with a tool "explode" that throws
- **WHEN** an MCP client calls tool "explode" with `_meta` clientCapabilities `{"sampling": {}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `["sampling"]`
- **AND** the "$exception" event should not have property "$mcp_client_capabilities"

#### Scenario: A setting inside elicitation is not form mode
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client calls tool "search_docs" with `_meta` clientCapabilities `{"elicitation": {"form": true}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `["elicitation"]`

#### Scenario: A manually captured call records the capabilities from the _meta it is given
- **GIVEN** an MCP server that dispatches tool "search_docs" itself through the SDK's manual API
- **WHEN** an MCP client calls tool "search_docs" with `_meta` clientCapabilities `{"elicitation": {"form": {}}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_capabilities" should be `["elicitation", "elicitation.form"]`
