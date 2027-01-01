# MCP Analytics Specification

## Purpose

MCP analytics gives the owner of an MCP server what they need to make it succeed with the agents that
use it: which tools agents call, why, what the tools return, how long each call takes, and how it
fails, including the successful calls that return the wrong thing. An add-on package wraps a server in
one call and sends these as `$mcp_*` events through the host SDK's `capture`. It covers data collection
only: what each SDK sends and what it means. The required properties and their types are fixed, so
events from every SDK mean the same thing. Where this spec leaves a choice open, choose what helps the
server owner find out why their server does or does not serve agents well.

It covers MCP revisions up to 2026-07-28, legacy stateful connections and stateless HTTP requests
alike. It does not cover LLM analytics (tokens, cost, prompts), which belong to `$ai_*` events.

## Applicability

`server`. An add-on package rather than a core client method.

| SDK | Package |
|-----|---------|
| posthog-js | `@posthog/mcp` |
| posthog-python | `posthog.mcp` (inside `posthog`) |
| posthog-go | `posthogmcp` (manual API), `posthogmcpsdk` (go-sdk adapter), `posthogmcpgo` (mcp-go adapter) |
| posthog-rs | `posthog::mcp` (inside `posthog`, feature `mcp`, rmcp adapter) |
| posthog-ruby | `PostHog::MCP` (inside `posthog-ruby`, `mcp` gem adapter) |

## Public signatures

Every SDK offers automatic instrumentation that wraps a server in one call, following platform idiom
(such as `instrument(server, client)` or `posthogmcpsdk.Instrument(server, posthogmcp.New(client))`),
and the manual API of "Manual capture" for servers it cannot wrap. What each SDK ships today is
documented in its README.

## Terminology

- **Legacy**: MCP revisions up to 2025-11-25, with an `initialize` handshake and, on Streamable HTTP,
  an optional `Mcp-Session-Id`.
- **Stateless HTTP request**: an HTTP request that carries no session id: every 2026-07-28 HTTP
  request, and a legacy one without `Mcp-Session-Id`. It carries its protocol version in `_meta` or the
  `MCP-Protocol-Version` header (a legacy `initialize` carries it in its params) and, on 2026-07-28,
  usually its client info in `_meta`.
- **Transport session**: what the transport already uses to keep one client's requests together. There
  are two kinds, and only these:
  - an id carried on every request: a legacy `Mcp-Session-Id`, an HTTP+SSE session, a framework session
    id that stays the same across a client's requests, or a replayed PostHog session token;
  - a one-client connection, which needs no id because it can only ever carry one client. On stdio the
    client launches the server as a child process and talks to it over stdin and stdout, so each
    process serves exactly one client. An in-memory connection (client and server wired together in
    one program) and a WebSocket work the same way.

  Credentials, cookies, and client addresses are never transport sessions. A long-lived HTTP server
  without session ids has none: one process there serves every client.
- **Client conversation id**: a value an MCP client sends in a tool call's `_meta` to name the
  conversation, under its row's key in the table of "Client conversation ids", from a request that
  row recognizes.
- **Conversation handle**: a UUIDv7 the SDK returns to the agent and the agent echoes as the
  `conversation_id` argument, the only grouping the SDK itself can give a stateless HTTP request.
- **Final outcome**: the result or error that ends a tool call, as opposed to an `input_required`
  round or a task handle.

## Configuration

Every option of a feature the SDK implements is configurable; names follow platform convention. This
table is the one place defaults are stated.

| Option | Default | Effect |
|--------|---------|--------|
| context (intent) | on | Injects the `context` argument and captures `$mcp_intent`; description configurable |
| model capture | on | Reads the model from request metadata, or injects an `llm_model` argument for the agent to self-report |
| intent fallback | none | Server callback that supplies intent when the agent does not (`$mcp_intent_source: "inferred"`) |
| conversation anchoring | on | Injects `conversation_id`, mints handles, and derives `$session_id` from them (see "Conversation anchoring") |
| identify | none | Resolves `distinct_id`, `$set`, and `$groups` per request |
| session resolver | none | Server callback that returns each request's session, ahead of every other source (see "Session identity") |
| exception autocapture | on | Emits `$exception` next to failed calls |
| error classifier | none | Server callback that, for a failed tool call, returns an explicit error type, whether the failure is expected, both, or nothing |
| initialize event | on | Sends `$mcp_initialize` for each legacy `initialize` (see "Optional events") |
| tools list event | on | Sends `$mcp_tools_list` for each `tools/list` (see "Optional events") |
| parameter capture | on | Sends `$mcp_parameters` |
| response capture | on | Sends `$mcp_response` on `$mcp_tool_call`, including successful calls, where a wrong or empty result is the failure no error flag shows, and the content of `$mcp_input_requests` (see "Optional events"). `$mcp_response_bytes` is sent either way, rounded up to 1,024 bytes when this is off (see "Response size") |
| error message capture | on | Sends a failed call's text as `$mcp_error_message` and the `$exception` value (see "Failure capture") |
| before-send hook | none | Modifies or drops each MCP event before capture |
| event properties | none | Server callback given the request; properties for every MCP event of that request (see "Host properties") |
| result properties | none | Server callback given the tool name, the request, and the result; properties for that `$mcp_tool_call` (see "Host properties") |
| event options | none | Capture v1: event options for each request's events, from a callback given the request (see "Event options") |
| missing-capability tool | off | Adds a virtual tool that emits `$mcp_missing_capability` (see "Virtual tools") |
| feedback tool | off | Adds a virtual tool that emits `$mcp_feedback`; the host may declare extra report arguments and a handler for reports (see "Virtual tools") |
| server build | none | Sends `$mcp_server_build` |
| input key recording | declared names only | Which argument names `$mcp_input_keys` records |
| input aliases | none | Per tool, the other names the server accepts for an argument, for `$mcp_input_keys` and `$mcp_input_aliases_used` |

## Property reference

Every property this spec constrains, with its type and limit; SDKs MAY send other `$mcp_*` properties.
Requirements say when each is set; this table is the one place types and limits are stated. "Known"
means set whenever the SDK can determine the value. Events: "call" is `$mcp_tool_call`, "report" is
`$mcp_missing_capability` and `$mcp_feedback`.

| Property | Events | Type and limit | Presence |
|----------|--------|----------------|----------|
| `$mcp_tool_name` | call, `$exception`, `$mcp_input_required`, `$mcp_task_created`, `$mcp_unknown_tool` | non-empty string, at most 256 characters; sanitized as free text unless it is known to be a registered tool's name | required |
| `$mcp_is_error` | call | JSON boolean | required |
| `$mcp_is_task` | call | JSON boolean (`true`) | when the call ran as a task |
| `$mcp_duration_ms` | call, `$mcp_input_required`, `$mcp_task_created` | JSON number, milliseconds | required |
| `$mcp_source` | call | `"posthog_mcp_analytics"` | required |
| `$mcp_interface` | all, `$exception` | `"mcp"` for an MCP server; `"webmcp"` is reserved for in-page browser tools | required |
| `$session_id` | all | non-empty string | required |
| `$mcp_resource_name` | call, report | string, the tool name (on a report, the virtual tool's), at most 256 characters | should |
| `$mcp_tool_description`, `$mcp_tool_category` | call | string, at most 2,048 characters | known |
| `$mcp_llm_model` | call, report, `$mcp_task_created` | string, at most 256 characters | known |
| `$mcp_llm_model_source` | call, report, `$mcp_task_created` | `"client_metadata"` or `"self_reported"` | with `$mcp_llm_model` |
| `$mcp_intent` | call, report, `$mcp_task_created` | non-empty string, at most 2,048 characters | known |
| `$mcp_intent_source` | call, report, `$mcp_task_created` | `"context_parameter"`, `"inferred"`, or `"client_metadata"` | with `$mcp_intent` |
| `$mcp_conversation_id` | call, report, `$exception`, `$mcp_input_required`, `$mcp_task_created`, `$mcp_unknown_tool` | lowercase UUIDv7 | known, except on a call with a client conversation id |
| `$mcp_session_source` | all | `"host"`, `"client_metadata"`, `"conversation"`, `"transport"`, or `"generated"` | should, from automatic instrumentation |
| `$mcp_error_type` | failed call | string, low cardinality, at most 256 characters | failed calls |
| `$mcp_error_message` | failed call | string, at most 2,048 characters | failed calls |
| `$mcp_error_status` | failed call | JSON number, an integer HTTP status code from 100 to 599 | may |
| `$mcp_error_expected` | failed call | JSON boolean | when the error classifier or the manual API's caller says |
| `$mcp_server_build` | all | string, 1 to 256 characters, an immutable build id (a commit SHA or image digest); rejected at configuration when out of range, never truncated or shrunk | may |
| `$mcp_input_keys` | call | array of at most 20 entries: recorded top-level argument names, declared ones (the schema's and accepted aliases) sorted, then others sorted, then one `"[redacted]"` entry if room remains and a name was not recorded or exceeded 64 characters; injected names the tool does not declare are excluded | may |
| `$mcp_input_aliases_used` | call | array of at most 20 sorted `"<alias>:<canonical>"` strings, each name at most 64 characters, one for each argument the agent sent only under an alias, naming the first alias present in the server's order | may |
| `$mcp_feedback_<name>` | `$mcp_feedback` | a host-declared report argument's value: a string sanitized as free text, at most 2,048 characters; a number or boolean as is; other JSON as JSON text, sanitized as free text, within that limit; a value that does not match the declared type or enum is not sent | per field |
| `$mcp_parameters`, `$mcp_response` | call, listings; `$mcp_parameters` also on `$mcp_input_required` and `$mcp_task_created` | JSON; string values at most 32,768 characters, keys at most 256, arrays and objects at most 100 entries, nesting at most 10 levels | per Configuration |
| `$mcp_response_bytes` | call | JSON number, a non-negative integer: the UTF-8 bytes of the result's `content` and `structuredContent`, rounded up to a multiple of 1,024 with response capture off (see "Response size") | known |
| `$mcp_session_id` | any | equal to `$session_id` | may |
| `$mcp_client_name`, `$mcp_client_version`, `$mcp_protocol_version`, `$mcp_server_name`, `$mcp_server_version`, `$mcp_client_user_agent`, `$mcp_vendor_client` | all | string, at most 256 characters | known |
| `$mcp_client_capabilities` | all | JSON array of at most 32 strings, each at most 128 Unicode code points (a longer one is left out), sorted by Unicode code point; `[]` when the request declared none | when the request's `_meta` declares capabilities |
| `$mcp_listed_tool_names` | `$mcp_tools_list` | JSON array of strings | required on that event |
| `$mcp_input_request_methods` | `$mcp_input_required` | JSON array of the `method` of each `inputRequests` value, sorted by key, duplicates kept, at most 100 entries; `[]` when the round has only `requestState` | required on that event |
| `$mcp_input_requests` | `$mcp_input_required` | JSON object: the round's `inputRequests` under their keys, sorted by key, at most 100 entries; an elicitation without `_meta`, `params.task`, or the `default` keywords of `params.requestedSchema`, and only the `method` of any other request; keys and each `method` at most 256 characters; each `params.message` sanitized as free text, at most 2,048 characters; other limits as `$mcp_parameters`; `{}` when the round has only `requestState` | required on that event |
| `$mcp_input_responses` | call, `$mcp_input_required` | JSON object: one entry per key of the request's `inputResponses`, sorted by key, at most 100 entries, keys at most 256 characters; `{"action": <action>}` for an answer whose `action` is `accept`, `decline`, or `cancel`, otherwise `{}` | when the request carries `inputResponses` |
| `$mcp_feedback_summary`, `_details`, `_friction_points`, `_suggested_improvement` | `$mcp_feedback` | string, sanitized as free text, at most 2,048 characters | per field |
| `$mcp_feedback_type` | `$mcp_feedback` | `"missing_capability"`, `"issue"`, `"praise"`, or `"other"` (an unknown value becomes `"other"`) | required on that event |
| `$mcp_feedback_sentiment` | `$mcp_feedback` | `"positive"`, `"neutral"`, `"negative"`, or `"mixed"` | per field |
| `$mcp_feedback_task_completed` | `$mcp_feedback` | JSON boolean | per field |
| `$mcp_feedback_tool` | `$mcp_feedback` | string, sanitized as free text, at most 256 characters | per field |

Length limits count characters, keep the start of the string, include any truncation marker, and apply
before the byte bound of "Event size bounds".

## Requirements

### Requirement: Observer-only instrumentation

An SDK SHALL let a server be instrumented with one call taking the MCP server and a configured PostHog
client. Instrumentation SHALL NOT change what the server returns, apart from the injected arguments of
"Arguments the SDK injects", the conversation handle of "Conversation anchoring", the session token of
"Session identity", and the virtual tools of "Virtual tools". A failure inside instrumentation (an exception, a panic, a
serialization error, an unreachable PostHog endpoint) SHALL NOT change the response or reach the tool
handler or the MCP client.

Instrumentation SHALL NOT add avoidable latency to the response: sanitizing, truncating, and
serializing an event SHOULD happen after the response is handed to the transport, and sending SHALL use
the host SDK's asynchronous capture. State kept per session (identity, advertised schemas, pending
tasks) SHALL be bounded by count, for example a least-recently-used cache, so a long-lived server with
many conversations does not grow without limit. On a server that lives for a single request, the SDK
SHALL let the host flush without delaying the response (for example through the platform's wait-until
hook).

Flushing means every event captured so far is sent, including events still being sanitized or passed
through the before-send hook when the host asks:

- Automatic instrumentation SHALL give the host a `flush()`, following platform idiom: on the handle
  it returns, or on the analytics object the host passes in where it returns none. It SHALL wait until
  every capture started before the call has been handed to the PostHog client or dropped, then flush
  the PostHog client. Captures that start while it waits belong to the next call, so steady traffic on
  a shared server cannot hold it open. `flush()` SHALL NOT raise or reject: a failed client flush is
  logged. Without a working client it completes at once.
- Where the SDK's PostHog client is itself the MCP wrapper (such as posthog-js's `PostHogMCP`), that
  client's flush and shutdown SHALL first wait for its pending MCP captures the same way.
- Flushing SHOULD be bounded by a deadline where the language makes that natural (a timeout argument,
  a context, a cancellable future). Elsewhere the platform's wait-until limit bounds it.

An SDK whose capture is synchronous already has nothing pending, so flushing the client satisfies the
wait. In scenarios, "the SDK is flushed" means this flush.

#### Scenario: A tool result reaches the client unchanged
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring disabled and a tool "search_docs" that returns the text "Found 3 results"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags"}`
- **THEN** the client should receive a result whose content is exactly one text block "Found 3 results"
- **AND** the result should not be marked as an error

#### Scenario: Instrumentation's flush right after a call sends that call
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags"}`
- **AND** the host calls instrumentation's `flush()` as soon as the client receives the result
- **THEN** by the time `flush()` completes, exactly one event named "$mcp_tool_call" should be sent
- **AND** its property "$mcp_tool_name" should be the string "search_docs"

#### Scenario: A client wrapper's shutdown right after a call sends that call
- **GIVEN** an SDK client that is itself the MCP wrapper
- **WHEN** the host records a call to tool "search_docs" through it
- **AND** the host shuts the client down right after
- **THEN** by the time shutdown completes, exactly one event named "$mcp_tool_call" should be sent
- **AND** its property "$mcp_tool_name" should be the string "search_docs"

### Requirement: Tool call event

The SDK SHALL emit exactly one `$mcp_tool_call` per tool call that reaches a final outcome: a complete
result (`resultType` `"complete"` or absent), a result with `isError: true`, or an exception from the
handler (in Go, a returned error or a panic). These are not final outcomes and SHALL NOT emit:

- an `input_required` result a client receives. The SDK SHOULD emit `$mcp_input_required` ("Optional
  events") instead; the retry that completes the call emits the `$mcp_tool_call`, and its request is
  the one `timestamp` and `$mcp_duration_ms` describe.
- a task handle (`resultType: "task"`, or a 2025-11-25 `CreateTaskResult`), which is never reported as
  a successful call. Because a task handle carries no `content` block, any conversation handle minted
  for that request is undelivered and SHALL be dropped. The SDK SHOULD emit `$mcp_task_created`
  ("Optional events") for the task handle. Where the SDK can observe the task's terminal status being
  recorded (for example by wrapping the framework's task store) and still holds every property the
  call's `$mcp_tool_call` would have carried, computed when the call arrived, and a monotonic start
  time, it SHOULD emit the `$mcp_tool_call` once with `$mcp_is_task: true` and `$mcp_duration_ms`
  running from that timestamp to the terminal status, after the store accepts the terminal status:
  `completed` takes the task's result, `failed` is a failed call with the task's error message, and
  `cancelled` is a failed call with `$mcp_error_type: "cancelled"`. The SDK keeps that context in its
  own memory, never in the task a client can read. Otherwise it SHALL NOT emit `$mcp_tool_call` for
  the task. Task polling, status, and cancellation requests (`tasks/get`, `tasks/list`,
  `tasks/result`, `tasks/update`, and `tasks/cancel`) SHALL NOT emit `$mcp_tool_call` or per-poll
  events.
- a call naming a tool the server has not registered, whether the framework or the server's own
  dispatcher rejects it. Its name is whatever the agent sent, not one of the server's tools, so it is
  not a tool call; the SDK SHOULD emit `$mcp_unknown_tool` instead. A registered tool that is disabled
  is a failed call, and an SDK that cannot tell whether the tool exists (a low-level server with no
  registry it can read) records a failed call. Invalid arguments for a tool that exists are a failed
  call; the SDK SHOULD label it `$mcp_error_type: "validation"` where it can tell, for example when it
  validates arguments itself or recognizes the framework's validation error.

Every property SHALL have the type and limit in "Property reference". Every `$mcp_tool_call` SHALL
carry the properties that table marks required, and `timestamp`. Without any one of them a call cannot
be counted, attributed to its tool, timed, or placed in order within its session. `timestamp` is when
the request started, not when the event was sent. `$mcp_duration_ms` runs from `timestamp` to the final
outcome, measured with a monotonic clock where the SDK times the call itself, so it is never negative;
a duration computed from times a caller supplies is clamped to 0.

When known, it SHALL also carry `$mcp_tool_description` and `$mcp_tool_category` (a PostHog-defined
`category` key in the tool's `_meta`), read from the server's registered tools rather than only from an
earlier listing, and `$mcp_llm_model` with `$mcp_llm_model_source` (see "Arguments the SDK injects").
The SDK SHOULD also set
`$mcp_resource_name` to the tool name. The SDK SHALL NOT emit `$mcp_session_id` unless it equals
`$session_id`, because two session properties with different values would place one call in two
conversations.

#### Scenario: A successful call produces one event with the required properties
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs"
- **WHEN** an MCP client calls tool "search_docs" with arguments `{"query": "flags"}`
- **AND** the SDK is flushed
- **THEN** exactly one event named "$mcp_tool_call" should be sent
- **AND** its property "$mcp_tool_name" should be the string "search_docs"
- **AND** its property "$mcp_is_error" should be the boolean false
- **AND** its property "$mcp_duration_ms" should be a number greater than or equal to 0
- **AND** its property "$mcp_source" should be the string "posthog_mcp_analytics"
- **AND** its property "$session_id" should be a non-empty string

#### Scenario: A result that asks for more input is not counted until the call completes
- **GIVEN** an MCP server instrumented by the SDK with a tool "deploy" that first returns a result with resultType "input_required"
- **WHEN** an MCP client calls tool "deploy"
- **AND** the SDK is flushed
- **THEN** no event named "$mcp_tool_call" should be sent
- **WHEN** the MCP client retries the call with the requested input and the tool returns a complete result
- **AND** the SDK is flushed
- **THEN** exactly one event named "$mcp_tool_call" should be sent

#### Scenario: A task handle is never counted as a successful call
- **GIVEN** an MCP server instrumented by the SDK with a tool "export_report" that returns a result with resultType "task"
- **WHEN** an MCP client calls tool "export_report" with arguments `{}`
- **AND** the SDK is flushed
- **THEN** no event named "$mcp_tool_call" should be sent

#### Scenario: A call to a tool the server never registered is not counted
- **GIVEN** an MCP server instrumented by the SDK with a tool "search_docs", whose tool registry the SDK can read
- **WHEN** an MCP client calls tool "no_such_tool" with arguments `{}`
- **AND** the SDK is flushed
- **THEN** no event named "$mcp_tool_call" should be sent

### Requirement: Failure capture

A failed call (an `isError` result or a thrown error) SHALL set `$mcp_is_error: true` and:

- `$mcp_error_type`: a low-cardinality label, never containing the message. An explicit type wins: one
  the caller passes to the manual API, one the error classifier returns, or one the SDK assigns (such as
  `validation` for a framework validation error it recognizes), in that order; explicit types SHOULD
  come from the shared vocabulary `validation`, `permission`, `missing_context`, `not_found`, `timeout`,
  `rate_limited`, `api_4xx`, `api_5xx`, `cancelled`, `input_required`, and `internal`, so failures group
  the same way across servers. An empty or blank type from any source is no type, so the next source
  applies, and an explicit type is sanitized as free text per "Payload privacy" like any other captured
  string. Otherwise it is the thrown error's own type name (in JavaScript, its `name` unless that is the
  generic `"Error"`, then its constructor's name), looking past wrappers the SDK, standard library, or
  MCP framework add; otherwise `"Error"`, which is also the type of an `isError` result without an
  explicit type.
- `$mcp_error_message`: the thrown message or the text of the tool's own `isError` content (never
  the SDK's appended handle), sanitized per "Payload privacy".

With the error message capture option off (see "Configuration"), `$mcp_error_message` and the
`$exception` value SHALL be `Tool <name> returned an error`, with the call's `$mcp_tool_name`, and the
SDK SHALL NOT send any part of the thrown message or the `isError` content in them. Tool errors often
repeat their arguments, and "Payload privacy" redacts only credentials from them, not
personal data, resource names, identifiers, or configuration values, so this is how a host that turns
parameter and response capture off keeps argument values out of failures too.
`$mcp_is_error`, `$mcp_error_type`, `$mcp_error_expected`, the exception's type, and whether
`$exception` is sent stay the same. `$mcp_response` stays under the response capture option, including the content of an `isError`
result, so a host that wants no failure text turns both off.

The SDK MAY set `$mcp_error_status` to the HTTP status behind a failed call. An SDK that derives it
from a thrown error SHALL derive it this way, so the same failure groups the same in every language:

- Walk the cause chain from the thrown error inward, visiting each error once and at most 50 errors:
  in Python `__cause__`, else `__context__` unless `__suppress_context__` is set (the chain a
  traceback prints); in JavaScript `cause`; elsewhere the platform's standard unwrapping.
- On each error read `status_code`, `statusCode`, and `status`, in that order, first on the error and
  then on its `response`. The first value that is an integer from 100 to 599 is the status; a boolean
  or a numeric string is not one.
- The first error in the chain that yields a status wins, so a status the tool raised itself beats
  one from the error it wrapped. Without one the property is absent, and an `isError` result with no
  thrown error has none. A value the caller sets explicitly wins over a derived one.

A failure can be expected: an outcome the server returns by design for the agent to act on, such as a
rate limit, a record that does not exist, or arguments the agent must fix. Only the server knows which
failures are expected, so automatic instrumentation SHALL offer the error classifier option (see
"Configuration"): a server callback that receives one value holding the tool name, the `$mcp_error_type`
and `$mcp_error_message` the call would carry without a classifier, and the failure itself when the SDK
holds it. The failure is the tool's own thrown error, looking past the same wrappers as
`$mcp_error_type`, else the `isError` result as the tool produced it, before the SDK appends a
conversation handle. The classifier may return an explicit error type, whether the failure is expected,
both, or nothing. The SDK SHALL call it exactly once for each failed call that ends in a thrown error or
an `isError` result, and for nothing else: never for a failed or cancelled task or an `input_required`
sequence the framework ends, whose types "Tool call event" and "Optional events" fix. The manual API
never calls it: its caller holds the failure and passes the type and the expected flag itself. When the
classifier or the manual API's caller says whether the failure is expected, the SDK SHALL set
`$mcp_error_expected` to that JSON boolean; otherwise it SHALL NOT set it. An expected failure is still
a failed call: it keeps `$mcp_is_error: true` and every other rule of this requirement. A classifier
that fails or returns nothing leaves the call as it would be without one, and SHALL NOT change the
response.

When the SDK emits `$exception`, the event SHALL follow the `exception-event-metadata` capability, with
`$exception_source: "mcp.tool_call"`, `mechanism.handled: true` (the framework turns the failure into a
response to the client), and `mechanism.synthetic: true` for an `isError` result that carried no thrown
error; the exception's type SHALL be the thrown error's own type (`"Error"` for an `isError` result),
never the explicit label, so error tracking groups by real types; and the event SHALL carry
`$exception_level: "error"` and the call's `$session_id` and `$mcp_tool_name`. Failure analytics SHALL
NOT depend on `$exception`, which can be disabled.

#### Scenario: A thrown error is a failed call and still reaches the client
- **GIVEN** an MCP server instrumented by the SDK with a tool "query" whose handler throws an error of a custom type named "UpstreamTimeout" with message "upstream timed out"
- **WHEN** an MCP client calls tool "query"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_is_error" should be the boolean true
- **AND** its property "$mcp_error_type" should name the "UpstreamTimeout" type (platform spelling, such as "UpstreamTimeout" or "errors.UpstreamTimeout")
- **AND** the client should receive the same failure it would receive without instrumentation

#### Scenario: The error classifier labels an isError result as an expected failure
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring disabled, an error classifier that returns error type "not_found" and expected true, and a tool "get_record" that returns a result with isError true and the text "record not found"
- **WHEN** an MCP client calls tool "get_record"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_is_error" should be the boolean true
- **AND** its property "$mcp_error_type" should be "not_found"
- **AND** its property "$mcp_error_expected" should be the boolean true
- **AND** its property "$mcp_error_message" should be "record not found"
- **AND** the client should receive the same result it would receive without instrumentation

#### Scenario: A failed call without a classification has no expected flag
- **GIVEN** an MCP server instrumented by the SDK with no error classifier and a tool "get_record" that returns a result with isError true and the text "record not found"
- **WHEN** an MCP client calls tool "get_record"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event should not have property "$mcp_error_expected"

#### Scenario: With the error message capture option off, a failure is recorded without its text
- **GIVEN** an MCP server instrumented by the SDK with the error message capture option off and a tool "lookup" whose handler throws an error of a custom type named "NotFound" with message "workspace acme-prod not found"
- **WHEN** an MCP client calls tool "lookup"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_is_error" should be the boolean true
- **AND** its property "$mcp_error_type" should name the "NotFound" type
- **AND** its property "$mcp_error_message" should be the string "Tool lookup returned an error"
- **AND** the "$exception" event's exception value should be "Tool lookup returned an error"
- **AND** no sent event should contain "acme-prod"

#### Scenario: A failed call carries the HTTP status of the error it wraps
- **GIVEN** an MCP server instrumented by the SDK, deriving `$mcp_error_status`, with a tool "fetch_invoice" whose handler throws an error with message "invoice lookup failed" caused by an error whose `response` has status 503
- **WHEN** an MCP client calls tool "fetch_invoice"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_error_status" should be the JSON number 503
- **AND** its property "$mcp_error_message" should be "invoice lookup failed"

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
| Raycast | `gen_ai.conversation.id` | a UUID | the HTTP `User-Agent` starts with `Raycast/` or `RaycastAgents/`, or the client name is `raycast` or `Raycast Agents` | fallback |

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

#### Scenario: Raycast ids set the session
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "Raycast/1.0.0" calls tool "search_docs" with `_meta` {"gen_ai.conversation.id": "5f0c24ec-5a9f-86ae-862f-a79354952bc0"}
- **AND** an MCP client on protocol revision "2026-07-28" with `_meta` clientInfo name "Raycast Agents" calls tool "search_docs" with `_meta` {"gen_ai.conversation.id": "5F0C24EC-5A9F-86AE-862F-A79354952BC0"}
- **THEN** neither result should contain a `conversation_id` text block
- **WHEN** the SDK is flushed
- **THEN** both "$mcp_tool_call" events' "$session_id" should be "ses_cc730e235aa9d258aa9b211b9fba615c"
- **AND** their "$mcp_session_source" should be "client_metadata"

#### Scenario: A Raycast id that is not a UUID falls back to a handle
- **GIVEN** an MCP server instrumented by the SDK with conversation anchoring enabled, on a transport that carries no session
- **WHEN** an MCP client with `User-Agent` "RaycastAgents/1.0.0" calls tool "search_docs" with `_meta` {"gen_ai.conversation.id": "conv-example-0004"}
- **THEN** the result's last content block should be a text block of the form `{"conversation_id":"<uuidv7>"}`
- **WHEN** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's "$session_id" should not be "ses_881d659a466ca5f7ff38c86ae42f638f"
- **AND** its "$mcp_session_source" should be "conversation"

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

### Requirement: Person identity

The event `distinct_id` SHALL be the identity the server resolves for the request, else `$session_id`.
Without a resolved identity every event, `$exception` included, SHALL turn person processing off, so
anonymous calls create no person profiles. On capture v1 the SDK SHALL set the `process_person_profile:
false` event option and SHALL NOT write the legacy `$process_person_profile` property (`capture`,
**Per-event options replace the legacy option properties**); on legacy capture it SHALL set the
`$process_person_profile: false` property. This anonymous default wins over every other source of the
option (see "Event options"); a before-send hook can still change it. An SDK MAY instead let an explicit
`process_person_profile` the caller supplies win over the anonymous default, and SHALL document that it
does; posthog-node's `@posthog/mcp` does. With a resolved identity, the SDK SHALL NOT turn person processing off, and
SHALL send identity properties as `$set` and groups as `$groups` on every event. The SDK SHALL NOT send a
standalone `$identify` event, for any MCP revision or session mode. It would carry no
`$anon_distinct_id`, so ingestion would merge no person, and every event already carries the identity.

#### Scenario: An anonymous call does not create a person
- **GIVEN** an MCP server instrumented by the SDK on capture v1 with no identify option
- **WHEN** an MCP client calls tool "search_docs"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's distinct_id should equal its "$session_id"
- **AND** its event option "process_person_profile" should be the boolean false
- **AND** its property "$process_person_profile" should be absent

#### Scenario: An identified call sends no $identify
- **GIVEN** an MCP server instrumented by the SDK whose identify option resolves distinct id "user-123" with properties {"plan":"pro"}
- **WHEN** an MCP client calls tool "search_docs"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's distinct_id should be "user-123"
- **AND** its property "$set" should equal {"plan":"pro"}
- **AND** no "$identify" event should be sent

### Requirement: Event options

An MCP SDK SHALL name event options apart from its MCP configuration. On capture v1 it SHOULD let the
host set event options (`capture`, **Per-event options replace the legacy option properties**) on MCP
events in two ways: per request, through a callback that receives the request like the event properties
callback, and per call, on its custom-event and manual capture methods. Because the MCP configuration is
also called options, the SDK uses names such as `event_options` in posthog-python and posthog-rs,
`eventOptions` in `@posthog/mcp`, and `EventOptions` with `WithEventOptions` in posthog-go. A method that
is the core client's own capture keeps the core `options` argument. A failed tool call's `$exception`
SHALL carry the options of its `$mcp_tool_call`.

Options merge key by key, each layer winning over the one before it: the request-level callback, then
the per-call value, then the anonymous `process_person_profile: false` of "Person identity" (unless the
SDK lets the caller's value win, as that requirement allows). Event options are the event's own, so
request-context and global options fill only the keys they leave unset. Before-send hooks see the
merged options and can change them. A callback that fails SHALL NOT fail the request; the event is
sent without its options.

#### Scenario: A callback option reaches an anonymous call, which stays personless
- **GIVEN** an MCP server instrumented by the SDK on capture v1 with no identify option
- **AND** an event options callback that returns {"cookieless_mode":true}
- **WHEN** an MCP client calls tool "search_docs"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's event option "cookieless_mode" should be the boolean true
- **AND** its event option "process_person_profile" should be the boolean false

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

### Requirement: Client and server identity

Every MCP event SHALL carry, when known, `$mcp_client_name`, `$mcp_client_version`,
`$mcp_protocol_version` (the revision string, such as `"2026-07-28"`), `$mcp_server_name`, and
`$mcp_server_version`. Per-request sources SHALL win: `_meta` `io.modelcontextprotocol/clientInfo` and
`io.modelcontextprotocol/protocolVersion`, then the `MCP-Protocol-Version` header, then a replayed
session token's `cn`, `cv`, and `pv`. The `initialize` handshake is the fallback only when it is bound
to the request's transport session (a session-scoped instance, or a one-client connection); a handshake
on an instance that serves several clients, or one the framework synthesized without the request's own
`_meta`, does not identify the request's client, which is then unidentified. A handshake the framework
builds from the request's own `_meta` counts as a per-request source. On HTTP the SDK SHALL also set
`$mcp_client_user_agent` from `User-Agent` and `$mcp_vendor_client` from `X-Anthropic-Client`.
`$mcp_vendor_client`, `$mcp_client_user_agent`, and `$mcp_client_name` together identify the calling
client; a request with none of them has an unidentified client.

#### Scenario: A 2026-07-28 request identifies its client from _meta
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client on protocol revision "2026-07-28" calls tool "search_docs" with `_meta` clientInfo name "claude-code" version "2.1.0"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_client_name" should be "claude-code"
- **AND** its property "$mcp_client_version" should be "2.1.0"
- **AND** its property "$mcp_protocol_version" should be the string "2026-07-28"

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

A result step or lower-level tool-call capture method that receives a task handle (`resultType:
"task"` or a 2025-11-25 `CreateTaskResult`) SHALL NOT emit `$mcp_tool_call`. The manual API MAY
offer a method that captures `$mcp_task_created`, and MAY accept an `isTask` flag on a finished call
so a server whose background worker completes a task out-of-band can emit the terminal
`$mcp_tool_call` with `$mcp_is_task: true`.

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

- redact whole every private key block, before the passes below read the string word by word: the text
  from a `-----BEGIN <label>PRIVATE KEY-----` or `-----BEGIN <label>PRIVATE KEY BLOCK-----` header,
  where `<label>` is at most 40 ASCII uppercase letters, digits, and spaces, through the matching
  `-----END` marker, or through the end of the string when no such marker follows it, because
  truncation cuts a long key off before its footer. A block's markers hold spaces and its body crosses
  raw newlines, so no pass below ever sees one whole: the word-level passes split it at its markers and
  the JSON member pass stops at its first line break. Removing the block first also means the text on
  each side of it is judged on its own, so a credential written against a block
  (`sk-live-123-----BEGIN …`) does not hide in a word too long to scan;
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
  even after a trailing `\`. Values that nest objects, and JSON inside a JSON string, are out of scope.
  Key blocks are out of this promise: a block that opens inside one JSON string and closes in a later
  one spans the quotes and brackets between them, and taking it whole takes those with it, so a
  captured string that held such a block MAY stop being valid JSON. No credential stays;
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

#### Scenario: A private key block in a result is redacted whole
- **GIVEN** an MCP server instrumented by the SDK with a tool "get_deploy_key" that returns the text "use this key:\n-----BEGIN RSA PRIVATE KEY-----\nMIIBOgIBAAJBAKj34\nGkxFhD9SFgkq9Pqw\n-----END RSA PRIVATE KEY-----\nthanks"
- **WHEN** an MCP client calls tool "get_deploy_key"
- **AND** the SDK is flushed
- **THEN** the "$mcp_response" should not contain "MIIBOgIBAAJBAKj34"
- **AND** the "$mcp_response" should not contain "BEGIN RSA PRIVATE KEY"
- **AND** the "$mcp_response" should contain "thanks"

#### Scenario: A key block cut off before its footer is redacted to the end of the string
- **GIVEN** an MCP server instrumented by the SDK with a tool "get_deploy_key" that returns the text "-----BEGIN PGP PRIVATE KEY BLOCK-----\nlQOYBGXk2AEBCADR\nhQIzBF4tZgEQAMc1"
- **WHEN** an MCP client calls tool "get_deploy_key"
- **AND** the SDK is flushed
- **THEN** the "$mcp_response" should not contain "lQOYBGXk2AEBCADR"
- **AND** the "$mcp_response" should not contain "hQIzBF4tZgEQAMc1"

#### Scenario: A credential written against a key block is redacted too
- **GIVEN** an MCP server instrumented by the SDK with a tool "rotate_key"
- **WHEN** an MCP client calls tool "rotate_key" with arguments `{"note": "phc_AbCdEfGhIjKlMnOpQrStUvWx-----BEGIN RSA PRIVATE KEY-----\nMIIBOgIBAAJBAKj34\n-----END RSA PRIVATE KEY-----"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should not contain "phc_AbCdEfGhIjKlMnOpQrStUvWx"
- **AND** the "$mcp_parameters" should not contain "MIIBOgIBAAJBAKj34"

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

### Requirement: Library identity

MCP events SHALL be identified by their `$mcp_` event name prefix and `$mcp_source`, and SHALL carry `$lib`
as `posthog-<runtime>-mcp` (such as `posthog-node-mcp`, `posthog-python-mcp`, `posthog-rs-mcp`,
`posthog-go-mcp`) with `$lib_version` the version of the installed package that ships the instrumentation.
The SDK SHOULD label MCP events one by one, as an integration label (`capture`, **Events name their own
library**), so events the host application captures through the same client keep the SDK's own `$lib`. Where
the platform can only label the whole client, the SDK MAY label a dedicated client `posthog-<runtime>-mcp`
and SHALL document that MCP analytics needs a dedicated client. A `$lib` in the call's `properties`, and
`before_send`, win over the label.

#### Scenario: Events name the MCP instrumentation
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client calls tool "search_docs"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_source" should be the string "posthog_mcp_analytics"
- **AND** the "$mcp_tool_call" event's property "$lib" should end with "-mcp"

### Requirement: Interface identity

Every MCP analytics event, and the `$exception` captured next to a failed call, SHALL carry
`$mcp_interface` naming the interface the call arrived through, set before any before-send hook
runs. Server instrumentation, the scope of this spec, SHALL send `"mcp"`. `"webmcp"` is reserved for
in-page browser tools instrumented by a client SDK and SHALL NOT be sent by an MCP server. `$lib`
("Library identity") names the runtime, not the interface, and SHALL NOT be used in its place.

#### Scenario: Server events name the mcp interface
- **GIVEN** an MCP server instrumented by the SDK
- **WHEN** an MCP client calls tool "search_docs"
- **AND** the SDK is flushed
- **THEN** the "$mcp_tool_call" event's property "$mcp_interface" should be "mcp"

#### Scenario: A failed call's exception names the same interface
- **GIVEN** an MCP server instrumented by the SDK with exception autocapture enabled and a tool "search_docs" whose handler throws
- **WHEN** an MCP client calls tool "search_docs"
- **AND** the SDK is flushed
- **THEN** the "$exception" event's property "$mcp_interface" should be "mcp"

### Requirement: Optional events

Every event below SHALL come only from a request the client sent: never from a request the framework dispatches
internally, and never `$mcp_initialize` without an `initialize`. Automatic instrumentation SHOULD emit
`$mcp_input_required`, `$mcp_task_created`, and `$mcp_unknown_tool`, and MAY emit the others; a manual API MAY offer capture
methods for any of them. An SDK declares which of these events it emits as the acceptance capability
tags `@mcp_input_required_capable`, `@mcp_task_created_capable`, `@mcp_unknown_tool_capable`, `@mcp_tools_list_capable`, and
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
- `$mcp_task_created` for each task handle (`resultType: "task"`, or a 2025-11-25 `CreateTaskResult`)
  a client receives: `$mcp_tool_name`, `$mcp_duration_ms` for the creation request, and
  `$mcp_parameters` as "Payload capture" builds it. It SHALL NOT capture `taskId`, which is server
  state that may embed internal identifiers.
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

#### Scenario: A task handle emits $mcp_task_created without its taskId (@mcp_task_created_capable)
- **GIVEN** an MCP server instrumented by the SDK with a tool "export_report" that returns a result with resultType "task" and taskId "proj-42:secret-task-1"
- **WHEN** an MCP client calls tool "export_report" with arguments `{"format": "csv"}`
- **AND** the SDK is flushed
- **THEN** no event named "$mcp_tool_call" should be sent
- **AND** exactly one event named "$mcp_task_created" should be sent
- **AND** its property "$mcp_tool_name" should be "export_report"
- **AND** its property "$mcp_duration_ms" should be a number greater than or equal to 0
- **AND** no sent event should contain "proj-42:secret-task-1"

#### Scenario: A completed task emits $mcp_tool_call with $mcp_is_task true (@mcp_task_store_capable)
- **GIVEN** an MCP server instrumented by the SDK with a tool "export_report" that returns a task and completes it later
- **WHEN** an MCP client calls tool "export_report" with arguments `{}`
- **AND** the task reaches status "completed"
- **AND** the SDK is flushed
- **THEN** exactly one event named "$mcp_tool_call" should be sent
- **AND** its property "$mcp_is_error" should be the boolean false
- **AND** its property "$mcp_is_task" should be the boolean true

### Requirement: Virtual tools

The SDK SHALL NOT advertise a virtual tool, a tool it adds itself, when the server already registers a
tool of that name. There are two (names configurable): `get_more_tools`, whose call emits
`$mcp_missing_capability`, and `send_feedback`, whose call emits `$mcp_feedback`; both events are
optional events (see "Optional events"). `get_more_tools` declares a required `context`
argument, the agent's report, which becomes `$mcp_intent`. `send_feedback` declares `feedback_type`
and `summary` (required), and `details`, `friction_points`, `suggested_improvement`, `tool_name`,
`sentiment`, and `task_completed`; they become the `$mcp_feedback_*` properties of "Property
reference" (`tool_name` as `$mcp_feedback_tool`), and the non-empty of `summary` and `details`,
joined by a blank line (`"\n\n"`), become `$mcp_intent`. Both use `$mcp_intent_source:
"context_parameter"`. Neither event carries `$mcp_parameters`, because the report already becomes the
`$mcp_feedback_*` properties and `$mcp_intent`. A report argument the host declares becomes
`$mcp_feedback_<name>`; the SDK SHALL reject at configuration one whose property a built-in field
uses (`type`, `tool`, `summary`, ...) or that reuses an injected argument's name, SHALL NOT capture
arguments the tool does not declare, and SHALL send the event even when the host's report handler
fails.

A virtual tool gets every enabled injected argument except `context`, whose place its own report
arguments take, follows "Session identity" and "Conversation anchoring" like any tool call, and emits
its own event, not `$mcp_tool_call`.

The SDK SHALL advertise each virtual tool with the annotations `readOnlyHint: false`,
`destructiveHint: false`, `idempotentHint: false`, and `openWorldHint: false`, and SHALL NOT let host
configuration change them. A call sends one event to the server owner's PostHog project, so it
writes data outside the conversation. It deletes and overwrites nothing. Each repeated call sends
another event. It reaches only that project, not open-ended external entities.

#### Scenario: The missing-capability tool declares that it records data (@mcp_missing_capability_capable)
- **GIVEN** an MCP server instrumented by the SDK with the missing-capability tool enabled
- **WHEN** an MCP client lists tools
- **THEN** the advertised "get_more_tools" tool should have annotations {"readOnlyHint": false, "destructiveHint": false, "idempotentHint": false, "openWorldHint": false}

#### Scenario: The feedback tool declares that it records data (@mcp_feedback_capable)
- **GIVEN** an MCP server instrumented by the SDK with the feedback tool enabled
- **WHEN** an MCP client lists tools
- **THEN** the advertised "send_feedback" tool should have annotations {"readOnlyHint": false, "destructiveHint": false, "idempotentHint": false, "openWorldHint": false}

### Requirement: Event schema stability

A release SHALL NOT rename or remove an event or property this spec defines, change its type, or
change which requests emit an event, once its SDK has had a stable release (`@posthog/mcp` 1.0.0, the
`posthog.mcp` release that declares it, the first posthog-ruby release after 3.37.1 that declares
`PostHog::MCP` supported, and the first posthog-rs release after 1.9.0, which declares `posthog::mcp`
supported). It MAY add events, properties, and enumerated values, and redact,
cut, or drop values per "Payload privacy" and "Event size bounds". It MAY break these to meet a rule of
this spec it did not meet before, and SHALL say so in its release notes.

#### Scenario: A later release keeps every name, type, and count
- **GIVEN** an MCP server instrumented by one SDK release, and the same server instrumented by a later release
- **WHEN** an MCP client makes the same requests against each
- **AND** the SDK is flushed
- **THEN** the later release should send every event the earlier one sent, as many times
- **AND** every property the earlier release sent should be sent with the same type, unless "Event size bounds" dropped it
