# Logs Specification

## Purpose

The logs capability lets an application emit **structured log records** through the PostHog SDK.
The SDK enriches each record with context (distinct id, session, feature flags, and platform
signals such as screen or URL), buffers it (persisted to durable storage where the platform
allows), and periodically **batches** and ships records to PostHog's ingestion endpoint as
**OpenTelemetry Logs (OTLP/HTTP) JSON**.

This spec is the platform-agnostic **contract** every PostHog SDK's logs implementation MUST
satisfy so that all SDKs stay on par. It is derived from the shipped Android, iOS, React Native,
and JavaScript/Web implementations plus the Rust `capture-logs` ingestion service. Each
behavior here is the **canonical** choice; where existing SDKs diverge, this spec states the
winner. Where a platform legitimately must deviate (lifecycle model, storage primitives, gzip
availability), the requirement notes the allowed variation explicitly.

Logs is a **separate pipeline** from analytics events (`capture`) and from session replay: its
own queue, its own endpoint (`/i/v1/logs`), and its own flush timer.
On client SDKs, `optOut()` discards pending and retrying log batches alongside other SDK queues
(see `opt-in`).
## Requirements
### Requirement: Public capture API

The SDK SHALL expose two equivalent entry points: a `captureLog` method accepting a `body`
(message string, required) plus optional `level`, `attributes`, `trace_id`, `span_id`, and
`trace_flags`; and a `logger` facade with one helper per severity (`trace`, `debug`, `info`,
`warn`, `error`, `fatal`), each taking `(body, attributes?)`. Both SHALL route through the same
capture path. A `captureLog` call with no `level` SHALL default to `info`.

#### Scenario: captureLog with explicit level
- **WHEN** the app calls `captureLog({ body: "checkout failed", level: "error" })`
- **THEN** one log record is enqueued with severityNumber 17 and body "checkout failed"

#### Scenario: logger helper delegates to captureLog
- **WHEN** the app calls `logger.info("ready", { region: "us" })`
- **THEN** the SDK enqueues a record equivalent to `captureLog({ body: "ready", level: "info", attributes: { region: "us" } })`

#### Scenario: missing level defaults to info
- **WHEN** the app calls `captureLog({ body: "hello" })` with no level
- **THEN** the record has severityNumber 9 (`INFO`)

#### Scenario: logger called before the SDK is ready
- **WHEN** a `logger` helper is called before the SDK has finished initializing
- **THEN** the call no-ops safely and does not throw

### Requirement: Capture-time gating

A `captureLog` call SHALL be **silently dropped** (never throwing) when any gate fails. The gates
SHALL be evaluated in this order: (1) SDK not enabled/initialized, (2) user opted out, (3) body
empty or whitespace-only, (4) `beforeSend` returned `null`, blanked the body, or threw, (5) rate
cap for the current window exceeded. There SHALL be no per-call "logs enabled" config flag and no
remote gate on `captureLog`.

#### Scenario: opted-out user drops the log
- **GIVEN** the user has opted out of capture
- **WHEN** `captureLog({ body: "x" })` is called
- **THEN** no record is enqueued and no error is thrown

#### Scenario: whitespace-only body is dropped
- **WHEN** `captureLog({ body: "   " })` is called
- **THEN** the body is treated as empty and the record is dropped

#### Scenario: gates short-circuit in order
- **GIVEN** the SDK is disabled
- **WHEN** `captureLog` is called
- **THEN** the SDK returns before evaluating `beforeSend` or the rate cap

### Requirement: Severity mapping

The SDK SHALL map the six levels to OpenTelemetry severity numbers exactly: `trace`=1, `debug`=5,
`info`=9, `warn`=13, `error`=17, `fatal`=21. An unknown or missing level SHALL map to `info` (9).
The SDK SHALL always send a positive `severityNumber`. The canonical `severityText` is UPPERCASE,
but casing is not significant for correctness because the server lowercases the text and recomputes
it from `severityNumber` whenever the number is greater than 0.

#### Scenario: each level maps to its number
- **WHEN** a `warn` log is captured
- **THEN** the record has severityNumber 13 and severityText "WARN"

#### Scenario: unknown level falls back to info
- **WHEN** a log is captured with a level the SDK does not recognize
- **THEN** the record has severityNumber 9 (`INFO`)

#### Scenario: severityNumber is authoritative
- **GIVEN** a record with severityNumber 17 and severityText "info"
- **WHEN** the server ingests it
- **THEN** the server derives the final text from the number (17 → "error") and the client text is ignored

### Requirement: Log record data model

Each queued log SHALL become one OTLP `logRecord` with: `timeUnixNano` and
`observedTimeUnixNano` as **string** nanosecond timestamps; `severityNumber`; `severityText`;
`body` wrapped as an OTLP `AnyValue`; `attributes` as an OTLP key/value list; and optional
`traceId`, `spanId`, and `flags`. `timeUnixNano` SHALL be captured at `captureLog` time (not flush
time). The client SHALL set `observedTimeUnixNano` equal to `timeUnixNano`. The `trace_flags`
input SHALL be emitted on the wire as `flags`. `traceId`/`spanId` SHALL be omitted when absent.

#### Scenario: timestamp captured at call time
- **GIVEN** a log captured at T1 and flushed at T2
- **WHEN** the OTLP record is built
- **THEN** `timeUnixNano` reflects T1, not T2

#### Scenario: trace_flags renamed to flags
- **WHEN** a log is captured with `trace_flags: 0` explicitly
- **THEN** the wire record includes `"flags": 0`
- **AND** when `trace_flags` is not provided, `flags` is omitted

#### Scenario: absent trace ids omitted
- **WHEN** a log is captured with no `trace_id`
- **THEN** the wire record omits the `traceId` field entirely

### Requirement: Monotonic capture timestamps

The SDK SHALL generate `timeUnixNano` from the wall clock at millisecond precision or finer,
emitted as a string. An SDK whose platform clock is finer than a millisecond MAY keep that
precision instead of truncating to `current_unix_millis * 1_000_000`.

The SDK SHOULD keep timestamps strictly increasing across the records it captures, with each
record at least **1 µs** (1,000 ns) after the previous one: `max(clockNanos, previous + 1_000)`.
PostHog stores log timestamps with microsecond precision, so a smaller step is discarded on
ingestion and records captured in the same microsecond lose their order.

#### Scenario: two logs in the same millisecond
- **WHEN** two logs are captured within the same wall-clock millisecond
- **THEN** the second record's `timeUnixNano` is at least 1,000 greater than the first

#### Scenario: sub-millisecond clock
- **GIVEN** a platform clock with microsecond precision
- **WHEN** a log is captured at 1700000000000.123 ms
- **THEN** `timeUnixNano` MAY be `"1700000000000123000"` rather than `"1700000000000000000"`

### Requirement: Attribute value encoding

Every attribute value and the `body` SHALL be encoded as an OTLP `AnyValue` by runtime type: string
→ `stringValue`; boolean → `boolValue`; integer → `intValue` as a **stringified int64**;
float/double → `doubleValue`; non-finite float (`NaN`/`±Inf`) → `stringValue` ("NaN"/"Infinity"/
"-Infinity"); array → `arrayValue` (recursive); map/object → `kvlistValue` (recursive). A `null` or
`undefined` value SHALL cause the entire key to be omitted. So SHALL an empty key, with a debug
warning — OTLP requires a non-empty key, and the service stores one verbatim as a nameless attribute
nothing can filter on. The canonical integer encoding is the stringified form even though the server
also accepts a JSON number.

#### Scenario: integer encoded as string
- **WHEN** an attribute value is the integer 4999
- **THEN** it is encoded as `{ "intValue": "4999" }`

#### Scenario: nested object as kvlistValue
- **WHEN** an attribute value is `{ inner: 1 }`
- **THEN** it is encoded as `{ "kvlistValue": { "values": [ { "key": "inner", "value": { "intValue": "1" } } ] } }`

#### Scenario: non-finite number as string
- **WHEN** an attribute value is `NaN`
- **THEN** it is encoded as `{ "stringValue": "NaN" }`

#### Scenario: null value drops the key
- **WHEN** an attribute value is `null`
- **THEN** that attribute key does not appear in the record

#### Scenario: empty key dropped
- **WHEN** an attribute has the key `""`
- **THEN** that key does not appear in the record and the log is still sent

### Requirement: Auto-captured context attributes

At capture time the SDK SHALL enrich each record with available context, using these exact wire
keys: `posthogDistinctId`, `sessionId`, `feature_flags` (array of active flag keys), and the
platform-specific `screen.name` / `app.state` (mobile) or `url.full` (web). This context SHALL be
a snapshot frozen at capture time, not re-read at flush time. A key SHALL be omitted when its value
is absent or empty (no empty-string emission). On key collision, user-supplied `attributes` SHALL
win over auto-context.

#### Scenario: context snapshot is frozen at capture
- **GIVEN** a log captured while distinct id is "a"
- **WHEN** distinct id changes to "b" before the batch is sent
- **THEN** the record retains `posthogDistinctId` = "a"

#### Scenario: absent session id omits the key
- **WHEN** a log is captured with no active session
- **THEN** the record contains no `sessionId` attribute

#### Scenario: user attribute overrides auto-context
- **WHEN** a log supplies `attributes: { sessionId: "custom" }`
- **THEN** the record's `sessionId` is "custom"

### Requirement: Resource and scope

The OTLP envelope SHALL carry **resource** attributes describing the producing service
(`service.name`, optional `service.version`, optional `deployment.environment`,
`telemetry.sdk.name`, `telemetry.sdk.version`, `os.name`, `os.version`) plus any user-supplied
`resourceAttributes`, and a **scope** of `{ name, version }` identifying the SDK. On key collision,
SDK-managed identity keys (`service.*`, `telemetry.sdk.*`) SHALL win over user `resourceAttributes`
so users cannot clobber identity keys. The SDK SHALL emit `telemetry.sdk.name` and
`telemetry.sdk.version`, and SHALL always emit `service.name` — even when a `resourceAttributes`
value is too large to encode in full: the SDK-set identity keys are encoded on a budget of their
own, after the user's attributes, so a user value that exhausts the encoder's traversal budget
cannot cost the resource its `service.name`.

#### Scenario: SDK identity keys protected
- **WHEN** a user sets `resourceAttributes: { "service.name": "evil" }` and the SDK resolves `service.name` to "checkout"
- **THEN** the emitted `service.name` is "checkout"

#### Scenario: scope identifies the SDK
- **WHEN** an iOS SDK at version 3.58.0 builds a payload
- **THEN** the scope is `{ "name": "posthog-ios", "version": "3.58.0" }`

#### Scenario: an oversized resource attribute does not cost service.name
- **GIVEN** `resourceAttributes` holding a value too large for the encoder to walk in full
- **WHEN** the envelope is built
- **THEN** it still carries `service.name` and `telemetry.sdk.*`

### Requirement: HTTP transport

The SDK SHALL POST batches to `{host}/i/v1/logs?token={projectApiKey}`, where `host` is the
configured ingestion host with any trailing slash stripped and the token is URL-encoded in the
`token` query parameter. The request SHALL use method POST with `Content-Type: application/json`.
A successful response is HTTP 200 with body `{}`; the SDK SHALL treat any 2xx as success.

#### Scenario: endpoint and auth
- **WHEN** the SDK flushes with host `https://us.i.posthog.com` and key `phc_abc`
- **THEN** it POSTs to `https://us.i.posthog.com/i/v1/logs?token=phc_abc`

#### Scenario: success response
- **WHEN** the server returns HTTP 200 with body `{}`
- **THEN** the SDK removes the sent records from the queue

### Requirement: Payload envelope

A single batch SHALL produce exactly one `resourceLogs` entry containing exactly one `scopeLogs`
entry containing N `logRecords`.

#### Scenario: one batch one envelope
- **WHEN** a batch of 20 records is assembled
- **THEN** the payload has one `resourceLogs[0].scopeLogs[0].logRecords` array of length 20

### Requirement: Compression

The SDK SHALL gzip the JSON body by default and signal it either with a `Content-Encoding: gzip`
header on a gzipped body (preferred) or with a `?compression=gzip-js` / `?compression=gzip` query
parameter that the server translates into `Content-Encoding: gzip`. When gzip is unavailable on the
platform, the SDK SHALL send raw JSON with no `Content-Encoding`. When the application turns
compression off through the client-wide option in `http-client`, the SDK SHALL also send raw JSON
with no `Content-Encoding`. There SHALL be no size threshold for compression.

#### Scenario: gzipped with header
- **WHEN** a platform with gzip support flushes
- **THEN** the body is gzipped and sent with `Content-Encoding: gzip`

#### Scenario: gzip unavailable
- **GIVEN** a platform with no gzip primitive available
- **WHEN** the SDK flushes
- **THEN** it sends raw JSON with no `Content-Encoding` header

#### Scenario: compression turned off
- **GIVEN** the application turned compression off through the `http-client` option
- **WHEN** the SDK flushes
- **THEN** it sends raw JSON with no `Content-Encoding` header

### Requirement: Configuration knobs

The SDK SHALL expose a `logs` configuration object with: flush interval, flush threshold, max
queue/buffer size, max records per POST, rate-cap max-logs, rate-cap window, `serviceName`,
`serviceVersion`, `environment`, `resourceAttributes`, and `beforeSend`. Defaults MAY differ by
platform (e.g. mobile uses a longer flush interval and tighter rate cap to respect cellular radio
and battery) but each SDK SHALL choose deliberate, documented defaults.

#### Scenario: per-platform defaults are deliberate
- **WHEN** a new SDK is implemented
- **THEN** it documents its chosen flush interval, buffer size, and rate cap rather than copying another platform's numbers blindly

### Requirement: Persistent queue

The SDK SHALL persist queued records to durable storage keyed per project so logs survive app
restarts/crashes (the in-memory-only web buffer is the documented exception for short-lived page
sessions). On overflow at `maxBufferSize` the SDK SHALL drop the **oldest** record(s) FIFO before
enqueuing the new one and log a warning. The SDK SHALL build the OTLP payload at flush time from
the persisted record. The logs queue SHALL be preserved across `reset()`.

#### Scenario: survives restart
- **GIVEN** records persisted to disk
- **WHEN** the app restarts before they were sent
- **THEN** the records are still present and eligible to flush

#### Scenario: overflow drops oldest
- **GIVEN** the queue is at `maxBufferSize`
- **WHEN** a new record is enqueued
- **THEN** the oldest record is dropped and a warning is logged

#### Scenario: reset preserves logs
- **WHEN** `reset()` is called
- **THEN** the persisted logs queue is retained

### Requirement: Startup and rehydration

On initialization the SDK SHALL load any previously-persisted records and resume sending them, SHALL
start the periodic flush timer, and SHALL register the lifecycle and (where the platform supports it)
network-reconnect observers used as flush triggers. The timer MAY be started eagerly at init or
armed lazily on first capture, provided persisted records still drain on the next flush trigger.

#### Scenario: persisted records resume on launch
- **GIVEN** records persisted from a prior session
- **WHEN** the SDK initializes
- **THEN** those records are rehydrated and sent on the next flush

### Requirement: Flush triggers

The SDK SHALL flush on each applicable trigger: (1) a repeating timer at the flush interval; (2)
queue depth reaching the flush threshold; (3) the app entering background/the platform lifecycle
suspend (mobile); (4) network connectivity being restored (where the platform exposes it); (5) a
manual public `flush()`; (6) page unload via a beacon-style send (web). The canonical manual flush
is a single unified `flush()` that drains all pipelines together (events, replay, and logs); any
global `flush()` SHALL include the logs queue and never silently skip it.

#### Scenario: timer flush ignores threshold
- **WHEN** the flush interval elapses with records below the threshold
- **THEN** the queued records are still flushed

#### Scenario: background flush
- **GIVEN** buffered logs on a mobile app
- **WHEN** the app enters background
- **THEN** the SDK flushes before the OS suspends the process

#### Scenario: global flush includes logs
- **WHEN** the app calls the SDK's global `flush()`
- **THEN** the logs queue is flushed along with events and replay

### Requirement: Shutdown flush

On SDK shutdown/close the SDK SHALL attempt a final flush of buffered logs bounded by a timeout, so
in-flight records are not lost when a process terminates.

#### Scenario: bounded final flush
- **WHEN** the SDK is shut down with buffered logs
- **THEN** it attempts to send them within a bounded time budget before stopping the timer

### Requirement: Batch assembly and concurrency

For a persistent queue the SDK SHALL take up to **max records per POST** from the head of the queue,
build one OTLP payload, POST it, and on success remove those records, repeating until the queue is
drained or a send fails. The per-POST cap SHALL keep each body comfortably under the service's 2 MiB
default limit, which a self-hosted deployment may keep; PostHog's hosted ingestion runs 10 MiB. The
SDK SHALL allow only **one flush in flight** at a time (joining or no-opping a concurrent flush
rather than double-sending), run logs on a worker/queue separate from the analytics-events pipeline,
and bound the drain loop by the queue length captured at flush start. `captureLog` SHALL be safe to
call from any thread.

#### Scenario: single flight
- **GIVEN** a flush already in progress
- **WHEN** a second flush is triggered
- **THEN** it joins or no-ops rather than re-sending the head of the queue

#### Scenario: bounded drain
- **GIVEN** records are enqueued during an active flush
- **WHEN** the drain loop runs
- **THEN** records added mid-flush are left for the next cycle

### Requirement: Rate capping

The SDK SHALL apply a client-side tumbling-window rate cap: count logs accepted in the current
window and, once `maxLogs` is reached, **drop** subsequent logs (not buffer them) until the window
rolls over, emitting at most one warning per window. The cap SHALL run **after** `beforeSend` so
dropped records do not consume budget. A non-positive `maxLogs` or window SHALL disable the cap.
The SDK SHALL guard against the wall clock jumping backward by resetting the window.

#### Scenario: cap drops excess logs
- **GIVEN** `maxLogs` of 500 already reached in the current window
- **WHEN** a 501st log is captured
- **THEN** it is dropped and at most one warning has been emitted this window

#### Scenario: cap runs after beforeSend
- **GIVEN** a `beforeSend` that drops a record
- **WHEN** that record is processed
- **THEN** it does not count against the rate-cap budget

### Requirement: beforeSend hook

The SDK SHALL support an optional `beforeSend` hook to mutate or drop records before they are
queued, accepting either a single function or an array run left-to-right (each output feeding the
next). Returning `null`, or mutating the body to empty/whitespace, SHALL drop the record.

`beforeSend` is the designated scrubbing point for sensitive record content, and SDK
documentation SHALL present it as such. A log body is free text and its attributes are arbitrary,
so this is the surface on which secrets most often reach the SDK.

A hook that throws SHALL be caught, and the record SHALL be dropped rather than queued with its
pre-hook value: continuing would ship the one record whose scrubber failed, unscrubbed and
indistinguishable from a record no hook was meant to touch. Catching SHALL still guarantee that
the throw does not propagate into the caller's capture call and does not stop later records from
being processed. The SDK SHALL emit a diagnostic naming `beforeSend`, so a hook that throws for
every record is attributable rather than an unexplained gap in the data; that diagnostic MAY
report only the error's type, since a hook's exception message can embed the record body it was
handed. Where a platform's hook signature makes throwing unrepresentable, this requirement is
satisfied without further handling.

This matches the `beforeSpanSend` rule in the traces capability, and the fail-closed rule the
`before-send-hook` capability already sets for analytics events: every before-send-style hook in
this repo fails closed.

`beforeSend` SHALL run before the rate cap. (Web MAY omit `beforeSend` today; new SDKs SHALL
implement it.)

#### Scenario: hook drops record
- **WHEN** a `beforeSend` returns `null` for a record
- **THEN** the record is dropped and not enqueued

#### Scenario: throwing hook drops the record
- **GIVEN** a `beforeSend` that throws
- **WHEN** a record is processed
- **THEN** the record is dropped and not enqueued
- **AND** the pre-hook value is not sent in its place

#### Scenario: a throwing hook does not reach the caller
- **GIVEN** a `beforeSend` that throws
- **WHEN** the app calls the logs capture API
- **THEN** the call returns normally, the SDK emits a diagnostic naming `beforeSend`, and a
  subsequent record whose hook does not throw is still enqueued

### Requirement: Error handling and retries

The SDK SHALL handle send results as: 2xx → remove the exact acknowledged batch and reset retry
state; **413** → halve the per-request batch size and retry the same records, and if the batch was
already a single record, drop it with a warning; `408`/`429`/`5xx`/network error → retriable, keep
records and retry later; other `4xx` → non-retriable, drop the affected batch so it cannot block
the queue. After a 413 shrink, the SDK SHOULD ramp the batch size back up (+1 per healthy send)
toward the configured max.

Between retries the SDK SHALL pause sends while continuing to accept new `captureLog` enqueues,
using the canonical backoff of exponential backoff capped at ~30s, floored by `Retry-After` when
present. After `maxRetries` on the same batch, the SDK SHALL end the active failure-driven
sequence. A bounded durable queue MUST retain the affected records for a later independent flush
trigger; the documented in-memory-only web buffer MAY drop them according to its page-lifetime
policy. Offline records SHALL remain persisted and become eligible on the next timer tick or
reconnect. Successful acknowledgement MUST NOT remove records accepted into a full queue while
the acknowledged request was in flight.

`Retry-After` is a **floor on the wait, not a replacement for the backoff**, and the documented
maximum bounds the header rather than the result. The wait SHALL be
`max(ownBackoff, min(parsedRetryAfter, documentedMaximum))`, evaluated in that order — clamp the
header first, then take the longer of it and the SDK's own next backoff delay. Taking the header
literally would let a `Retry-After: 1` pull a queue that had already backed off to 30s into an
aggressive one-second retry cadence; HTTP semantics are "not before this", which the longer of the
two satisfies in both directions. Clamping the header rather than the result is what keeps the
SDK's own backoff — which the caller configured — from being truncated by the bound.

The SDK SHALL parse **both** wire forms — delta-seconds and HTTP-date. A value it cannot parse, an
HTTP-date already in the past, or a non-positive delta SHALL be treated as absent, leaving the
SDK's own backoff, never zero. The documented maximum exists because nothing upstream bounds this
header, and an unbounded value from a misconfigured proxy would strand a queue indefinitely. Its
value is per-SDK — a short-lived process (serverless, a mobile background window) is served by a
tighter bound than a long-running one — and SHOULD fall between the ~30s backoff ceiling and five
minutes.

Where an SDK exempts a caller-driven flush from the wait — an explicit `flush()`, or a host
keep-alive drain that has no later attempt — it SHALL NOT charge the resulting refusal against the
batch's retry budget, so honoring the endpoint costs a request rather than the batch.

A reconnect signal SHALL NOT end an open `Retry-After` window. Connectivity returning says nothing
about the rate limit the endpoint set, and platforms fire it on every network handover. Nor SHALL
the retry budget running out: that is a verdict on the batch, not on the endpoint's rate limit.

The SDK SHOULD jitter each backoff delay, so clients refused together do not return together. The
`Retry-After` floor applies to the jittered delay.

A refusal arriving while a window is still open SHALL extend the deadline when it names a later
one, and SHALL NOT pull it in — a shorter header cannot cut a wait the endpoint has already asked
for. The extension SHALL be bounded by the documented maximum measured from the moment the window
was **first installed**, so repeated refusals cannot hold a window open indefinitely. On reaching
that ceiling the window closes, the next attempt goes out, and a further refusal installs a new
window. Without the bound, a host refused faster than the window is long refreshes the deadline
forever, and every path gated on the window being closed — the `logs` size and reconnect triggers,
the `metrics` timer re-arm — stays suppressed for as long as that host keeps flushing.

This bound is a deliberate divergence from OTLP, which asks for the header to be honored and names
no ceiling: a wait longer than the documented maximum is served short, so the SDK may retry before
a newer `Retry-After` has expired. It is the choice that fails toward keeping records rather than
toward an idle queue. Should the ingestion service begin issuing `Retry-After` itself — no signal
does today, so every header an SDK sees comes from a proxy, CDN or load balancer in front of it —
this SHOULD be revisited in favour of honoring the header literally.

The `408`/`5xx` half of that retriable set is a deliberate divergence from OTLP, which permits
retries only for `429`, `502`, `503` and `504` and forbids retrying other `4xx`/`5xx`. PostHog
ingestion returns transient `500`s that are worth retrying, and in SDKs where this predicate is
shared with the analytics-events transport, narrowing it would drop events on a path that is
working. Narrowing the set SHALL NOT happen before the ingestion team states which `5xx` responses
are transient.

This policy is stated in the same words in the `logs` and `traces` capabilities, for the same
reasons; the two SHALL NOT diverge.

#### Scenario: a longer Retry-After mid-window extends the deadline
- **GIVEN** an open window with 40s remaining and a documented maximum of five minutes
- **WHEN** a further refusal arrives naming `Retry-After: 120`
- **THEN** the SDK waits 120s from that refusal, not the 40s that remained

#### Scenario: a shorter Retry-After mid-window does not cut the wait
- **GIVEN** an open window with 110s remaining
- **WHEN** a further refusal arrives naming `Retry-After: 5`
- **THEN** the SDK still waits the 110s already asked for

#### Scenario: repeated refusals cannot hold the window open past the ceiling
- **GIVEN** a window installed five minutes ago against a documented maximum of five minutes
- **WHEN** a further refusal arrives naming `Retry-After: 240`
- **THEN** the window is closed, the next attempt goes out, and that refusal installs a new window

#### Scenario: 413 shrinks the batch
- **GIVEN** a batch of 50 records returns 413
- **WHEN** the SDK retries
- **THEN** it retries the same records in batches of ~25

#### Scenario: single-record 413 is dropped
- **GIVEN** a single-record batch returns 413
- **WHEN** the SDK cannot split further
- **THEN** it drops that record and warns

#### Scenario: poison 4xx dropped
- **WHEN** a batch returns HTTP 400
- **THEN** the SDK drops the affected batch rather than retrying forever

#### Scenario: enqueue continues during backoff
- **GIVEN** the queue is paused for retry backoff
- **WHEN** a new log is captured
- **THEN** it is still persisted to the queue

#### Scenario: retry exhaustion preserves durable logs
- **GIVEN** a bounded durable log queue whose active retry sequence has reached its retry budget
- **WHEN** the final attempt fails with HTTP 503
- **THEN** the affected logs remain queued for a later independent flush trigger

#### Scenario: Retry-After never shortens the backoff
- **GIVEN** a queue that has backed off to 30s after repeated failures
- **WHEN** the next refusal carries `Retry-After: 1`
- **THEN** the SDK still waits 30s, not 1s

#### Scenario: a Retry-After within the maximum lengthens the backoff
- **GIVEN** a queue whose next backoff delay is 10s and whose documented maximum is 60s
- **WHEN** a refusal carries `Retry-After: 30`
- **THEN** the SDK waits 30s

#### Scenario: an oversized Retry-After is clamped, then floored
- **GIVEN** a queue whose next backoff delay is 10s and whose documented maximum is 60s
- **WHEN** a refusal carries `Retry-After: 3600`
- **THEN** the SDK waits 60s — the header clamped to the maximum, which is still the longer of the
  two

#### Scenario: HTTP-date form is honored
- **GIVEN** a queue whose next backoff delay is 10s and whose documented maximum is 60s
- **WHEN** a refusal carries a `Retry-After` HTTP-date 30 seconds in the future
- **THEN** the SDK waits until that instant

#### Scenario: an HTTP-date already in the past is treated as absent
- **WHEN** a refusal carries `Retry-After: Wed, 21 Oct 2015 07:28:00 GMT`
- **THEN** the SDK waits its own backoff, not zero

#### Scenario: unparseable Retry-After falls back to the backoff
- **WHEN** a refusal carries `Retry-After: 10 minutes`
- **THEN** the SDK ignores the header and uses its own backoff, rather than retrying immediately

#### Scenario: reconnect does not end the window
- **GIVEN** an open `Retry-After` window
- **WHEN** the platform reports connectivity restored
- **THEN** the SDK clears its failure backoff but still waits the window out before sending

### Requirement: Remote config behavior

`captureLog` SHALL work whenever the SDK is initialized and not opted-out, regardless of remote
config. The remote `logs.captureConsoleLogs` flag SHALL gate only console-log **autocapture**
(mirroring `console.*` into logs), never the explicit `captureLog` API. There is no remote
kill-switch for the logs API today; the SDK SHALL NOT wait for a `logs.enabled`-style flag before
capturing.

#### Scenario: captureLog ignores remote config
- **GIVEN** remote config has not enabled `captureConsoleLogs`
- **WHEN** the app calls `captureLog`
- **THEN** the log is captured normally

#### Scenario: console autocapture gated by flag
- **WHEN** `logs.captureConsoleLogs` is false
- **THEN** the SDK does not mirror `console.*` calls into logs, but explicit `captureLog` still works

### Requirement: Server-side contract

The SDK SHALL design to the ingestion service's observed contract: a request body limit set per
deployment — 2 MiB by default (`MAX_REQUEST_BODY_SIZE_BYTES`), 10 MiB on PostHog's hosted US and EU
ingestion (verified 2026-09-10) — (exceed → 413) with **no** separate per-record size cap; success
is 200 with body `{}`; the service emits only 200/400/401/500 and **never** `429`, `Retry-After`, or
`quota_limited` (any 429 a client sees comes from shared infra); the server may re-derive severity,
clamp timestamps to ±24h of receive time (replacing out-of-range values with now and preserving the
original in `$originalTimestamp`), overwrite `observedTimeUnixNano`, zero `traceId`/`spanId` that
are not exactly 16/8 bytes, and flatten scope to `"{name}@{version}"`. The service accepts JSON or
protobuf, content-sniffed; SDKs SHALL send JSON.

#### Scenario: oversize body
- **WHEN** a request body exceeds the deployment's limit (10 MiB on PostHog's hosted ingestion)
- **THEN** the server responds 413 and the SDK applies the 413 batch-shrink path

#### Scenario: no quota signal from logs service
- **WHEN** the SDK handles responses
- **THEN** it does not depend on `429`/`Retry-After`/`quota_limited` from the logs endpoint

#### Scenario: invalid trace id zeroed
- **WHEN** a record sends a `traceId` that is not 16 bytes
- **THEN** the server zeroes it rather than rejecting the record

