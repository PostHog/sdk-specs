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

#### Scenario: Automatic instrumentation captures arguments in the request shape
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags", "context": "find docs"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_parameters" should include `{"request": {"method": "tools/call", "params": {"name": "search_docs", "arguments": {"query": "flags"}}}}`

### Requirement: Manual capture

An SDK SHALL offer a manual API for servers it cannot instrument automatically, such as a custom
dispatcher, a gateway, or a framework without an adapter. Given the same traffic, its step-based path
SHALL produce the same `$mcp_tool_call` and `$exception` events as automatic instrumentation; for the
events of "Optional events" it MAY offer capture methods. It SHALL work in three steps. A list step
takes the server's tools and the listing request's HTTP headers when there are any, and returns them with the injected arguments advertised. A call step takes the
tool's registered definition (input schema, description, `_meta`) when the tool exists, the arguments
as the agent sent them, the request's `_meta`, the HTTP headers when there are any, the transport
session when there is one, the client's `initialize` `clientInfo` when the caller holds one bound to
the request's transport session, the request's `inputResponses` when there are any, whether the tool
exists (known to exist, known not to, or unknown for a server with no registry), and the time the request started; it returns the arguments for the handler
and a call context, and for a tool known not to exist it emits `$mcp_unknown_tool` where the SDK does.
The transport session is either a raw id, derived per rule 3 of "Session identity", or a key the caller
keeps for the lifetime of a one-client connection, which the SDK tracks and rotates. A result step
takes the call context and the outcome (the result or the error, an explicit error type and whether the
failure is expected if the caller knows them, and when it ended); it sends the events and returns the
result to deliver, with a minted handle appended. From these inputs the SDK applies every other rule of
this spec itself: the `$mcp_parameters` shape, intent and model, `$session_id`, person and client
identity, failure capture (apart from the error classifier), privacy, and size bounds.

A method that captures `$mcp_input_required` takes the round's `inputRequests`. It and the
lower-level method below take a request's `inputResponses` as the client sent them. From these the SDK
builds `$mcp_input_requests` and `$mcp_input_responses` by the rules of "Optional events", so a caller
never filters them itself.

A lower-level method MAY also accept a finished call's fields directly, for a server that already holds
them; it is exempt from producing the same events as automatic instrumentation. It sends
`$mcp_parameters` and `$mcp_response` as the caller passes them, takes whether a failure is expected
next to its explicit error type, and follows the rest of this spec for everything else. A client
conversation id applies only when the caller passes the request's `_meta` together with the `User-Agent`
or client name that recognizes its client. A `$session_id` the caller passes is sent unchanged as the
transport session unless a client conversation id or a conversation handle applies; without any of
these, each call gets a fresh `ses_<UUIDv7>`, as rule 4 of "Session identity" gives a stateless
request, so a server on a one-client connection SHOULD pass its connection's id.

#### Scenario: A manually captured call matches the automatic one
- **GIVEN** an MCP server that dispatches tool "search_docs" itself through the SDK's manual API
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags", "context": "find the flags docs"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's properties "$mcp_tool_name", "$mcp_intent", "$mcp_parameters", and "$mcp_is_error" should equal those automatic instrumentation sends for the same call
- **AND** its property "$session_id" should be a non-empty string

#### Scenario: A manually captured failure can be marked expected
- **GIVEN** an MCP server that records a failed call to tool "query" through the SDK's manual API with error type "rate_limited" and expected true
- **WHEN** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_is_error" should be the boolean true
- **AND** its property "$mcp_error_type" should be "rate_limited"
- **AND** its property "$mcp_error_expected" should be the boolean true

### Requirement: Payload privacy

Captured strings SHALL NOT carry the credentials and personal data the rules below recognize. Each
redaction replaces what it matched with `[redacted]`, unless a rule names another placeholder. Before
sending, the SDK SHALL:

- redact the value of every key that, case-insensitively and as a whole,
  is one of: authorization, cookie, set-cookie, x-api-key, token, password, secret, or api key, api
  token, access token, refresh token, client secret, private key written with `-`, `_`, or no
  separator;
- redact PostHog tokens (`ph` plus a lowercase letter and `_`, then 20 or more of `[A-Za-z0-9_-]`,
  between word boundaries, where only ASCII letters, digits, and `_` are word characters, so a name
  such as `graphs_per_dashboard_and_insight` is kept), URL user info, and URL query and fragment
  fields named by that key list or as a signature (such as `sig`, `signature`, `X-Amz-Signature`);
- redact, inside any string, the value of a JSON member whose key is on that key list, writing
  `"[redacted]"` so JSON stays valid (`"password": "hunter2"` becomes `"password": "[redacted]"`),
  because a tool that returns `structuredContent` also returns it as JSON text. The value is a string,
  number, boolean, or flat array of those; a string may be cut off at a line end or the text's end,
  even after a trailing `\`. Values that nest objects, and JSON inside a JSON string, are out of scope;
- replace with the placeholder `[binary data redacted - not supported by PostHog MCP analytics]` a
  string of 10,240 or more characters that is a `data:` URL whose header ends in `;base64,`, or that,
  once any trailing run of `=` is set aside, is not empty and has first and last 1,024 characters all
  from one alphabet: base64 with `\r` and `\n`, because MIME and PEM base64 break lines, or base64url;
- redact email addresses, IP addresses, Luhn-valid card numbers, US social security numbers, and phone
  numbers from `$mcp_intent` and every property "Property reference" marks sanitized as free text.

The personal data pass SHALL NOT apply to `$mcp_parameters`, `$mcp_response`, `$mcp_error_message`,
`$exception` values, or `$mcp_input_requests` outside each `params.message`. They carry what the
server's own tools received, asked, and returned, data the host already holds, and the SDK relays it as
captured, after the credential passes above. A host that must not send it turns off parameter or
response capture, or edits events in the before-send hook, which is the only way in an SDK that has no
capture options.

Object keys inside `$mcp_parameters`, `$mcp_response`, `$mcp_input_requests`, and
`$mcp_input_responses` are captured strings too, because a result
keyed by data (a link check keyed by signed URL) carries the credential in the key. The key list is
matched against each key as received; the key then SHALL get the PostHog token, URL, JSON member, and
binary passes, with the key limit of "Property reference" in place of the string limit. The SHOULD on
other credential-shaped values below does not extend to keys, because entropy detectors read field names
such as `Get_Organization_Memberships` as credentials. When cutting or redaction makes keys of one object
equal, the SDK SHALL keep the entry whose key as received sorts first by Unicode code point.
The key list SHALL NOT apply to the top-level keys of `$mcp_input_requests` and `$mcp_input_responses`:
they name the server's questions, so a question called `password` does not make its entry a secret. It
applies inside each entry. `$mcp_input_keys` SHALL count a name the PostHog token or URL pass would change as a name that was not
recorded.

These passes SHALL cost in proportion to the property limits, not to the payload. The SDK SHALL first
apply the entry and nesting limits of "Property reference" and the key-based redaction. For each
remaining string with a limit, object keys included, it SHALL run the binary check on the uncut string,
cut the string to its limit plus 1,024 characters, run the remaining passes, then cut it to its limit,
or, when the first cut removed text, also run the same remaining passes on the string's first limit
characters, with no truncation marker, keep the longest common prefix of the two results, compared by
Unicode code point, and cut that to its limit. The margin lets a match that crosses the limit be
recognized whole. A match split by the cut at the limit can be left raw in the second result, but the
first redacts it, and a match no longer than the margin that is split by the cut at the margin lies past
the end of the second result, so the common prefix holds neither. Scanning the whole payload first makes
one large result cost hundreds of milliseconds.

The SDK SHOULD also redact other credential-shaped values (known key formats, long high-entropy
tokens). It SHALL expose a before-send hook that can modify or drop each MCP event after this
requirement and "Event size bounds" apply, whose output is exempt from both, following the
`before-send-hook` capability (a hook that throws drops the event); dropping a `$mcp_tool_call` also
drops its `$exception`.

#### Scenario: Credentials in arguments and error text are redacted
- **GIVEN** an MCP server instrumented by the SDK with a tool "fetch_page" that fails with message "GET https://svc:hunter2@internal.test/doc?token=abc failed"
- **WHEN** an MCP client calls tool "fetch_page" with arguments `{"url": "https://example.com", "api_key": "sk-live-123"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" arguments should have "api_key" equal to "[redacted]"
- **AND** the "$mcp_error_message" should not contain "hunter2"
- **AND** the "$mcp_error_message" should not contain "token=abc"

#### Scenario: A credential in a result's JSON text copy is redacted
- **GIVEN** an MCP server instrumented by the SDK with a tool "get_user" that returns `structuredContent` `{"user":"ada","password":"hunter2"}` and the text block `{"user":"ada","password":"hunter2"}`
- **WHEN** an MCP client calls tool "get_user"
- **AND** the SDK is flushed
- **THEN** the first text block in "$mcp_response" should be `{"user":"ada","password":"[redacted]"}`
- **AND** the "$mcp_response" should not contain "hunter2"

#### Scenario: A credential in an object key is redacted
- **GIVEN** an MCP server instrumented by the SDK with a tool "check_links"
- **WHEN** an MCP client calls tool "check_links" with arguments `{"links": {"https://bucket.test/a.png?X-Amz-Signature=abc123": "logo"}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should not contain "abc123"
- **AND** the "$mcp_parameters" should contain "logo"

#### Scenario: A long signed link used as an object key keeps its start
- **GIVEN** an MCP server instrumented by the SDK with a tool "check_links"
- **WHEN** an MCP client calls tool "check_links" with arguments `{"links": {"<link>": "report"}}`, where `<link>` is "https://acme.s3.amazonaws.com/q3.pdf?token=" followed by 1,300 "A" characters, then "&X-Amz-Signature=abc123"
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should contain "https://acme.s3.amazonaws.com/q3.pdf"
- **AND** the "$mcp_parameters" should not contain "AAAAAAAAAAAAAAAAAAAA"
- **AND** the "$mcp_parameters" should contain "report"

#### Scenario: A PostHog token is redacted only as a whole word
- **GIVEN** an MCP server instrumented by the SDK with a tool "save_note"
- **WHEN** an MCP client calls tool "save_note" with arguments `{"note": "key phc_AbCdEfGhIjKlMnOpQrStUvWx for graphs_per_dashboard_and_insight"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should not contain "phc_AbCdEfGhIjKlMnOpQrStUvWx"
- **AND** the "$mcp_parameters" should contain "graphs_per_dashboard_and_insight"

#### Scenario: Line-wrapped base64 in a result is replaced
- **GIVEN** an MCP server instrumented by the SDK with a tool "export" that returns a text block of 157 lines of 76 base64 characters joined by `\r\n`, the last line ending in "=="
- **WHEN** an MCP client calls tool "export"
- **AND** the SDK is flushed
- **THEN** the first text block in "$mcp_response" should be "[binary data redacted - not supported by PostHog MCP analytics]"

#### Scenario: Personal data in tool payloads is relayed as captured
- **GIVEN** an MCP server instrumented by the SDK with a tool "lookup_customer" that returns the text "Customer ada@example.com"
- **WHEN** an MCP client calls tool "lookup_customer" with arguments `{"email": "ada@example.com", "context": "look up ada@example.com"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should contain "ada@example.com"
- **AND** the "$mcp_response" should contain "ada@example.com"
- **AND** the "$mcp_intent" should not contain "ada@example.com"

### Requirement: Event size bounds

Every MCP event's properties, `$set` and `$groups` included, SHALL serialize to at most 102,400 bytes
of compact UTF-8 JSON, without ever dropping the event or a required property of "Tool call event". The
bound covers the properties the MCP instrumentation builds; values the client adds afterwards from its
global or context layers (`capture`) are outside it, and capture's own event size limit applies to them. An SDK
MAY fit the event to the bound again after its request context adds properties (posthog-rs does). The
SDK SHALL shrink `$mcp_response` and `$mcp_parameters` first and other optional properties after them.
To shrink is to truncate string values to a smaller cap of the SDK's choosing, keeping their start, and
to drop the property only when it still does not fit; the order is normative, the caps are not;
`$mcp_error_message` is truncated, never dropped. On `$mcp_input_required`, `$mcp_input_requests`
shrinks with `$mcp_parameters` and is never dropped: each request keeps at least its `method`. The SDK
SHOULD bound them in one pass (apply the
limits of "Property reference" first, then measure) rather than re-serializing repeatedly.

#### Scenario: A very large response still produces a bounded event
- **GIVEN** an MCP server instrumented by the SDK with a tool "export" that returns a 2 MB text block
- **WHEN** an MCP client calls tool "export"
- **AND** the SDK is flushed
- **THEN** exactly one event named "$mcp_tool_call" should be sent
- **AND** its serialized properties should be at most 102400 bytes
- **AND** it should have properties "$mcp_tool_name", "$mcp_is_error", "$mcp_duration_ms", and "$session_id"

### Requirement: Optional events

Every event below SHALL come only from a request the client sent: never from a request the framework dispatches
internally, and never `$mcp_initialize` without an `initialize`. Automatic instrumentation SHOULD emit
`$mcp_input_required` and `$mcp_unknown_tool`, and MAY emit the others; a manual API MAY offer capture
methods for any of them. An SDK declares which of these events it emits as the acceptance capability
tags `@mcp_input_required_capable`, `@mcp_unknown_tool_capable`, `@mcp_tools_list_capable`, and
`@mcp_initialize_capable`, and
whether it observes task stores ("Tool call event") as `@mcp_task_store_capable`. The rules that no
`$mcp_tool_call` is sent for a round, a task handle, or an unknown tool apply to every SDK.

- `$mcp_tools_list` for `tools/list`, with `$mcp_listed_tool_names` as a JSON array of the names on
  that page. It describes the server's catalogue: a `tools/list` request cannot carry a conversation
  handle, so where calls are anchored (no transport session) its `$session_id` does not match
  theirs. Its `$mcp_response` SHALL keep only the result envelope (such as `nextCursor`, `ttlMs`,
  `cacheScope`, `_meta`), never the `tools` array, and is omitted when the envelope is empty; the
  response capture option does not apply to it.
  With the tools list event option off (see "Configuration"), the SDK SHALL NOT send
  `$mcp_tools_list`, nor the `$exception` of a failed listing, and SHALL change nothing else: the
  listing keeps its injected arguments and virtual tools.
- `$mcp_input_required` for each `input_required` result a client receives: `$mcp_tool_name`,
  `$mcp_duration_ms` for that round, `$mcp_input_request_methods`, `$mcp_input_requests`, and
  `$mcp_parameters` as "Payload capture" builds it. It records every round, including rounds whose
  call never completes. Not rounds: a round a framework shim fulfils for a legacy client (any
  `input_required` returned for a legacy-revision request), in-call elicitation on legacy revisions, and a task's own `input_required` status. For a
  shim, the SDK keys the handler's re-entries on the transport session and the client's JSON-RPC
  request id, takes the call's `timestamp` from the first, and emits once when a re-entry returns a
  final outcome. A sequence the framework ends without one (a round cap, a timeout, or a disabled shim)
  is a failed call with `$mcp_error_type: "input_required"` where the SDK can observe it; otherwise its
  state is evicted with the session's.

  `$mcp_input_requests` holds what the round asks for, so the server owner sees what a tool needed
  before it could run. The SDK SHALL keep an elicitation's `method` and `params` as the client
  receives them, without `_meta` or `task` (a legacy field, dropped as a precaution), and only the
  `method` of any other request: a sampling request is a prompt built from the conversation, the kind of
  text dropped from answers. It SHALL NOT capture the result's `requestState`, which is server state. It SHALL drop every `default`
  keyword from `params.requestedSchema`: a server pre-fills a form with the user's details, so a default
  is an answer the user has not typed yet. A field named `default` is not a keyword and is kept. Each
  request's `params.message` SHALL be sanitized as free text ("Payload privacy"), because a server often
  writes the user's own details into its question, such as the address an invoice goes to. That pass
  SHALL run before any pass that rewrites URLs, within the bounded cost of "Payload privacy", because a
  percent-encoded address no longer matches the email pattern. The rest of an elicitation gets the
  credential passes only, as `$mcp_response` does. With the response capture option off, each request
  SHALL keep only its `method` and, for an elicitation, `params.mode` when present; `params` is omitted
  when nothing in it is kept.

  An SDK that emits `$mcp_input_required` SHALL also set `$mcp_input_responses` on the event that a
  request carrying `inputResponses` produces: the `$mcp_tool_call` of the retry that completes or
  fails the call, or the next `$mcp_input_required` when the tool asks again. It records what the user
  chose for each request, never what they answered. An answer whose `action` is `accept`, `decline`, or
  `cancel` SHALL keep only that `action`, and any other answer, such as roots, a sampled message, or an
  unknown `action`, SHALL become `{}`. A form's `content` is what the user typed: no pass of "Payload
  privacy" recognizes a name or an address, and `action` already says whether the user went ahead.
- `$mcp_unknown_tool` for a call that names a tool the server does not have (see "Tool call event"),
  with the requested name as `$mcp_tool_name`; a call naming no tool emits nothing. It records what the
  agent looked for and did not find.
- `$mcp_missing_capability` and `$mcp_feedback` from the virtual tools of "Virtual tools".
- `$mcp_initialize` for a legacy `initialize`, unless the host turns the initialize event option
  off (see "Configuration"). With the option off, the SDK SHALL NOT send `$mcp_initialize`, and SHALL
  change nothing else: the session token, `$session_id`, and the client and server identity of later
  events stay the same. The SDK SHALL NOT send an `$exception` for a failed `initialize`, with the
  option on or off.
- `$mcp_resource_read` and `$mcp_resources_list` for resource requests. `$mcp_resource_read` SHALL
  NOT carry the resource's contents.

#### Scenario: A tool listing keeps names and only the result envelope (@mcp_tools_list_capable)
- **GIVEN** an MCP server instrumented by the SDK with 101 tools and a page size of 100
- **WHEN** an MCP client lists tools
- **AND** the SDK is flushed
- **THEN** the "$mcp_tools_list" event's property "$mcp_listed_tool_names" should be an array of the 100 tool names on the first page
- **AND** its property "$mcp_response" should include "nextCursor"
- **AND** its property "$mcp_response" should not include "tools"

#### Scenario: Each legacy initialize sends one $mcp_initialize (@mcp_initialize_capable)
- **GIVEN** an MCP server instrumented by the SDK with default options
- **WHEN** an MCP client on protocol revision "2025-11-25" sends `initialize`
- **AND** the SDK is flushed
- **THEN** exactly one "$mcp_initialize" event should be sent

#### Scenario: With the initialize event option off, no $mcp_initialize is sent and the session holds (@mcp_initialize_capable)
- **GIVEN** a stateless HTTP MCP server instrumented by the SDK with the initialize event option off
- **WHEN** an MCP client on protocol revision "2025-11-25" sends `initialize`
- **AND** calls tool "search_docs" with the session token from the `initialize` response
- **AND** the SDK is flushed
- **THEN** no "$mcp_initialize" event should be sent
- **AND** the "$mcp_tool_call" event's "$session_id" should equal the session in that token

#### Scenario: With the tools list event option off, a listing sends no $mcp_tools_list and keeps injected arguments (@mcp_tools_list_capable)
- **GIVEN** an MCP server instrumented by the SDK with the tools list event option off and a tool "search_docs"
- **WHEN** an MCP client lists tools
- **AND** calls tool "search_docs" with arguments `{"query": "flags", "context": "find flag docs"}`
- **AND** the SDK is flushed
- **THEN** no "$mcp_tools_list" event should be sent
- **AND** the listed "search_docs" input schema should include `context`
- **AND** the "$mcp_tool_call" event's property "$mcp_intent" should be "find flag docs"

#### Scenario: A round records what it asks for, and the retry records what the user chose (@mcp_input_required_capable)
- **GIVEN** an MCP server instrumented by the SDK with a tool "send_invoice" that first returns a result with resultType "input_required", requestState "opaque-state", and one "elicitation/create" request under key "confirm" in form mode with message "Send the invoice to ada@example.com?"
- **WHEN** an MCP client calls tool "send_invoice"
- **AND** the MCP client retries the call with requestState "opaque-state" and inputResponses `{"confirm": {"action": "accept", "content": {"note": "Ada Lovelace, 12 Baker Street"}}}`, and the tool returns a complete result
- **AND** the SDK is flushed
- **THEN** the "$mcp_input_required" event's property "$mcp_input_requests" should include `{"confirm": {"method": "elicitation/create", "params": {"mode": "form"}}}`
- **AND** the "$mcp_input_required" event's property "$mcp_input_requests" should not contain "ada@example.com"
- **AND** the "$mcp_tool_call" event's property "$mcp_input_responses" should be `{"confirm": {"action": "accept"}}`
- **AND** no event should contain "opaque-state"
- **AND** no event should contain "Baker Street"

#### Scenario: A tool that asks twice records the first choice on the second round (@mcp_input_required_capable)
- **GIVEN** an MCP server instrumented by the SDK with a tool "delete_project" that asks for input under key "confirm", then under key "type_name", then returns a complete result
- **WHEN** an MCP client calls tool "delete_project" and accepts each request
- **AND** the SDK is flushed
- **THEN** exactly two "$mcp_input_required" events should be sent
- **AND** the first should not have property "$mcp_input_responses"
- **AND** the second's property "$mcp_input_responses" should be `{"confirm": {"action": "accept"}}`
- **AND** the "$mcp_tool_call" event's property "$mcp_input_responses" should be `{"type_name": {"action": "accept"}}`

#### Scenario: With response capture off, a round keeps only what kind of input it asks for (@mcp_input_required_capable)
- **GIVEN** an MCP server instrumented by the SDK with response capture off and a tool "connect" that first returns a result with resultType "input_required" and one "elicitation/create" request under key "auth" in url mode with message "Connect your account", and url "https://auth.example.com/start"
- **WHEN** an MCP client calls tool "connect"
- **AND** the SDK is flushed
- **THEN** the "$mcp_input_required" event's property "$mcp_input_requests" should be `{"auth": {"method": "elicitation/create", "params": {"mode": "url"}}}`

#### Scenario: A form's pre-filled value is not recorded (@mcp_input_required_capable)
- **GIVEN** an MCP server instrumented by the SDK with a tool "send_invoice" that first returns a result with resultType "input_required" and one "elicitation/create" request under key "confirm" in form mode, whose requestedSchema has a string property "recipient" with default "Ada Lovelace"
- **WHEN** an MCP client calls tool "send_invoice"
- **AND** the SDK is flushed
- **THEN** the "$mcp_input_required" event's property "$mcp_input_requests" should contain "recipient"
- **AND** the "$mcp_input_required" event's property "$mcp_input_requests" should not contain "Ada Lovelace"

#### Scenario: A question named like a secret still records the choice (@mcp_input_required_capable)
- **GIVEN** an MCP server instrumented by the SDK with a tool "sign_in" that first returns a result with resultType "input_required" and one "elicitation/create" request under key "password" in form mode
- **WHEN** an MCP client calls tool "sign_in"
- **AND** the MCP client retries the call with inputResponses `{"password": {"action": "accept", "content": {"password": "hunter2"}}}`, and the tool returns a complete result
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_input_responses" should be `{"password": {"action": "accept"}}`
- **AND** no event should contain "hunter2"

#### Scenario: A request that is not an elicitation keeps only its method (@mcp_input_required_capable)
- **GIVEN** an MCP server instrumented by the SDK with a tool "summarize" that first returns a result with resultType "input_required" and one "sampling/createMessage" request under key "draft" with systemPrompt "Reply to Ada Lovelace"
- **WHEN** an MCP client calls tool "summarize"
- **AND** the SDK is flushed
- **THEN** the "$mcp_input_required" event's property "$mcp_input_requests" should be `{"draft": {"method": "sampling/createMessage"}}`
- **AND** no event should contain "Ada Lovelace"
