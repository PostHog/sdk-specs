# Capture AI Specification

## Purpose

`capture_ai` records a single AI observability event (the `$ai_*` family:
`$ai_generation`, `$ai_span`, `$ai_trace`, `$ai_embedding`, ...). It takes
exactly the same arguments as the host SDK's `capture` but delivers the event
on an isolated route to PostHog's dedicated AI ingestion endpoint, which
accepts much larger payloads than analytics capture. PostHog's own AI wrapper
libraries always send through it; users call it directly for manual AI
capture.

`capture_ai` is a pipe: it sends the payload as given. Redaction, truncation,
and media handling are wrapper concerns governed by configuration — never
applied to manual `capture_ai` payloads. Two normalizations are the exception:
null-valued properties are dropped (see **AI capture drops null-valued object
properties**), and an event over the per-event size cap loses its content
properties instead of being dropped (see **Oversized AI events are sent
without their content**).

On capture v1 the AI route is `POST /i/v1/ai/events`, the AI lane of the same
API that serves `/i/v1/analytics/events`; see `capture` for the shared wire
contract, headers, per-event results and event-building order.

## Applicability

`server`, and client SDKs on capture v1 that ship an AI method. It is implemented
by posthog-python 8.0 (`capture_ai`), posthog-node 6.0 (`captureAi`), posthog-go
v2 (`EnqueueAI`) and posthog-rs 1.0 (`capture_ai`), all on
capture v1. Where a client SDK differs, the requirement says so in a
"Client SDKs:" note. Other server SDKs (Ruby, PHP, .NET, ...) adopt this spec if
and when they add AI support; until then their AI events ride plain `capture`
under its standard limits. The **AI instrumentation attributes events to the active context**
requirement binds any SDK shipping the OpenTelemetry AI bridge — today
posthog-js (`@posthog/ai`), posthog-python, and posthog-go (`otel`) — whether or
not that SDK exposes `capture_ai`.
The **AI per-event cap follows the project's cap reported by capture** and
size-refusal rules bind every SDK on capture v1 that ships an AI lane, client
SDKs included (React Native, iOS, Android and the Flutter desktop lane; Flutter
mobile inherits the native SDKs).
The **AI wrappers redact tool credentials** requirement binds any SDK shipping
provider wrappers or an OpenTelemetry AI bridge that captures tool definitions —
today posthog-python, posthog-js (`@posthog/ai`), posthog-dotnet (`PostHog.AI`)
and posthog-elixir (the Req integration) — whether or not that SDK exposes
`capture_ai`.
The **Streamed tool calls are assembled per call** requirement binds any SDK
shipping a wrapper that assembles an OpenAI-style streamed chat completion —
today posthog-python, posthog-js (`@posthog/ai`) and posthog-dotnet
(`PostHog.AI`) — whether or not that SDK exposes `capture_ai`.

## Public signatures

### posthog-python

```python
def capture_ai(event: str, **kwargs: Unpack[OptionalCaptureArgs]) -> Optional[str]
```

Exposed on `Client`/`Posthog` and as a module-level `posthog.capture_ai`,
mirroring `capture`'s two exposures. Returns the event UUID, or `None` when
the event was not admitted (disabled client, `before_send` drop, post-shutdown).

### posthog-node

```ts
captureAi(props: EventMessage): string | undefined
captureAiImmediate(props: EventMessage): Promise<string | undefined>
```

Mirrors the host SDK's `capture`/`captureImmediate` pair. Returns the event
UUID, or `undefined` when the client is disabled. The immediate variant
resolves only after the network send completes (the serverless use case).

### posthog-go

```go
type Client interface {
	EnqueueAI(msg Message) error
	// ...
}

func EnqueueAIWithContext(ctx context.Context, client Client, msg Message) error
```

Accepts any message type, like `Enqueue`. Returns an error only for a local
problem (closed or disabled client, validation); delivery results arrive
through `Config.Callback`.

### posthog-rs

```rust
fn capture_ai(&self, event: Event)
fn capture_ai_batch(&self, events: Vec<Event>)
async fn capture_ai_immediate(&self, event: Event) -> Result<CaptureSummary, Error>
async fn capture_ai_batch_immediate(&self, events: Vec<Event>) -> Result<CaptureSummary, Error>
```

The blocking client has the same names, synchronous. The queued methods are
fire-and-forget; the immediate variants return the per-event summary.

### Surface-parity rule

`capture_ai` mirrors the host SDK's public `capture` surface: the same
parameters (every future `capture` parameter implicitly joins `capture_ai`),
except a request-level historical migration flag, which capture ignores for AI
events (posthog-rs's AI batch methods take none), and an immediate/awaitable
variant exactly where the host SDK has one for `capture` — no more, no less.

## Configuration

One public flag, named per platform convention (`enable_full_ai_capture` in
Python — constructor kwarg and module attribute; `enableFullAiCapture` in
Node — client option), default false. When true, PostHog's AI wrapper
libraries:

1. skip string truncation (a cut through base64 corrupts media; large text
   contexts stay intact), and
2. pass media (raw bytes, base64, data URIs) through unredacted instead of
   replacing it with type-aware placeholders.

The flag does not choose the route: on capture v1 the wrappers always send
through the AI method (see **Built-in AI integrations always use the AI
method**). On legacy capture they sent through analytics `capture` unless the
flag was set.

Privacy mode always takes precedence: with it on, content properties are
stripped regardless of this flag.

### AI lane delivery

The AI lane has its own delivery configuration, separate from the analytics
lane's: compression, queue capacity and request timeout, named after the lane
(`capture_ai_compression`, `capture_ai_max_queue_size`, `capture_ai_timeout`
in posthog-python; `CaptureAICompression`, `CaptureAIMaxQueueSize`,
`CaptureAIBatchUploadTimeout` in posthog-go; `capture_ai_compression`,
`capture_ai_max_queue_size` in posthog-rs, whose request timeout is shared;
`captureAiCompression`, `captureAiMaxQueueSize`, `captureAiRequestTimeoutMs`
in posthog-node). Server SDK defaults are a 1000-event queue and a 30 second timeout,
longer than analytics because AI payloads are much larger; client SDKs MAY use a smaller queue, a disk cap and a longer timeout. The compression default is the
SDK's: none in posthog-python, posthog-go and posthog-rs, gzip in posthog-node
and the client SDKs. The analytics lane's compression and queue capacity never
reach the AI lane; batching settings may be shared. The per-event limit starts
at 12000000 bytes and follows the cap capture reports in the
`PostHog-Max-Event-Bytes` response header; it is optionally exposed
(`capture_ai_max_event_bytes` in posthog-python) as the largest event the
caller wants to send, range 1 to 48000000, which a lower reported cap
overrides; the batch target is an internal constant. See **AI
lane configuration is scoped to the AI lane**.

## Behavior

1. **Admission.** Same enrichment pipeline as `capture` (distinct id,
   timestamp, the layer order, `$lib`/`$lib_version` as in `capture`'s
   **Events name their own library**, `before_send`, hoisting of the legacy
   option properties), differing only in the delivery route.
2. **UUID.** The SDK attaches a client-generated UUID to every event on the
   AI path when the caller supplies no UUID. Where the AI method returns a
   value (posthog-python, posthog-node), it returns the attached UUID to the
   caller. posthog-go's `EnqueueAI` returns only an error and posthog-rs's
   queued methods return nothing; their events still carry the UUID on the
   wire. Handling of an invalid supplied UUID is platform-idiomatic (replace
   or reject).
3. **Isolation.** AI events ride their own queue/buffer with independent
   size caps, batching, and retry policy; they never share a send cycle with
   analytics events. On server SDKs the queue starts lazily, so clients that
   never capture AI events pay no overhead; client SDKs start their durable
   queue at launch (see the allowed variation in **AI events travel on their own
   lane to the capture v1 AI endpoint**).
4. **Delivery.** At-least-once delivery is permitted (retries may duplicate):
   a retry MUST resend the event with its entire original envelope
   unchanged — timestamp, distinct id, event name, and UUID, all stamped once
   at enqueue — never regenerated per attempt. The server dedupes on that
   full envelope (`[timestamp, distinct_id, event, uuid]`), which is what
   makes at-least-once delivery safe: duplicates collapse to one stored
   event. At-most-once (drop after retry exhaustion) is equally compliant.
   The invariant is the stable envelope, not the delivery count. On capture
   v1 the server answers with a per-event verdict and the SDK resends only the
   events marked `retry` (see `capture` and `retry-queue`).

## Error handling

- `capture_ai` never throws under normal operation, matching `capture`.
- Events exceeding the operational per-event size cap are sent without their
  content properties (see **Oversized AI events are sent without their
  content**), logging one warning with only the event name and byte sizes,
  never payload content, which may be unredacted multimodal data. An event
  still over the cap after that, or with no content property to remove, is
  dropped locally and logged the same way. An SDK that stops measuring once an
  event passes the cap logs "over N bytes" instead of the full size. Server
  SDKs SHALL log the stripped-event warning; client SDKs MAY log it, like
  this drop, only in debug mode.
- Delivery failures surface through the SDK's existing error hooks
  (`on_error` and equivalents), not through the return value.

## Content

`$ai_input` / `$ai_output_choices` (and the `$ai_*_state` properties) carry
provider-native content parts, including base64 and data URIs. The public
promise is: send provider-native payloads, the platform recognizes them.
Ingestion is the authoritative media-detection layer; any SDK-side redaction
or detection is a lossy optimization that may change without breaking this
promise. Reference forms (e.g. `phaiblob://`) may join the schema additively.

## Transport (non-normative)

These are current operational values and may change without notice. Capture
v1: endpoint `/i/v1/ai/events`; the request body limit is larger than the
analytics endpoint's (52,800,000 bytes compressed and decompressed today);
capture does not remove content: it drops an `$ai_*` event whose `properties`
exceed the project's own per-event cap (`ai_event_too_big`, with a
`message_size_too_large` ingestion warning, and the entry's `limit` and `size`
fields). The `ai_content_removed` ingestion
warning ships in PostHog/posthog#145678. This is a contract update, not a
deployment claim. It also drops an event over the project's AI byte budget
(`ai_byte_rate_limited`); SDKs target about 5 MiB per request; retries follow
`retry-queue`. Legacy capture: endpoint `/i/v0/ai/batch/` with the v0 batch
wire shape, where a non-AI event rejected the whole batch. The exposure of the
per-event cap option, the lane configuration, the 12000000-byte starting cap, the
48000000-byte ceiling, the `PostHog-Max-Event-Bytes` header and the
5 MiB batch target are normative (see the Requirements); the deployed ingress
limits quoted here are for information only.
## Requirements
### Requirement: Canonical capture_ai behavior

Server SDKs that support AI capture SHALL implement `capture_ai` as described
by this spec. Implementations MAY adapt method names, parameter casing, and
option naming to platform idioms, but MUST preserve the observable outcomes in
the scenarios below.

#### Scenario: capture_ai mirrors capture's parameters (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", and properties:
  | property  | value |
  | $ai_model | gpt   |
- **THEN** one event named "$ai_generation" should be enqueued on the AI route
- **AND** the enqueued event should include a timestamp and uuid

#### Scenario: capture_ai returns the event UUID where the AI method returns a value (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK's AI method returns a value
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123" and event "$ai_generation"
- **THEN** the call should return the enqueued event's uuid

#### Scenario: capture_ai rides an isolated route to the AI endpoint (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture is called with distinct id "user-123" and event "button_clicked"
- **AND** capture_ai is called with distinct id "user-123" and event "$ai_generation"
- **AND** the SDK is flushed
- **THEN** the analytics batch endpoint should receive only "button_clicked"
- **AND** the AI batch endpoint should receive only "$ai_generation"

#### Scenario: capture never reroutes AI-named events (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture is called with distinct id "user-123" and event "$ai_generation"
- **AND** the SDK is flushed
- **THEN** the analytics batch endpoint should receive "$ai_generation"
- **AND** the AI batch endpoint should receive no events

#### Scenario: the SDK generates a UUID when the caller supplies none (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123" and event "$ai_generation" and no uuid
- **AND** the SDK is flushed
- **THEN** the event received on the AI batch endpoint should carry a client-generated uuid
- **WHEN** capture_ai is called with an explicit valid uuid
- **AND** the SDK is flushed
- **THEN** the event received on the AI batch endpoint should carry exactly that uuid
- **AND** handling of an invalid supplied uuid is platform-idiomatic (replace or reject)

#### Scenario: capture_ai never throws (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the AI batch endpoint is unreachable
- **WHEN** capture_ai is called with distinct id "user-123" and event "$ai_generation"
- **AND** the SDK is flushed
- **THEN** the caller should observe no exception

### Requirement: Full AI capture flag

An SDK that ships PostHog AI wrapper libraries SHALL expose a single boolean
option (default false), named `enable_full_ai_capture` adapted to platform
convention (posthog-python and posthog-node ship it), that governs what the
SDK's AI wrapper libraries capture. When true, the wrappers skip string truncation and pass media through unredacted; when false, they truncate long strings and replace media with a type-aware placeholder. The flag SHALL NOT change which route the wrappers use: on a capture v1 SDK they always send through the AI method (see **Built-in AI integrations always use the AI method**). It SHALL NOT alter payloads passed to
`capture_ai` directly.

#### Scenario: wrapper media is redacted by default and passed through when enabled (@server)
- **GIVEN** an AI wrapper on a capture v1 SDK capturing a payload containing base64 media
- **WHEN** the client has the flag unset
- **THEN** the captured content should replace the media with a type-aware placeholder
- **AND** the event should be sent through the AI method
- **WHEN** the client has the flag set to true
- **THEN** the captured content should contain the media unmodified
- **AND** no string truncation should be applied to the captured content
- **AND** the event should be sent through the AI method

#### Scenario: privacy mode wins over the flag (@server)
- **GIVEN** an AI wrapper capturing a payload containing base64 media
- **AND** the client has privacy mode enabled and the flag set to true
- **THEN** the captured event should carry no input or output content

### Requirement: AI capture drops null-valued object properties

`capture_ai` and its immediate/awaitable variants SHALL follow capture's "Capture drops null-valued object properties" requirement for caller-supplied custom properties, including nested objects and objects inside arrays. Null array elements SHALL retain their positions. This is a specific normalization exception to manual AI capture's payload pass-through promise, not permission to add redaction, truncation, or media processing.

#### Scenario: AI capture drops null-valued properties on its delivery route (@server @null_property_omission_capable)
- **GIVEN** an initialized SDK supporting AI capture with no property-changing hooks or filters
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", and custom properties represented by JSON `{"test":null,"nested":{"drop":null},"items":["1",null,2]}`
- **AND** the SDK is flushed
- **THEN** one event named "$ai_generation" should be received on the AI batch endpoint
- **AND** its custom properties should equal JSON `{"nested":{},"items":["1",null,2]}`
- **AND** the analytics batch endpoint should receive no events

### Requirement: AI instrumentation attributes events to the active context

AI instrumentation that emits AI events from OpenTelemetry spans SHALL attribute the events it
exports to the active context where the SDK has an ambient or request context primitive. This
covers the `PostHogSpanProcessor` / `SpanProcessor` bridge in posthog-js `@posthog/ai`,
posthog-python, and posthog-go `otel`. The requirement is conditioned on both: an SDK with no AI
bridge, or an AI bridge on a platform with no context primitive, is conformant. Where the bridge
takes the SDK client as an option to reach the context (posthog-js `@posthog/ai` reads it only
when `PostHogSpanProcessor` is given `client`), the requirement applies once that option is set.

Where it applies:

- The context's distinct id SHALL be exported as the `posthog.distinct_id` attribute, and the
  context's session id as `$session_id` — the same session key as `capture`, so AI events join
  session replays. `$ai_session_id` SHALL NOT be used for the context session; it stays available
  for the instrumentation's own conversation id or an explicit caller-supplied property.
- Each context property SHALL be exported as an attribute under its own key, unchanged.
- Precedence SHALL be: an attribute the span already carries, then a context property, then the
  context's distinct id or session id.
- Where the span already names a user, the instrumentation SHALL NOT add `posthog.distinct_id`
  from the context or from a context property. The identity attributes recognized for this are
  `posthog.distinct_id`, `user.id`, and the instrumentation's own distinct-id metadata keys
  (`ai.telemetry.metadata.posthog_distinct_id`, `ai.settings.context.posthog_distinct_id`).
- The active context SHALL be captured when the span starts and applied when it ends, so
  concurrent requests each export their own values and a span outliving its context keeps the
  context it started in. Whether a context property mutated in place while the span is open is
  seen at export is platform-specific.
- The instrumentation SHALL NOT mutate the live span: the attributes SHALL be merged into the
  exported copy only, so other processors and exporters on the same tracer provider never observe
  the context. Spans the bridge does not export as AI events SHALL be left untouched.
- Attribution SHALL be best effort and SHALL NOT raise into the instrumented call: a failing or
  unavailable context source, and a value the platform cannot represent as an attribute, SHALL
  skip the affected key rather than propagate an error or drop the span.
- A value that is absent, null, an empty string, or a non-finite number SHALL be skipped rather
  than exported. Conversion of the remaining values to attributes is platform-idiomatic.

#### Scenario: the active context attributes the exported AI event (@server)
- **GIVEN** AI instrumentation wired to the SDK's context primitive
- **AND** an active context with distinct id "user-123", session id "s-1", and property "plan" set to "pro"
- **WHEN** an AI span started inside that context ends
- **THEN** the exported AI event should carry `posthog.distinct_id` "user-123"
- **AND** it should carry `$session_id` "s-1"
- **AND** it should carry "plan" equal to "pro"

#### Scenario: concurrent contexts do not mix (@server)
- **GIVEN** AI instrumentation wired to the SDK's context primitive
- **AND** two requests running concurrently, one in a context with distinct id "user-a" and one with "user-b"
- **WHEN** an AI span started in each request ends
- **THEN** each exported AI event should carry the distinct id of the context its span started in

#### Scenario: a span that already names a user keeps it (@server)
- **GIVEN** an active context with distinct id "user-123"
- **WHEN** an AI span carrying its own `user.id` attribute "span-user" ends
- **THEN** the exported AI event should not carry `posthog.distinct_id` "user-123"

#### Scenario: the span's own attribute wins over a context property (@server)
- **GIVEN** an active context with property "plan" set to "pro"
- **WHEN** an AI span carrying its own "plan" attribute "enterprise" ends
- **THEN** the exported AI event should carry "plan" equal to "enterprise"

#### Scenario: the live span is not changed (@server)
- **GIVEN** AI instrumentation and a second span processor registered on the same tracer provider
- **AND** an active context with distinct id "user-123"
- **WHEN** an AI span started inside that context ends
- **THEN** the second processor should observe no `posthog.distinct_id` attribute on the span

#### Scenario: a broken context source does not break the call (@server)
- **GIVEN** AI instrumentation whose context source raises when read
- **WHEN** an AI span ends
- **THEN** the instrumented call should observe no exception
- **AND** the AI event should still be exported, without context attributes

#### Scenario: unrepresentable context values are skipped (@server)
- **GIVEN** an active context with properties that include a null value, an empty string, and a non-finite number
- **WHEN** an AI span started inside that context ends
- **THEN** the exported AI event should omit those keys rather than export empty or non-finite values

### Requirement: AI events travel on their own lane to the capture v1 AI endpoint

An SDK that delivers events through capture v1 and supports AI capture SHALL send events captured through its AI method with `POST {host}/i/v1/ai/events`, using the request body, headers, per-event results and retry rules defined for analytics capture in `capture` and `retry-queue`. The AI method SHALL send the event as given, with the same event-building order as `capture`, and SHALL NOT reroute by event name: a non-`$ai_` event captured through the AI method is sent to the AI endpoint, where capture drops it with `details: misrouted_event`, and an `$ai_*` event captured through `capture` is sent to the analytics endpoint. The SDK MAY log at debug level when the AI method receives a non-`$ai_` name.

The AI lane SHALL have its own queue, flush cycle, retry state and in-flight request, started lazily on the first AI event on server SDKs, so that a slow or failing AI lane never delays, drops or resends analytics events, and the reverse. `flush()` and `shutdown()` SHALL signal both lanes before waiting on either, under one deadline. Client SDKs: the AI queue is durable (on disk), starts at launch so events left from an earlier launch are sent, and `flush()` and `close()` signal both lanes without blocking. Allowed variation: a client SDK that has no file location it controls for the AI queue (for example custom or key-value storage) MAY keep it in memory. posthog-react-native 5.0 keeps it on disk, in the app's cache directory, only when it uses Expo's file system; with `persistence: 'memory'`, `customStorage` or AsyncStorage the queue is kept in memory and is lost when the app exits.

Every platform of an SDK that delivers events through capture v1 SHALL ship this lane and the AI method; a wrapper SDK SHALL NOT leave a capture v1 platform without them. On a platform still on legacy capture (for example a wrapper's web platform that sends through posthog-js), the AI method SHALL send nothing, log that AI capture is unsupported there, and return the SDK's not-admitted value, and SHALL NOT fall back to `capture`.

Capture also accepts `$ai_*` events on the analytics endpoint and forwards them to the AI pipeline, but only temporarily; the SDK and its built-in integrations SHALL NOT rely on it.

Legacy capture: the AI route was `/i/v0/ai/batch/`, which rejected a whole batch containing a non-AI event.

#### Scenario: AI capture uses the capture v1 AI endpoint (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **WHEN** capture_ai is called with JSON arguments:
  """application/json
  {"distinct_id":"test_user","event":"$ai_generation","properties":{"$ai_model":"gpt"}}
  """
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** every capture request path should be one of:
  | path             |
  | /i/v1/ai/events  |
- **AND** the first received event field "event" should equal "$ai_generation"
- **AND** the first request should authenticate with bearer token "phc_test_key"

#### Scenario: Ordinary capture does not reroute AI-named events (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **WHEN** capture is called with JSON arguments:
  """application/json
  {"distinct_id":"test_user","event":"$ai_generation"}
  """
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** every capture request path should be one of:
  | path                   |
  | /i/v1/analytics/events |
- **AND** no capture request should use "/i/v1/ai/events"

#### Scenario: A non-AI event on the AI method is sent and its misroute is reported (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the mock serves these ordered AI responses:
  | status | body                                                          |
  | 200    | {"results":{"*":{"result":"drop","details":"misrouted_event"}}} |
- **WHEN** capture_ai is called with JSON arguments:
  """application/json
  {"distinct_id":"test_user","event":"button_clicked"}
  """
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** every capture request path should be one of:
  | path             |
  | /i/v1/ai/events  |
- **AND** the SDK should report the event "button_clicked" as dropped with details "misrouted_event"

#### Scenario: A failing AI lane does not delay analytics delivery (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the mock delays every request to "/i/v1/ai/events" until released
- **WHEN** capture_ai is called with distinct id "test_user" and event "$ai_generation"
- **AND** capture is called with distinct id "test_user" and event "button_clicked"
- **AND** 2000 milliseconds elapse without a public SDK call
- **THEN** the analytics batch endpoint should have received "button_clicked"
- **WHEN** the delayed AI request is released and succeeds
- **AND** pending captures are flushed
- **THEN** the AI batch endpoint should have received "$ai_generation"

### Requirement: Built-in AI integrations always use the AI method

PostHog's own AI wrapper libraries and instrumentation that emit `$ai_*` events through the SDK (provider wrappers, the OpenTelemetry AI bridge where it captures events, MCP add-ons) SHALL send them through the client's AI method on every capture v1 SDK, regardless of `enable_full_ai_capture` or any other setting. They SHALL set `process_person_profile: false` as an option when they substitute a trace or session id for a missing user id, and SHALL never write a legacy option property. A wrapper given a client object that lacks the AI method (a stand-in or mock) SHALL log one error when it is constructed and turn its own AI capture off; it SHALL NOT fall back to `capture` and SHALL NOT raise into the host application.

On capture v1 a built-in AI integration SHOULD accept event options per call, named after its per-call properties argument: `posthog_options` next to `posthog_properties` in posthog-python, and `posthogOptions` next to `posthogProperties` in `@posthog/ai`. They are the event's own options, so context and global options fill only the keys they leave unset. The integration SHALL apply its `process_person_profile: false` for a missing user id last, so it wins over a per-call `process_person_profile`.

Legacy capture: wrappers sent through `capture` unless `enable_full_ai_capture` was set.

#### Scenario: A wrapper event rides the AI lane with the flag unset (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** a PostHog AI wrapper is attached to the client with the full-capture flag unset
- **WHEN** the wrapper records one generation
- **AND** pending captures are flushed
- **THEN** the AI batch endpoint should receive "$ai_generation"
- **AND** the analytics batch endpoint should receive no events

#### Scenario: A client without the AI method disables the wrapper's capture without raising (@server)
- **GIVEN** a client object that exposes capture but not the AI method
- **WHEN** a PostHog AI wrapper is constructed around it
- **AND** the wrapper records one generation
- **THEN** the construction and the recording should not throw
- **AND** the wrapper should log one error about the missing AI method
- **AND** no event should be sent through capture

### Requirement: AI lane configuration is scoped to the AI lane

An SDK that delivers events through capture v1 and supports AI capture SHALL expose the AI lane's compression mode, queue capacity and request timeout as public options named after the lane (for example `capture_ai_compression`, `capture_ai_max_queue_size` and `capture_ai_timeout` in posthog-python; `CaptureAICompression`, `CaptureAIMaxQueueSize` and `CaptureAIBatchUploadTimeout` in posthog-go; `capture_ai_compression` and `capture_ai_max_queue_size` in posthog-rs, whose request timeout is shared; `captureAiCompression`, `captureAiMaxQueueSize` and `captureAiRequestTimeoutMs` in posthog-node). The defaults SHALL be a queue capacity of 1000 events and a request timeout of 30 seconds on server SDKs. Client SDKs MAY use a smaller default queue, an idle read and write timeout instead of a deadline for the whole request, and a fixed disk cap that drops the oldest events. The default compression is the SDK's choice and SHALL be documented: posthog-python, posthog-go and posthog-rs default to none; posthog-node to gzip. The SDK SHALL offer only the codecs its runtime provides and SHALL validate the effective lane values after defaults are applied.

The analytics lane's compression and queue capacity, including environment variables that set analytics compression, SHALL NOT change AI uploads, and the reverse. Batching settings such as the flush threshold, flush interval and batch size, and the request timeout where the SDK has one shared value, MAY be shared between the lanes. The 5 MiB batch target SHALL NOT be configurable. The per-event size cap MAY be exposed (`capture_ai_max_event_bytes` in posthog-python; `captureAiMaxEventBytes` in posthog-node, posthog-react-native, posthog-ios, posthog-android and posthog-flutter; `CaptureAIMaxEventBytes` in posthog-go; the builder's own name in posthog-rs). It means "the largest AI event I want to send; PostHog may lower it", not a promise that events of that size are accepted. An SDK that exposes it SHALL accept an integer from 1 to 48000000 bytes. A value of 0 or below SHALL NOT become the cap, because a cap that small would drop every AI event: the SDK refuses it or treats it as unset, following its convention for its other lane options (posthog-python raises; posthog-go treats 0 as unset and refuses a negative value; the other SDKs treat it as unset). A value above 48000000 SHALL NOT take effect: the SDK refuses it or clamps it to 48000000 with a log. When the option is unset the starting cap is 12000000 bytes. How the option and the cap PostHog reports combine is defined by **The AI per-event cap follows the project's cap reported by capture**. The cap measures what the SDK's size check measures (see **AI event size and batching on capture v1**): where that is the whole serialized event, the SDK adds its envelope headroom (64 KiB in posthog-go, posthog-ios, posthog-android and the posthog-flutter desktop lane) to the cap.

#### Scenario: Analytics compression does not reach the AI lane (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key", flush threshold 1, and analytics compression "gzip"
- **AND** no AI lane compression is configured
- **WHEN** capture is called with distinct id "test_user" and event "button_clicked"
- **AND** capture_ai is called with distinct id "test_user" and event "$ai_generation"
- **AND** pending captures are flushed
- **THEN** the request received on the analytics batch endpoint should declare "Content-Encoding" "gzip"
- **AND** the request received on the AI batch endpoint should carry the SDK's documented AI compression default

#### Scenario: A configured per-event cap below the project's cap lowers the limit (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK exposes a per-event size cap for the AI lane
- **AND** the AI batch endpoint answers every request with the header "PostHog-Max-Event-Bytes" "12000000"
- **WHEN** the SDK is initialized with a per-event cap of 2000000 bytes
- **AND** capture_ai is called with an event whose properties serialize to 100 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event "big" whose properties, none of them content properties, serialize to 3000000 bytes
- **AND** pending captures are flushed
- **THEN** the event "big" should not be received on the AI batch endpoint
- **AND** the SDK should report the event as dropped locally

#### Scenario: A per-event cap outside 1 to 48000000 does not take effect (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK exposes a per-event size cap for the AI lane
- **WHEN** the SDK is initialized with a per-event cap of 48000001 bytes, or of 0
- **THEN** the SDK should refuse the value, treat 0 as unset, or clamp 48000001 to 48000000 with a log
- **AND** the SDK should not use a cap outside 1 to 48000000 bytes

### Requirement: AI event size and batching on capture v1

An SDK that delivers events through capture v1 and supports AI capture SHALL measure each AI event against its effective AI per-event limit and SHALL NOT send one it measures over that limit. The effective limit starts at 12000000 bytes (or the option, where set) and follows the cap PostHog reports, as **The AI per-event cap follows the project's cap reported by capture** defines; no cap PostHog reports or the option sets exceeds 48000000 bytes. The SDK SHALL measure the serialized `properties` of the event, as PostHog capture does; an SDK that measures the whole serialized event instead SHALL compare it against the effective limit plus its 64 KiB envelope headroom. An event over the SDK's measure SHALL have its content properties removed on every send path, including immediate and synchronous ones, as **Oversized AI events are sent without their content** describes. An event still over the measure after that removal, or with none to remove, SHALL be dropped on every send path and reported through the SDK's error surface or a log line that names the event and its byte size (or "over N bytes" when the SDK stops measuring at the cap) and never its content.

The AI lane SHALL batch by bytes with a 5 MiB target, checked before appending: when the batch is non-empty and the next event would exceed the target, the batch is sent first and the event starts the next one, so order is kept and an event over the target ships alone.

Capture does not remove content. It drops an AI event over its own per-event cap with `details: ai_event_too_big` and the entry's `limit` and `size` and one over the project's AI byte budget with `details: ai_byte_rate_limited`; the SDK SHALL surface both as opaque `details` strings like any other drop.

#### Scenario: An event at the starting cap is sent and one over it is dropped with a content-free log (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 2
- **WHEN** capture_ai is called with event "$ai_generation" named "at-cap" whose properties serialize to exactly 12000000 bytes
- **AND** capture_ai is called with event "$ai_generation" named "over-cap" whose properties serialize to 12500000 bytes, none of them content properties, and contain the marker "SECRET-MARKER"
- **AND** pending captures are flushed
- **THEN** the AI batch endpoint should receive exactly 1 event
- **AND** the received event should be "at-cap"
- **AND** the SDK should report "over-cap" as dropped or log its event name and byte size
- **AND** the log output should not contain "SECRET-MARKER"

#### Scenario: AI batches close before the byte target (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 10
- **WHEN** capture_ai is called sequentially 3 times with an event named "gen-{index}" whose properties serialize to about 3 MiB
- **AND** pending captures are flushed
- **THEN** at least 2 capture request should have been received on the AI batch endpoint
- **AND** no received request body should exceed the SDK's byte target plus envelope overhead
- **AND** the events "gen-0", "gen-1" and "gen-2" should all have been received, in any order across the requests

### Requirement: Oversized AI events are sent without their content

When an event sent through `capture_ai`, whatever its name, is over the SDK's effective per-event limit (see **AI event size and batching on capture v1**), or is refused for size by capture or by the edge proxy (see below), the SDK SHALL remove each of these content properties that the event has, `$ai_input`, `$ai_output`, `$ai_output_choices`, `$ai_input_state`, `$ai_output_state` and `$ai_tools`, then set `$ai_content_removal_reason` to `"event_too_large"` and `$ai_event_bytes_before_removal` to the serialized byte size of the event's `properties` before removal, which is the measure PostHog capture's per-event AI cap uses. An SDK that stops measuring at the cap SHALL still measure the full `properties` size before removing content. It sets both properties even when the caller supplied them. It SHALL then measure again: an event now under the cap is sent, and an event still over the cap, or with none of the six properties to remove, is dropped as **AI event size and batching on capture v1** describes and gets neither property. The analytics lane never removes content; `capture` keeps dropping an event over its cap.

A size refusal is either a 2xx `results` entry with `result: "drop"` and `details: "ai_event_too_big"`, or a 413 for a request that carried exactly one AI event. When the refused event still has at least one of the six content properties and the SDK has not already resent it for size, the SDK SHALL remove the content as above and, when the stripped event is within the effective limit, send it again with the same uuid. `$ai_event_bytes_before_removal` is the SDK's own measure of the event's `properties` before removal. The resend rides the next attempt of the same batch, alongside any `retry` events, and SHALL be sent even when retries are disabled or the batch's attempt budget is spent; each event gets at most one size resend, so no event gets more than one size resend. `retry` events that have spent the batch's attempt budget are not resent and are reported as exhausted as usual. How a resend counts against the attempt budget and the backoff is defined in `retry-queue`. A stripped resend that is refused again, a refused event with no content property to remove, and a refused event still over the effective limit after removal (which the refusal's `limit` may just have lowered) are not resent: each is reported as the refusal received, `ai_event_too_big` for a 2xx drop entry or status `413` for a 413, not as a local size drop. A 413 for a request with more than one event keeps its existing handling, and a bare 413 teaches no cap. Client SDKs with a disk queue rewrite the queued event in place when they strip it.

Removing content is not a drop: the SDK SHALL NOT report the removal, or the delivery of the stripped resend, as a dropped event, a delivery failure or an error callback, and where the AI method returns a value it returns the event's UUID. Later outcomes for the stripped event (a per-event drop such as `misrouted_event`, `ai_event_too_big` or `ai_byte_rate_limited`, or a transport failure) are reported like any other event's. Server SDKs SHALL log one warning that names the event and its byte sizes before and after removal, and never its content; client SDKs MAY log it only in debug mode, like their drop lines. Capture does not remove content on any v1 route: it drops an `$ai_*` event over the project's own per-event cap, so an event the SDK already stripped passes through as received, and PostHog ingestion raises an `ai_content_removed` ingestion warning for an `$ai_*` event whose `$ai_content_removal_reason` is `event_too_large`.

#### Scenario: oversized AI events are sent without their content (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property larger than the per-event cap, and custom properties represented by JSON `{"$ai_model":"gpt"}`
- **AND** the SDK is flushed
- **THEN** one event named "$ai_generation" should be received on the AI batch endpoint
- **AND** its properties should not include "$ai_input"
- **AND** its properties should include "$ai_model" "gpt"
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"
- **AND** its "$ai_event_bytes_before_removal" should be an integer above the per-event cap
- **AND** the SDK should log one warning naming the event and its byte sizes
- **AND** the SDK should not report the event as dropped
- **AND** the log output should not contain the event's property values

#### Scenario: capture_ai replaces caller-supplied removal properties on an oversized event (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property larger than the per-event cap, and custom properties represented by JSON `{"$ai_content_removal_reason":"custom","$ai_event_bytes_before_removal":1}`
- **AND** the SDK is flushed
- **THEN** one event named "$ai_generation" should be received on the AI batch endpoint
- **AND** its properties should not include "$ai_input"
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"
- **AND** its "$ai_event_bytes_before_removal" should be an integer above the per-event cap

#### Scenario: oversized AI events are sent without their content on immediate delivery (@server @requires:immediate_delivery)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the SDK supports immediate delivery
- **AND** capture_ai is configured for immediate delivery
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property larger than the per-event cap, and custom properties represented by JSON `{"$ai_model":"gpt"}`
- **AND** the immediate send completes
- **THEN** one event named "$ai_generation" should be received on the AI batch endpoint
- **AND** its properties should not include "$ai_input"
- **AND** its properties should include "$ai_model" "gpt"
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"
- **AND** its "$ai_event_bytes_before_removal" should be an integer above the per-event cap
- **AND** the SDK should not report the event as dropped

#### Scenario: AI events still oversized without their content are dropped logging name and size only (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property of a few bytes, and a custom property larger than the per-event cap
- **AND** the SDK is flushed
- **THEN** the AI batch endpoint should receive no events
- **AND** the SDK should report the drop or log the event name and byte size
- **AND** the log output should not contain the event's property values

#### Scenario: an oversized AI event with no content properties is dropped (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", and a custom property larger than the per-event cap
- **AND** the SDK is flushed
- **THEN** the AI batch endpoint should receive no events
- **AND** the SDK should report the drop or log the event name and byte size
- **AND** the log output should not contain the event's property values

#### Scenario: an event refused for size by capture is resent once without its content (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the mock serves these ordered AI responses:
  | status | body                                                                                                         |
  | 200    | {"results":{"<uuid 0>":{"result":"drop","details":"ai_event_too_big","limit":5000000,"size":6000000}}} |
  | 200    | {"results":{"<uuid 0>":{"result":"ok"}}}                                                                     |
- **WHEN** capture_ai is called with event "$ai_generation", an "$ai_input" property that carries most of the bytes and custom properties represented by JSON `{"$ai_model":"gpt"}`, serializing to 6000000 bytes
- **AND** the SDK is flushed
- **THEN** exactly 2 requests should have been received on the AI batch endpoint, both carrying the same uuid
- **AND** the second request's event should not include "$ai_input"
- **AND** its properties should include "$ai_model" "gpt"
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"
- **AND** its "$ai_event_bytes_before_removal" should be an integer
- **AND** the SDK should not report the event as dropped or failed
- **AND** the SDK should not call the error callback

#### Scenario: a stripped resend refused again is dropped, with no third send (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the mock serves AI responses that answer every request with a "drop" entry with details "ai_event_too_big", "limit" 5000000 and "size" 6000000
- **WHEN** capture_ai is called with event "$ai_generation" and an "$ai_input" property that carries most of the bytes, serializing to 6000000 bytes
- **AND** the SDK is flushed
- **THEN** exactly 2 requests should have been received on the AI batch endpoint, both carrying the same uuid
- **AND** the SDK should report the event as dropped with details "ai_event_too_big"

#### Scenario: a refused event with no content properties is dropped without a resend (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the mock serves one AI response with a "drop" entry with details "ai_event_too_big", "limit" 5000000 and "size" 6000000
- **WHEN** capture_ai is called with event "$ai_generation" and a custom property that makes the event 6000000 bytes, with none of the six content properties
- **AND** the SDK is flushed
- **THEN** exactly 1 request should have been received on the AI batch endpoint
- **AND** the SDK should report the event as dropped with details "ai_event_too_big"

#### Scenario: a 413 for a single-event request is resent once without content (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the mock serves these ordered AI responses: a bare 413 without PostHog headers, then a 200 with "ok" for the event
- **WHEN** capture_ai is called with event "$ai_generation" and an "$ai_input" property
- **AND** the SDK is flushed
- **THEN** exactly 2 requests should have been received on the AI batch endpoint, both carrying the same uuid
- **AND** the second request's event should not include "$ai_input"
- **AND** the SDK should not report the event as failed

#### Scenario: a 413 for a multi-event request keeps its existing handling (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token" and flush threshold 2
- **AND** the mock serves a bare 413 for the first AI request
- **WHEN** capture_ai is called twice with events carrying an "$ai_input" property
- **AND** the SDK is flushed
- **THEN** exactly 1 request should have been received on the AI batch endpoint
- **AND** the SDK should report both events as not delivered with status 413
- **AND** no resend with content removed should be made because of the 413

#### Scenario: the size resend is sent even when retries are disabled (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token" and retries disabled
- **AND** the mock serves a "drop" entry with details "ai_event_too_big", "limit" 5000000 and "size" 6000000, then an "ok" entry
- **WHEN** capture_ai is called with event "$ai_generation" and an "$ai_input" property that carries most of the bytes, serializing to 6000000 bytes
- **AND** the SDK is flushed
- **THEN** exactly 2 requests should have been received on the AI batch endpoint
- **AND** the SDK should not report the event as dropped or failed

### Requirement: AI wrappers redact tool credentials

PostHog's AI wrapper libraries and the OpenTelemetry AI bridge SHALL replace the credentials in the tool definitions they capture as `$ai_tools` with the string `"[REDACTED]"`.
The requirement binds any SDK that ships provider wrappers or an OpenTelemetry AI bridge that captures tool definitions, today posthog-python, posthog-js (`@posthog/ai`), posthog-dotnet (`PostHog.AI`) and posthog-elixir (the Req integration), whether or not that SDK exposes `capture_ai`. An SDK without either is conformant.

Key names are compared after lowercasing and removing `-`, `_` and whitespace, so `api_key`, `apiKey` and `API-Key` are the same key. This applies to the credential keys, to the Gemini fields that mark a Gemini tool, and to `functionDeclarations`.

- A tool entry whose `type` is `"mcp"` or `"mcp_server"` SHALL have its `headers` and `authorization` values replaced.
- A Vercel AI SDK provider tool, an entry whose `type` is `"provider"` or `"provider-defined"` and whose `id` is `"openai.mcp"`, `"xai.mcp"` or `"google.mcp_server"`, SHALL have the `headers` and `authorization` values inside its `args` replaced.
- A Gemini tool, an entry with any of the fields `codeExecution`, `computerUse`, `enterpriseWebSearch`, `exaAiSearch`, `fileSearch`, `googleMaps`, `googleSearch`, `googleSearchRetrieval`, `mcpServers`, `parallelAiSearch`, `retrieval` or `urlContext`, SHALL have every `apiKey`, `apiAuth`, `authConfig` and `headers` value inside it replaced, at any depth, except under `functionDeclarations`.
- A tool entry encoded as a JSON string, as OpenTelemetry attributes carry them, SHALL be decoded before these rules apply. An entry that cannot be decoded is an entry the wrapper cannot read.
- A credential field that is absent or null SHALL NOT be replaced, and the wrapper SHALL NOT add a `"[REDACTED]"` field. **AI capture drops null-valued object properties** still applies to the captured entry.
- Every other field and every other tool entry SHALL be captured unchanged. Function declarations and parameter schemas SHALL NOT be altered, even when a parameter is named `authorization`, `headers` or `apiKey`.
- Redaction SHALL apply whether privacy mode is on or off, and whatever `enable_full_ai_capture` is set to.
- Redaction SHALL NOT alter the request sent to the provider, and SHALL NOT alter payloads passed to `capture_ai` directly.
- Redaction SHALL NOT raise into the instrumented call. An entry the wrapper cannot read SHALL be captured without its credentials, for example as a stub that keeps only its `type`.

#### Scenario: MCP tool credentials are redacted (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include `{"type": "mcp", "server_label": "deploys", "headers": {"Authorization": "Bearer <token>"}, "authorization": "<token>"}`
- **WHEN** the generation is captured
- **THEN** `$ai_tools` should hold that entry with `headers` and `authorization` set to `"[REDACTED]"`
- **AND** `type` and `server_label` should be unchanged

#### Scenario: absent or null credential fields are not replaced (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include `{"type": "mcp", "server_label": "docs", "authorization": null}`
- **WHEN** the generation is captured
- **THEN** `$ai_tools` should hold that entry with its `type` and `server_label` unchanged
- **AND** no field of that entry should be `"[REDACTED]"`

#### Scenario: function schemas are never altered (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include a function tool with parameters named `authorization`, `headers` and `apiKey`
- **WHEN** the generation is captured
- **THEN** `$ai_tools` should hold that function tool unchanged

#### Scenario: Vercel AI SDK provider MCP tool credentials are redacted (@server)
- **GIVEN** the OpenTelemetry AI bridge exporting a span whose tool definitions include `{"type": "provider", "id": "openai.mcp", "args": {"serverUrl": "https://mcp.example.com", "headers": {"Authorization": "Bearer <token>"}}}`, once as an object and once as a JSON string
- **WHEN** the AI event is captured
- **THEN** `$ai_tools` should hold both entries with `args.headers` set to `"[REDACTED]"`
- **AND** `args.serverUrl` should be unchanged

#### Scenario: Gemini tool credentials are redacted and function declarations kept (@server)
- **GIVEN** a Gemini wrapper capturing a request whose tools include `{"retrieval": {"externalApi": {"endpoint": "https://search.example.com", "apiAuth": {"apiKeyConfig": {"apiKeyString": "<key>"}}}}}` and `{"functionDeclarations": [<a declaration with an apiKey parameter>], "googleSearch": {}}`
- **WHEN** the generation is captured
- **THEN** the retrieval entry's `apiAuth` should be `"[REDACTED]"` and its `endpoint` unchanged
- **AND** the entry with `functionDeclarations` should be unchanged

#### Scenario: other spellings and the mcp_server type are covered (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include `{"type": "mcp_server", "name": "deploys", "headers": {"Authorization": "Bearer <token>"}}`, `{"google_maps": {"auth_config": {"api_key": "<key>"}}}` and `{"function_declarations": [<a declaration with an api_key parameter>], "google_search": {}}`
- **WHEN** the generation is captured
- **THEN** the `mcp_server` entry's `headers` should be `"[REDACTED]"`
- **AND** the `google_maps` entry's `auth_config` should be `"[REDACTED]"`
- **AND** the entry with `function_declarations` should be unchanged

#### Scenario: redaction ignores the full AI capture flag (@server)
- **GIVEN** a client with `enable_full_ai_capture` set to true
- **AND** an AI wrapper capturing a request whose tools include an MCP tool with `authorization`
- **WHEN** the generation is captured
- **THEN** that entry's `authorization` in `$ai_tools` should be `"[REDACTED]"`

#### Scenario: an entry the wrapper cannot read keeps no credentials (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include an MCP entry the wrapper cannot read or copy, holding `authorization`
- **WHEN** the generation is captured
- **THEN** the instrumented call should succeed
- **AND** `$ai_tools` should hold no credential value from that entry

#### Scenario: the provider request is unchanged (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include an MCP tool with credentials
- **WHEN** the request is sent and the generation is captured
- **THEN** the request the provider receives should hold the original credentials
- **AND** only the captured `$ai_tools` should hold `"[REDACTED]"`

#### Scenario: capture_ai payloads are not redacted (@server)
- **GIVEN** the SDK is initialized
- **WHEN** `capture_ai` is called directly with `$ai_tools` holding `{"type": "mcp", "server_label": "deploys", "authorization": "<token>"}`
- **AND** the SDK is flushed
- **THEN** the AI batch endpoint should receive that entry with `authorization` unchanged

### Requirement: The AI per-event cap follows the project's cap reported by capture

Capture sends the header `PostHog-Max-Event-Bytes`, whose value is a decimal integer number of bytes, on every response it writes for the AI route once it has identified the project, whatever the status (2xx and error statuses alike); it omits the header when the project's cap is disabled. The value is the cap capture enforces for the token. An SDK that delivers events through capture v1 and supports AI capture SHALL keep one learned cap per AI lane, unset at start, and SHALL feed it from the header of every response from the AI endpoint whatever its status, and from the `limit` of every `ai_event_too_big` entry (see **Per-event results drive what is resent and what is reported** in `capture`), through one function. The header name is read case-insensitively. A value that is not a decimal integer from 1000000 to 48000000 (for example `""`, `"12MB"`, `"-1"`, `"0"`, `"999999"`, `"48000001"` or `"1e7"`) SHALL be ignored: the previous learned value, or the starting value, stays. The floor of 1000000 bytes applies only to learned values, because a tiny reported cap would stop every AI request with nothing able to correct it; the option keeps its range of 1 to 48000000. A valid value replaces the learned cap, raising or lowering it. A response without the header changes nothing and SHALL NOT be read as "no limit". Reading the header never changes how the response itself is handled: an error status is handled exactly as before. An SDK is not required to read the header on the analytics route, which does not carry it.

The effective limit is the starting cap of 12000000 bytes, or the option where set, while no cap is learned; once a cap is learned it is the smaller of the option (where set) and the learned cap. The SDK SHALL apply the effective limit wherever it sizes AI events, and where it sizes them only at capture time it SHALL also apply it when a batch is built, so that a cap learned while events are queued covers them. An event already stripped stays stripped.

When the option is set and a newly learned cap is below it, the SDK SHALL log one warning per client that names both numbers (for example "captureAiMaxEventBytes is 48000000 bytes but this project's cap is 12000000; larger AI events lose their content") and never event content.

Client SDKs SHALL persist the learned cap with their other state, keyed by the project token, so that a relaunch starts from it, reading a persisted value through the same check as a reported one, so a value that is not an integer from 1000000 to 48000000 is ignored; `reset()` keeps it, since it belongs to the project and not the user; a client configured with a different token SHALL NOT use it. Server SDKs keep it in memory.

#### Scenario: A reported cap above the starting cap raises the limit (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and no per-event cap option
- **AND** the AI batch endpoint answers with the header "PostHog-Max-Event-Bytes" "13000000"
- **WHEN** capture_ai is called with an event whose properties serialize to 100 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event "big" whose properties, none of them content properties, serialize to 12500000 bytes
- **AND** pending captures are flushed
- **THEN** the event "big" should be received on the AI batch endpoint with its properties intact

#### Scenario: A reported cap below the starting cap lowers the limit (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key"
- **AND** the AI batch endpoint answers with the header "PostHog-Max-Event-Bytes" "5000000"
- **WHEN** capture_ai is called with an event whose properties serialize to 100 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event "big" whose properties, none of them content properties, serialize to 6000000 bytes
- **AND** pending captures are flushed
- **THEN** the event "big" should not be received on the AI batch endpoint
- **AND** the SDK should report the event as dropped locally

#### Scenario: A header on an error response updates the cap and the error is handled as before (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key"
- **AND** the AI batch endpoint answers its first request with status <status> and the header "PostHog-Max-Event-Bytes" "5000000"
- **WHEN** capture_ai is called with an event whose properties serialize to 100 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event whose properties, none of them content properties, serialize to 6000000 bytes
- **AND** pending captures are flushed
- **THEN** the first request should have been handled exactly as a <status> response without the header is
- **AND** the later event should not be received on the AI batch endpoint

  Examples:
  | status |
  | 400    |
  | 402    |
  | 503    |

#### Scenario: A malformed header is ignored (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key"
- **AND** the SDK has learned the cap 13000000 from a response
- **WHEN** the AI batch endpoint answers a request with the header "PostHog-Max-Event-Bytes" "<value>"
- **THEN** the SDK's effective limit should still be 13000000

  Examples:
  | value    |
  |          |
  | 12MB     |
  | -1       |
  | 0        |
  | 999999   |
  | 48000001 |
  | 1e7      |

#### Scenario: A cap learned from an entry's limit applies to later events (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and no per-event cap option
- **AND** the AI batch endpoint answers its first request with a "drop" entry with details "ai_event_too_big", "limit" 5000000 and "size" 6000000, and no "PostHog-Max-Event-Bytes" header
- **WHEN** capture_ai is called with an event whose properties, none of them content properties, serialize to 6000000 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event "later" whose properties, none of them content properties, serialize to 5500000 bytes
- **AND** pending captures are flushed
- **THEN** the event "later" should not be received on the AI batch endpoint
- **AND** the SDK should report the event as dropped locally

#### Scenario: A response without the header keeps the learned cap (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK has learned the cap 5000000 from a response
- **WHEN** the AI batch endpoint answers a request without the header "PostHog-Max-Event-Bytes"
- **THEN** the SDK's effective limit should still be 5000000

#### Scenario: A queued event is sized against a newly learned cap (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK is initialized with token "phc_test_key"
- **AND** capture_ai has queued an event "big" with content properties serializing to 6000000 bytes
- **WHEN** a response carrying the header "PostHog-Max-Event-Bytes" "5000000" is received
- **AND** the next batch is built
- **THEN** the event "big" should be sent without its content properties
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"

#### Scenario: The option wins over a larger learned cap (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK is initialized with a per-event cap of 2000000 bytes
- **WHEN** the SDK learns the cap 12000000 from a response
- **THEN** the SDK's effective limit should be 2000000
- **AND** the SDK should log no warning

#### Scenario: An option above the starting cap is used until a lower cap is learned, with one warning (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK is initialized with a per-event cap of 30000000 bytes
- **WHEN** capture_ai is called with an event "big" whose properties, none of them content properties, serialize to 20000000 bytes
- **AND** pending captures are flushed
- **THEN** the event "big" should be received on the AI batch endpoint with its properties intact
- **WHEN** the SDK learns the cap 12000000 from a response, and later learns it again from a second response
- **THEN** the SDK's effective limit should be 12000000
- **AND** the SDK should log exactly one warning naming 30000000 and 12000000
- **AND** the warning should not contain event content

#### Scenario: A learned cap is persisted per project token (@client)
- **GIVEN** an isolated client SDK with empty persistent storage
- **AND** the SDK is initialized with token "phc_token_a" and has learned the cap 5000000 from a response
- **WHEN** the SDK is relaunched with token "phc_token_a"
- **THEN** its effective limit should be 5000000
- **WHEN** the SDK is relaunched with token "phc_token_b"
- **THEN** its effective limit should be the starting cap 12000000

### Requirement: Streamed tool calls are assembled per call

A wrapper that assembles an OpenAI-style streamed chat completion SHALL rebuild each tool call from
its own deltas, so parallel tool calls stay separate entries in `$ai_output_choices`.
The requirement binds any SDK that ships such a wrapper, today posthog-python, posthog-js
(`@posthog/ai`) and posthog-dotnet (`PostHog.AI`), whether or not that SDK exposes `capture_ai`. An
SDK without one is conformant.

Deltas are grouped by the choice they arrive on (`choices[].index`, a missing choice index meaning
choice 0). Within a choice, each tool-call delta SHALL be routed to a call as follows, in this
order:

- A delta with a numeric `index` SHALL go to the call under that `index`, starting it if it is the
  first delta with that `index`.
- A delta with no `index` whose non-empty `id` equals the `id` of a call already being assembled
  SHALL go to that call.
- A delta with no `index` that matches no call by `id` and carries an `id` or a tool name
  (`function.name`, or a custom tool's `custom.name`) SHALL start a new call.
- Any other delta with no `index` SHALL go to the call the previous delta of that choice went to,
  and SHALL start a new call when the choice has none yet.

A call started by a delta with no `index` SHALL be kept under a key of its own that no `index` sent
later in the stream can collide with. The SDK SHALL NOT route an index-less delta by its position in
the chunk or by a counter that an `index` can also reach.

Each delta updates the call it is routed to: a non-empty `id`, tool type or tool name SHALL replace
what the call holds, and an argument fragment (`function.arguments`, or a custom tool's
`custom.input`) SHALL be appended to the call's arguments in arrival order. The assembled calls SHALL
be captured in the order they were started, in the same shape as the tool calls of a non-streamed
completion.

#### Scenario: Parallel tool calls streamed without an index stay separate (@server)
- **GIVEN** a wrapper assembling a streamed chat completion
- **WHEN** one chunk carries a tool-call delta with `id` "call_a", name "get_weather" and arguments `{"city":`
- **AND** a later chunk carries a tool-call delta with `id` "call_b", name "get_time" and arguments `{"tz":`, neither delta carrying an `index`
- **THEN** `$ai_output_choices` should hold two tool calls
- **AND** the first should keep `id` "call_a", name "get_weather" and arguments `{"city":`
- **AND** the second should keep `id` "call_b", name "get_time" and arguments `{"tz":`

#### Scenario: An argument fragment without an index or id continues the current call (@server)
- **GIVEN** a wrapper assembling a streamed chat completion whose last tool-call delta had `id` "call_b", name "get_time" and arguments `{"tz":`
- **WHEN** a chunk carries a tool-call delta with no `index`, no `id` and no name, holding arguments `"UTC"}`
- **THEN** `$ai_output_choices` should hold that call with arguments `{"tz":"UTC"}`
- **AND** no further tool call should be added

#### Scenario: Parallel tool calls streamed with neither an index nor an id stay separate (@server)
- **GIVEN** a wrapper assembling a streamed chat completion
- **WHEN** chunks carry a tool-call delta with name "get_weather", then one with arguments `{}`, then one with name "get_time", then one with arguments `{}`, none of them carrying an `index` or an `id`
- **THEN** `$ai_output_choices` should hold two tool calls, "get_weather" then "get_time"
- **AND** each should hold arguments `{}`

#### Scenario: A later index does not collide with a call started without one (@server)
- **GIVEN** a wrapper assembling a streamed chat completion whose first tool-call delta had no `index`, with `id` "call_a" and name "get_weather"
- **WHEN** a later chunk carries a tool-call delta with `index` 0, `id` "call_b" and name "get_time"
- **THEN** `$ai_output_choices` should hold two tool calls
- **AND** "get_weather" should keep `id` "call_a"

#### Scenario: Deltas with an explicit index are grouped by it (@server)
- **GIVEN** a wrapper assembling a streamed chat completion
- **WHEN** chunks carry tool-call deltas with `index` 0 and `index` 1 interleaved, each opening with an `id` and a name and continuing with argument fragments
- **THEN** `$ai_output_choices` should hold one tool call per `index`
- **AND** each call's arguments should be its own fragments concatenated in arrival order
