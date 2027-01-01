# Capture Exception Specification

## Purpose

`capture-exception` records a **handled exception/error event** as PostHog error-tracking data.

It exists for cases where application code catches an error but still wants to report it to PostHog in the same `$exception` format used by the SDKs' error-tracking systems.

## Applicability

`both` — this contract applies to client and server SDKs that expose manual exception reporting. Client SDKs may use ambient device/user/session context; server SDKs may accept an explicit distinct ID using their existing public signature.

## Public signatures

### Canonical client signature

```ts
captureException(
  error: unknown,
  properties?: Record<string, JsonValue>,
): void | CaptureResult
```

### Node server signature

```ts
captureException(
  error: unknown,
  distinctId?: string,
  additionalProperties?: Record<string | number, any>,
  uuid?: EventMessage['uuid'],
  flags?: FeatureFlagEvaluations,
): void
```

The explicit distinct ID selects the event identity. Omitting it retains the SDK's normal identity resolution. Server SDKs may adapt argument names and return types to their public APIs.

### Surface variants

- **posthog-node:** `captureException(error, distinctId?, additionalProperties?, uuid?, flags?) => void`
- **posthog-js browser:** `captureException(error, additionalProperties?) => CaptureResult | undefined`
- **flutter:** `captureException({ error, stackTrace?, properties? }) => Future<void>`
- **react-native:** `captureException(error, additionalProperties = {}) => void`
- **iOS:**
  - `captureException(_ error: Error, properties?: [String: Any] = nil)`
  - `captureException(_ exception: NSException, properties?: [String: Any] = nil)`
- **Android:** `captureException(throwable: Throwable, properties: Map<String, Any>? = null) => void`
- **Unity:** `CaptureException(Exception exception, Dictionary<string, object> properties = null) => void`

## Behavior

1. **Guard / no-op if unavailable.** Disabled, uninitialized, or opted-out SDK instances do nothing.
2. **Accept a handled exception-like input plus optional event properties.**
3. **Normalize the input into PostHog exception properties.** The SDK converts the supplied error/exception into its error-tracking payload format. The canonical exception type and message live on the primary `$exception_list[0].type` / `$exception_list[0].value` entry, alongside handled metadata, stack trace information, and other structured exception data. Legacy top-level `$exception_type` / `$exception_message` properties are not required for standard capture paths; SDKs that still emit them for compatibility MUST treat `$exception_list` as the source of truth. When the input already carries stack trace information, normalization preserves it rather than discarding it for a synthesized stack (see "Stack trace preservation over synthesis").
4. **Mark the exception as handled.** This public manual-capture API represents caught/handled failures, not uncaught crashes.
5. **Merge caller-supplied properties into the `$exception` payload.** The final precedence of generated vs caller-supplied keys is implementation-specific, but both sources contribute to the event payload.
6. **Send a `$exception` event through the normal capture/error-reporting pipeline.** The event is then enriched and delivered using the SDK's usual distinct-id, session, batching, and transport behavior.
7. **Avoid crashing the host app while reporting.** SDK-internal coercion/reporting failures are generally logged or swallowed rather than rethrown.

## State & lifecycle

### State read

- SDK enabled / initialization state
- opt-out state where enforced by the SDK
- current ambient distinct id / anonymous id
- current session state
- error-tracking configuration/state

### State written

- queued `$exception` event payload
- normal capture-pipeline side effects such as queue/batch mutation
- implementation-specific error-tracking bookkeeping (for example debounce timestamps or suppression checks)

### Lifecycle behavior

- Each call produces one handled exception-report attempt.
- This API does not change identity, consent, or feature-flag state.
- Standard batching, retry, flush, and shutdown behavior applies after the exception event is handed to the capture pipeline.

## Error handling

- This API should not throw in normal operation.
- Disabled or unavailable SDKs no-op.
- Invalid or null exception inputs are ignored or logged.
- Exception-coercion failures are typically swallowed/logged so reporting an exception does not itself crash the app.
- Some SDKs may drop the event before capture when local suppression/error-tracking rules say it should not be sent.

## Concurrency & ordering guarantees

- `capture-exception(...)` participates in the same ordering guarantees as ordinary capture/event submission within each SDK.
- Concurrent exception captures are serialized by the SDK's underlying capture/queueing infrastructure.
- No stronger ordering guarantees are provided beyond the SDK's normal batching/queue semantics.

## Interactions

- **`capture`** — manual exception capture ultimately emits a `$exception` event through the standard event pipeline.
- **Error-tracking processors/builders** — these convert raw errors/exceptions into the structured PostHog exception property format.
- **Event batcher / retry queue** — `$exception` events are delivered through the same batching/retry infrastructure as other events.
- **Autocaptured exception systems** — this is the manual companion to automatic exception capture; both typically produce the same event family.

## Requirements

### Requirement: Canonical capture-exception behavior

The SDK SHALL implement the canonical `capture-exception` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

The canonical exception type and message for a standard captured exception SHALL be represented by the primary exception entry at `$exception_list[0].type` and `$exception_list[0].value`. Legacy top-level `$exception_type` and `$exception_message` properties are not required for standard capture paths. SDKs MAY continue to emit them for compatibility, but SDKs and consumers MUST treat `$exception_list` as the source of truth when it is present.

#### Scenario: Capturing a handled exception emits an exception event (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the test exception has stack information
- **WHEN** capture exception is called for an exception with type "TypeError" and message "boom"
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued event's exception list should have "TypeError" at index 0
- **AND** the enqueued event's primary exception message should be "boom"
- **AND** the enqueued event should include exception stack information

#### Scenario: Exception capture includes caller properties (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** capture exception is called with properties:
  | property | value      |
  | handled  | true       |
  | area     | checkout   |
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued event properties should include:
  | property | value    |
  | handled  | true     |
  | area     | checkout |

#### Scenario: Exception capture normalizes non-standard thrown values (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** capture exception is called with a non-standard thrown value
- **THEN** the call should not throw
- **AND** one event named "$exception" should be enqueued
- **AND** the enqueued event should include a normalized exception message

### Requirement: Stack frame ordering

Within each `$exception_list[].stacktrace.frames` array, the SDK SHALL order frames bottom-up:
`frames[0]` MUST be the outermost frame (the entry point — the oldest call) and the last
element MUST be the innermost frame (the crash site). SDKs whose runtime yields
innermost-first (crash-first) stacks MUST reverse the frames before building the payload.

> Note (non-normative): bottom-up matches the majority of PostHog's current event volume and
> is the order the ingestion pipeline's fingerprinting and inline-frame expansion assume.
> Wire order is not display order: the product UI renders from this canonical storage order
> and applies its own display policy (most recent call first by default, for every platform).
> SDKs never reorder frames for display reasons.

#### Scenario: Frames are ordered entry point first, crash site last (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the test exception is raised through the call chain "main" → "handler" → "boom"
- **WHEN** capture exception is called for the exception
- **THEN** one event named "$exception" should be enqueued
- **AND** the first frame of the enqueued exception's stacktrace should reference "main"
- **AND** the last frame of the enqueued exception's stacktrace should reference "boom"

#### Scenario: Crash-first runtime stacks are reversed before sending (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the platform runtime reports exception stacks innermost-first (crash site first)
- **WHEN** capture exception is called for an exception with stack information
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued exception's stacktrace frames should be in the reverse of the runtime
  order, with the crash site as the last frame

### Requirement: Exception list ordering

The SDK SHALL order `$exception_list` outermost-first: `$exception_list[0]` MUST be the
exception the SDK caught (the outermost/wrapping exception), and each cause/inner/wrapped
exception MUST be appended after its wrapper in unwrap order, so the root cause is the last
element. SDKs on platforms without exception chaining SHALL send a single-element list.

#### Scenario: Chained exceptions are listed caught-first, root cause last (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the test exception "WrapperError" wraps a cause "RootError"
- **WHEN** capture exception is called for the caught "WrapperError"
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued event's exception list should have "WrapperError" at index 0
- **AND** the enqueued event's exception list should have "RootError" as the last element

#### Scenario: Platforms without exception chaining send a single-element list (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the platform has no exception cause/chain concept
- **WHEN** capture exception is called for an exception
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued event's exception list should contain exactly one exception

### Requirement: Source context line ordering

For SDKs that attach source context to stack frames, each frame's context SHALL use the fields
`context_line` (string — the frame's own source line), `pre_context` (array of strings — lines
before the frame's line), and `post_context` (array of strings — lines after the frame's
line). Both arrays MUST be in file order (ascending line numbers): `pre_context[0]` is the
furthest line before the frame's line and the last element of `pre_context` is the line
immediately above `context_line`; `post_context[0]` is the line immediately after
`context_line` and the last element of `post_context` is the furthest line after. Source
context is OPTIONAL per frame; SDKs that do not capture source context omit these fields. The
RECOMMENDED window is 5 lines on each side; receivers MAY truncate longer windows (the
ingestion pipeline caps at 10 per side).

#### Scenario: Context arrays are in ascending file order (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the SDK attaches source context with a 5-line window
- **WHEN** capture exception is called for an exception raised at line 40 of a source file
- **THEN** one event named "$exception" should be enqueued
- **AND** the crash-site frame's "context_line" should be the source line 40
- **AND** the crash-site frame's "pre_context" should be source lines 35 through 39 in
  ascending order
- **AND** the crash-site frame's "post_context" should be source lines 41 through 45 in
  ascending order

#### Scenario: Frames without source context are valid (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the SDK does not capture source context
- **WHEN** capture exception is called for an exception with stack information
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued exception's stacktrace frames should omit "context_line",
  "pre_context", and "post_context"

### Requirement: Stack trace preservation over synthesis

When the supplied error-like input already carries stack trace information (for example an `Error` instance with a native stack, or an object with an existing `stack`/`stacktrace` string), the SDK SHALL preserve and use that existing stack when building the exception payload's `stacktrace.frames`, rather than discarding it in favor of a stack synthesized from other available metadata (such as the message or a source location). Synthesizing frames from location metadata is appropriate only when the input carries no genuine stack trace.

#### Scenario: An existing stack trace is preserved, not replaced by a synthesized one (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the test exception is an error-like object with a message and a pre-existing
  multi-frame stack trace string
- **WHEN** capture exception is called for the exception
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued exception's stacktrace frames should reflect the pre-existing stack
  trace, not a synthesized single-frame stack

### Requirement: A frame the SDK cannot normalize does not cost the stack trace

When the SDK turns a stack trace into `$exception_list[].stacktrace.frames`, a frame field it
cannot normalize SHALL NOT cost the frame, the other frames, or the stack trace. Normalizing
covers every transform the SDK applies to a field it has already read — percent-decoding a file
name, deriving a module, reading a line or column number, resolving a path. When a transform
fails, the SDK SHALL keep the field's value as written (or omit that one field where the contract
allows it) and SHALL keep every frame it parsed.

Percent-decoding is the known case: a `file://` URL is percent-encoded and SHALL be decoded, while
a plain filesystem path may contain a literal `%` that is not an escape. The SDK SHALL NOT let a
decoding failure on such a path remove the frame or the stack.

A failure while building one `$exception_list` entry SHALL NOT remove another entry, its
`stacktrace`, or its frames: the entry whose stack could not be parsed loses only its own
`stacktrace`, and the event SHALL still be captured under "Canonical capture-exception behavior".

This requirement does not change frame order ("Stack frame ordering"), entry order ("Exception
list ordering"), or the preference for an existing stack over a synthesized one ("Stack trace
preservation over synthesis"). It does not require the SDK to repair an unparseable stack line; a
line that matches no frame pattern is still skipped as before.

Reference: posthog-js `nodeStackLineParser` decodes a frame's file name and falls back to the name
as written when `decodeURI` throws (`packages/core/src/error-tracking/parsers/node.ts`), and
`ErrorPropertiesBuilder.parseStacktrace` contains a stack parse failure so the event and the other
`$exception_list` entries survive.

#### Scenario: A literal percent sign in a file path keeps the frames (@both)
- **GIVEN** an initialized SDK with a valid distinct id
- **AND** an error whose stack has a frame with the plain filesystem path "/srv/app/100%/handler.js"
  and a second frame with an ordinary path
- **WHEN** capture exception is called for the error
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued exception's stacktrace should hold both frames
- **AND** the first frame's "filename" should be "/srv/app/100%/handler.js" as written

#### Scenario: A percent-encoded file URL is still decoded (@both)
- **GIVEN** an initialized SDK with a valid distinct id
- **AND** an error whose stack has a frame with the file URL "file:///srv/my%20app/handler.js"
- **WHEN** capture exception is called for the error
- **THEN** one event named "$exception" should be enqueued
- **AND** that frame's "filename" should be the decoded "/srv/my app/handler.js"

#### Scenario: One entry's unparseable stack leaves the other entries alone (@both)
- **GIVEN** an initialized SDK with a valid distinct id
- **AND** an error that carries a second error (a cause, a child, or an aggregate member) whose
  stack the SDK cannot parse, alongside a sibling error whose stack it can
- **WHEN** capture exception is called for the outer error
- **THEN** one event named "$exception" should be enqueued
- **AND** the event's "$exception_list" should still hold an entry for every error
- **AND** the sibling entry should keep its stacktrace frames

### Requirement: Synthesized stacks stop at the application call site

When the SDK synthesizes a current stack for an exception — the case `exception-event-metadata` marks with `mechanism.synthetic` equal to `true` — that stack SHALL end at the application frame that called the public exception-capture API. In the canonical bottom-up order defined by "Stack frame ordering", the last frame SHALL be the application call site, and the SDK's own capture-path frames SHALL NOT follow it. This holds in every build configuration the SDK supports, including a stripped build, an optimized build that inlines the capture path, and a build that links the SDK statically into the application. A compiled or native SDK MUST NOT rely on a fixed frame count or on its own binary carrying a distinct name, because inlining and static linking change both. A language-bridge frame that sits between the caller and the SDK and that the SDK cannot identify at runtime MAY remain; the SDK SHALL remove it when it can identify it.

This requirement does not change stacks taken from a runtime exception, traceback, or crash
report: those keep their own frames under "Stack trace preservation over synthesis". It does not
change frame order, which "Stack frame ordering" defines.

Known gap: posthog-js (browser, `@posthog/node` and react-native) builds its synthetic `Error`
inside its own capture method and skips only the message line, so that method's frame (and on
react-native, `captureExceptionInternal` as well) stays at the end of a synthesized stack.

#### Scenario: A synthesized stack ends at the caller (@both)
- **GIVEN** an initialized SDK with a valid distinct id
- **AND** an application function that calls the public exception-capture API with an input that
  carries no usable stack
- **WHEN** that application function is called
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued exception's `mechanism.synthetic` should be `true`
- **AND** the last frame of the enqueued exception's stacktrace should reference that application
  function
- **AND** no frame of the enqueued exception's stacktrace should reference the SDK's
  exception-capture internals

#### Scenario: A convenience overload does not add an SDK frame (@both)
- **GIVEN** an initialized SDK with a valid distinct id
- **AND** the SDK exposes more than one public exception-capture entry point for the same input
- **AND** an application function that calls one of them with an input that carries no usable stack
- **WHEN** that application function is called
- **THEN** one event named "$exception" should be enqueued
- **AND** the last frame of the enqueued exception's stacktrace should reference that application
  function, with no additional frame contributed by one entry point delegating to another

### Requirement: Exception capture drops null-valued custom object properties

`capture_exception` / `captureException` SHALL follow capture's "Capture drops null-valued object properties" requirement for caller-supplied additional custom event properties, including nested objects and objects inside arrays. Null array elements SHALL retain their positions. This MUST NOT change exception-input validation or field-specific rules for SDK-owned exception metadata.

#### Scenario: Exception capture drops null-valued custom properties on the wire (@both @null_property_omission_capable)
- **GIVEN** an initialized SDK with a valid distinct id and no property-changing hooks or filters
- **AND** a valid handled exception
- **WHEN** capture exception is called for the exception with additional custom properties represented by JSON `{"test":null,"nested":{"drop":null},"items":["1",null,2]}`
- **AND** the SDK is flushed
- **THEN** one "$exception" event should be received
- **AND** its custom properties should equal JSON `{"nested":{},"items":["1",null,2]}`
- **AND** the event should still include its SDK-generated exception data

### Requirement: Server manual exception delivery

For a server SDK exposing manual exception capture, reporting a valid native handled exception with an explicit distinct ID SHALL participate in the SDK's normal capture pipeline. After a public flush completes successfully against a healthy receiver, the receiver SHALL have exactly one corresponding `$exception` event.

The event SHALL retain the supplied distinct ID. Its primary `$exception_list[0]` entry SHALL contain the native exception type and message, `mechanism.handled` equal to the JSON boolean `true`, and a nonempty `stacktrace.frames` array when the native fixture has a stack. Supplied scalar and nested JSON properties SHALL contribute to the payload under the existing capture serialization contract. Properties MAY be omitted without preventing exception delivery.

#### Scenario: Server exception capture delivers a native handled exception with caller properties
- **GIVEN** an isolated SDK instance
- **AND** the SDK is initialized with token "test-token" and flush threshold 20
- **WHEN** capture exception is called with JSON arguments:
  ```json
  {"error":{"type":"TypeError","message":"boom"},"distinct_id":"exception-user","properties":{"area":"checkout","retryable":false,"attempt":0,"context":{"operation":"charge","codes":[1,2],"success":false}}}
  ```
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** the first request should contain exactly 1 parsed events
- **AND** the first received event field "event" should equal "$exception"
- **AND** the first received event field "distinct_id" should equal "exception-user"
- **AND** the first received event's primary exception should have type "TypeError" and message "boom"
- **AND** the first received event's primary exception should be handled
- **AND** the first received event's primary exception should have stack frames
- **AND** the first received event property "area" should equal "checkout"
- **AND** the first received event property "retryable" should equal JSON false
- **AND** the first received event property "attempt" should equal JSON 0
- **AND** the first received event property "context" should equal JSON {"operation":"charge","codes":[1,2],"success":false}

#### Scenario: Server exception capture delivers a native handled exception without caller properties
- **GIVEN** an isolated SDK instance
- **AND** the SDK is initialized with token "test-token" and flush threshold 20
- **WHEN** capture exception is called with JSON arguments:
  ```json
  {"error":{"type":"TypeError","message":"boom without properties"},"distinct_id":"exception-user-no-properties"}
  ```
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** the first request should contain exactly 1 parsed events
- **AND** the first received event field "event" should equal "$exception"
- **AND** the first received event field "distinct_id" should equal "exception-user-no-properties"
- **AND** the first received event's primary exception should have type "TypeError" and message "boom without properties"
- **AND** the first received event's primary exception should be handled
- **AND** the first received event's primary exception should have stack frames

### Requirement: Ignored exception types

Where an SDK exposes an option that drops `$exception` events by exception type, it SHALL honor
the rules below (`errorTrackingConfig.ignoredExceptionTypes` on posthog-ios and posthog-android).
The option is optional: an SDK that does not expose it is conformant.

Where the option exists:

- It SHALL default to empty, so a default-configured SDK drops nothing.
- A non-empty list SHALL drop the matching `$exception` event before it enters the capture
  pipeline, on **every** path that produces one: manual `capture-exception`, exception
  autocapture and crash reports, and `$exception` events handed to the generic capture API (how
  wrapper SDKs such as the React Native and Flutter bridges report errors).
- Dropping SHALL be silent apart from a debug log, and SHALL NOT throw.
- Matching SHALL consider every exception in the chain (every `$exception_list` entry, or every
  link of the cause chain the SDK would serialize), not only the outermost one.
- Where the SDK compares identifiers as strings, the comparison SHALL be case-sensitive. Matching a
  live error object against a platform type (posthog-android's `Class` list) has no case to compare.
- The identifier matched on is platform-idiomatic, and the SDK SHALL document which form it
  accepts. An SDK holding the live error object MAY match the platform error type, in which case
  a subtype of a listed type matches (posthog-android: `Class.isInstance` across the cause chain).
  An SDK matching the serialized payload SHALL compare each `$exception_list[*].type` for exact
  equality in its documented form: posthog-ios compares the bare `type`; posthog-android rejoins
  `module` and `type` into the qualified class name for events handed to the generic capture API.

#### Scenario: default configuration drops nothing
- **GIVEN** an SDK configured with defaults
- **WHEN** the app captures any exception
- **THEN** the ignore list is empty and an `$exception` event is captured

#### Scenario: a listed type is dropped
- **GIVEN** the ignore list contains `MyNoisyError`
- **WHEN** the app calls `captureException(MyNoisyError("boom"))`
- **THEN** no `$exception` event enters the capture pipeline

#### Scenario: a listed type nested in the chain is dropped
- **GIVEN** the ignore list contains `MyNoisyError`
- **WHEN** an exception whose cause chain contains `MyNoisyError` is captured
- **THEN** no `$exception` event enters the capture pipeline

#### Scenario: an externally built exception event is dropped
- **GIVEN** the ignore list contains `MyNoisyError`
- **WHEN** a wrapper SDK calls the generic capture API with `$exception` and an `$exception_list`
  entry whose `type` is `MyNoisyError`
- **THEN** no `$exception` event enters the capture pipeline

#### Scenario: a qualified type is matched in the SDK's documented form
- **GIVEN** an SDK that documents its identifiers as qualified class names and an ignore list
  containing `com.example.MyNoisyError`
- **WHEN** an `$exception` event whose `$exception_list` entry has `module` `com.example` and
  `type` `MyNoisyError` is handed to the generic capture API
- **THEN** no `$exception` event enters the capture pipeline

#### Scenario: string identifiers are matched case-sensitively
- **GIVEN** an SDK that matches identifiers as strings and an ignore list containing
  `mynoisyerror`
- **WHEN** an `$exception` event whose `$exception_list` entry has `type` `MyNoisyError` is
  captured
- **THEN** the `$exception` event is captured

### Requirement: Fatal exception payloads keep their exception data

A separate fatal-path exception serializer SHALL emit the same SDK-owned exception data as the
handled path would for the same exception: every `$exception_list` entry it was given, each with
its `stacktrace` and frames. Capture-boundary metadata that `exception-event-metadata` sets
per boundary, such as the outermost `mechanism.handled` and `mechanism.type`, is not part of this
parity and follows that capability. This applies where an SDK builds the `$exception` event for a
fatal or crash boundary through a different serializer than the one handled exceptions go through —
typically a size-bounded, strictly JSON-safe payload handed to a native layer that persists it
synchronously inside the dying process.

An optional field whose value is unset SHALL be omitted from the serialized event, the way JSON
serialization omits an absent object member. It SHALL NOT make its containing object
unserializable, and SHALL NOT cause that object or any object containing it — the frame, the
`stacktrace`, or the `$exception_list` entry — to be dropped. A stack frame's `chunk_id` is the
common case: it is unset for any frame whose file has no chunk ID, and such a frame SHALL still be
serialized, without `chunk_id`.

Where the serializer enforces a size budget, `$exception_list` SHOULD be budgeted separately from
caller-supplied custom properties, so a large property set cannot evict the exception data.
Truncating within the exception data to fit that budget — dropping trailing frames, trailing chained
`$exception_list` entries under the limits in `exception-event-metadata`, or a `stacktrace` that
alone exceeds the budget — stays allowed; the rules above forbid dropping data only for being
unset, not for size.

#### Scenario: An unset optional frame field does not drop the stack trace
- **GIVEN** an SDK whose fatal path serializes the exception payload separately
- **AND** a fatal exception whose stack has a frame with no chunk ID
- **WHEN** the fatal `$exception` event is built
- **THEN** the event's `$exception_list` entry retains its `stacktrace` with every frame
- **AND** the frame with no chunk ID carries no `chunk_id` key on the wire

#### Scenario: The fatal path reports the same exception data as the handled path
- **GIVEN** an SDK whose fatal path serializes the exception payload separately
- **WHEN** the same exception is reported once as fatal and once as handled
- **THEN** both `$exception` events carry the same `$exception_list` entries, each with its
  `stacktrace` and frames, apart from the outermost entry's boundary-specific `mechanism` fields
- **AND** neither event is delivered with only `type`, `value` and `mechanism`

#### Scenario: Custom properties cannot evict the exception data
- **GIVEN** an SDK whose fatal payload is bounded by a size budget
- **AND** caller-supplied custom properties large enough to fill that budget on their own
- **WHEN** the fatal `$exception` event is built
- **THEN** the `$exception_list` entries are retained
- **AND** the custom properties are the data dropped to stay within the budget
