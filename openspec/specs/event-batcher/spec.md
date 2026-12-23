# Event Batcher Specification

## Purpose

`event-batcher` is the internal component that groups individual events into uploadable batches based on queue size, batch size, and time thresholds.

It exists to reduce request overhead and improve throughput by sending multiple events together instead of one request per event.

This component is distinct from the retry queue:

- **event-batcher** decides *when* and *how many* events to send together
- **retry-queue** decides *what happens when delivery fails*

## Applicability

`both` — both client and server SDKs batch events, although the batching mechanisms differ by runtime and transport.

## Public signature(s)

No single public API.

Canonical internal operations look like:

```ts
enqueue(event): void | boolean
flush(): Promise<void> | void
shouldFlushNow(count): boolean
nextBatch(maxBatchSize): Event[]
startFlushTimer(): void
```

## Behavior

1. **Accept events one at a time from producers.** `capture`, `identify`, `alias`, and related APIs feed single events into the batcher/queue.
2. **Accumulate pending events.** Events remain buffered until one of the flush conditions is met.
3. **Trigger flush by threshold.** If the buffered count reaches `flushAt`, the batcher schedules or performs a flush. On capture v1 a client SDK also flushes once a lane's queued bytes reach its byte target, without waiting for the count (see **Capture v1 client lanes flush when queued bytes reach the byte target**).
4. **Trigger flush by timer.** If the threshold is not met quickly, a periodic timer / interval flush sends pending events after `flushInterval`.
5. **Cap each outgoing batch.** A flush may send only up to `maxBatchSize` items at once, leaving remaining queued events for subsequent batches.
6. **Preserve FIFO batch slicing.** Batches are typically taken from the front of the queue in arrival order.
7. **Respect request-size constraints.** On legacy capture some SDKs stop building a batch once the serialized size approaches a limit, even if the item count limit has not been reached. On capture v1 this is required: every lane is byte-aware, with a target of at most 5 MiB of event bytes checked before each append (see **Capture v1 batches are byte-aware and server SDKs never shrink them after a 413**). A replay upload request has its own, lower target of at most 0.9 MiB of uncompressed snapshot bytes (see **Replay requests are byte-bounded at the replay byte target**).
8. **Allow explicit flushes.** Public `flush()` or shutdown paths bypass the normal timer/threshold waiting and drain what is pending.
9. **Run on background workers/timers where appropriate.** Native/server SDKs commonly use dedicated threads, executors, coroutines, or async handlers to batch without blocking callers.
10. **Allow wrapper SDKs to delegate batching to an underlying platform SDK instead of owning a second batcher.** Flutter exposes batching knobs like `flushAt`, `maxQueueSize`, `maxBatchSize`, and `flushInterval`, forwards them to the native mobile SDKs during setup, and otherwise delegates event batching to the underlying native/browser implementation.
11. **Adapt batch size when necessary (legacy capture).** Some SDKs on legacy capture reduce effective batch size after oversized-payload errors (`413`) so future flushes use smaller chunks. On capture v1 a `413` is terminal on server SDKs and the batch is never split or resent, except that a request carrying exactly one AI event gets one stripped resend (see `capture-ai`); a client SDK MAY halve a batch of more than one event and resend it (see **Capture v1 batches are byte-aware and server SDKs never shrink them after a 413**).

## State & lifecycle

### State read

- queued/pending events
- `flushAt`
- `flushInterval`
- `maxBatchSize`
- optional size limits / current serialized batch size
- timer/worker running state

### State written

- queued/pending events
- active flush timer / scheduled work state
- adjusted batch size in SDKs that shrink after `413` (legacy capture only)
- worker/channel state in async batch handlers

### Lifecycle behavior

- Batching starts during SDK initialization when the queue/worker is created.
- Flush timers or background workers run while the SDK is active.
- Explicit flush and shutdown paths drain pending items outside the normal cadence.
- Some SDKs stop timers/workers during shutdown but still perform a final flush.
- Wrapper SDKs may only configure batching at setup time. Flutter Web, for example, attaches to an already-initialized browser SDK rather than applying its Dart batching config directly through the wrapper.

## Error handling

- Batch construction itself should not throw in normal operation.
- Individual oversized or corrupt events may be dropped/skipped before upload in some SDKs. On capture v1 the batcher drops no analytics event for size below capture's own per-event limit; only an event larger than the request body limit, which capture can never accept, may be dropped locally.
- Upload failures are handed off to retry logic rather than being handled by the batcher itself.
- If the queue is full before batching, events may be dropped according to the surrounding queue policy.

## Concurrency & ordering guarantees

- Producers may enqueue concurrently while a flush is in progress; synchronization is handled by locks, channels, executor serialization, or the JS event loop.
- Batches are generally constructed in FIFO order from queued events.
- Multiple flush triggers (threshold + timer + explicit flush) are commonly deduplicated so only one flush runs at a time.
- Ordering across distinct batches is best-effort; once events are split into different requests, retry timing can reorder their eventual arrival.

## Interactions

- **retry-queue** — consumes the batches produced by this component and handles retry/drop semantics after failed uploads.
- **http-client** — sends the actual batch payloads constructed by the batcher.
- **persistent-storage** — may back the pending event queue that the batcher slices into batches.
- **shutdown/flush** — forces the batcher to drain immediately.
- **wrapper setup/config** — Flutter's config object acts as a pass-through surface for native batching settings rather than implementing a separate Dart batch queue.
## Requirements
### Requirement: Canonical event-batcher behavior

The SDK SHALL implement the canonical `event-batcher` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Batcher flushes when batch size threshold is reached
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and flush at is 2
- **WHEN** capture is called with event "First"
- **AND** capture is called with event "Second"
- **THEN** the mock server should receive a batch containing events:
  | event  |
  | First  |
  | Second |
- **AND** the event queue should be empty after a successful flush

#### Scenario: Batcher flushes when interval elapses
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and flush interval is "10 seconds"
- **WHEN** capture is called with event "Delayed"
- **AND** the SDK clock advances by "10 seconds"
- **THEN** the mock server should receive a batch containing events:
  | event   |
  | Delayed |

#### Scenario: Batcher preserves FIFO order within a batch
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and flush at is 3
- **WHEN** capture is called with event "First"
- **AND** capture is called with event "Second"
- **AND** capture is called with event "Third"
- **THEN** the mock server should receive events in order:
  | event  |
  | First  |
  | Second |
  | Third  |

### Requirement: Replay batches preserve session and identity attribution

Replay-capable client SDKs SHALL construct each replay upload request using snapshot events that have the same `$session_id` and distinct ID. A change to either identifier SHALL create a request boundary, even when the batch-size limit has not been reached. The SDK SHALL use the identifiers stored on each snapshot event, rather than substituting the SDK's current session or identity at upload time. This requirement also applies to snapshots restored from persistent storage and requests rebuilt for retry.

Replay ingestion takes the session ID and distinct ID from the first snapshot event, combines the request's snapshot data into one `$snapshot_items` message, and attributes that message using those identifiers. Later events' identifiers do not create separate messages. Therefore, mixing either sessions or identities in a request loses the attribution of later snapshots.

Existing batch-size limits and retry/drop policies still apply. Separating requests at these boundaries SHALL NOT by itself discard snapshots from either side of the boundary. SDKs MAY use smaller batches or impose additional request boundaries for other replay metadata.

This requirement applies to replay requests, including those sent by underlying native SDKs on behalf of wrappers. Analytics batches do not have this request-level attribution constraint and MAY contain events from different sessions and identities.

#### Scenario: Replay upload separates a session change
- **GIVEN** replay has captured snapshot "A" with session ID "session-a" and distinct ID "person-a"
- **AND** replay then captures snapshot "B" with session ID "session-b" and distinct ID "person-a"
- **WHEN** both snapshots are uploaded successfully
- **THEN** the receiver observes them in separate replay requests
- **AND** snapshot "A" retains session ID "session-a" and distinct ID "person-a"
- **AND** snapshot "B" retains session ID "session-b" and distinct ID "person-a"

#### Scenario: Replay upload separates an identity change within one session
- **GIVEN** replay has captured snapshot "A" with session ID "session-a" and distinct ID "anonymous-a"
- **AND** replay then captures snapshot "B" with session ID "session-a" and distinct ID "person-a"
- **WHEN** both snapshots are uploaded successfully
- **THEN** the receiver observes them in separate replay requests
- **AND** snapshot "A" retains distinct ID "anonymous-a"
- **AND** snapshot "B" retains distinct ID "person-a"
- **AND** both snapshots retain session ID "session-a"

#### Scenario: Restored replay snapshots retain their original attribution
- **GIVEN** persistent storage contains an unsent replay snapshot "A" with session ID "session-a" and distinct ID "person-a"
- **AND** after restart the SDK captures snapshot "B" with session ID "session-b" and distinct ID "person-b"
- **WHEN** both snapshots are uploaded successfully
- **THEN** the receiver observes them in separate replay requests
- **AND** snapshot "A" retains session ID "session-a" and distinct ID "person-a"
- **AND** snapshot "B" retains session ID "session-b" and distinct ID "person-b"

#### Scenario: Replay retry preserves the request boundary
- **GIVEN** a replay request containing snapshot "A" with session ID "session-a" and distinct ID "person-a" receives a retryable failure
- **AND** the SDK subsequently captures snapshot "B" with session ID "session-b" and distinct ID "person-b"
- **WHEN** snapshot "A" is retried and both snapshots are uploaded successfully
- **THEN** every replay request contains snapshot events with a single session ID and distinct ID pair
- **AND** snapshot "A" retains session ID "session-a" and distinct ID "person-a"
- **AND** snapshot "B" retains session ID "session-b" and distinct ID "person-b"

#### Scenario: Compatible replay snapshots can share a request
- **GIVEN** replay has captured snapshots "A" and "B" with the same session ID and distinct ID
- **AND** the snapshots satisfy any other replay request boundaries and size limits
- **WHEN** the SDK constructs a replay upload request
- **THEN** the SDK may include both snapshots in the same request
- **AND** both snapshots retain their recorded session ID and distinct ID

### Requirement: Replay requests are byte-bounded at the replay byte target

A replay-capable client SDK SHALL keep each replay upload request at or under a replay byte
target of at most 0.9 MiB (943,718 bytes) of snapshot bytes. The target SHALL be measured on the
uncompressed serialized snapshot data the request carries, because PostHog capture checks a
replay request's size after decompression; an SDK that stores snapshots encrypted or otherwise
encoded on disk MAY measure the stored bytes it already tracks. The check SHALL run before
appending: when the request is non-empty and the next snapshot would take it over the target, the
request is sent first and the snapshot starts the next one, so order is kept.

A snapshot larger than the target on its own SHALL still be sent, alone. A client SDK SHALL NOT
drop a snapshot locally for exceeding the replay byte target — the target is a request boundary,
not a per-snapshot size cap — and a `413` for a request holding one snapshot is terminal, as
`retry-queue` describes.

The target is a flush trigger as well as a request boundary, in the same way that **Capture v1
client lanes flush when queued bytes reach the byte target** makes the analytics lane target one:
when the queued snapshot bytes reach the target, the SDK flushes without waiting for `flushAt` or
`flushInterval`. Splitting a flush at the target SHALL NOT by itself discard snapshots from either
side of the boundary; snapshots the SDK does not send in the current flush stay queued in order.

The session and identity boundaries of **Replay batches preserve session and identity
attribution** still apply and are evaluated alongside the byte target, so a request never mixes
sessions or identities regardless of its size. The replay target is separate from, and lower than,
the 5 MiB analytics target of **Capture v1 batches are byte-aware and server SDKs never shrink
them after a 413**: PostHog Cloud accepts much more per replay request, but a self-hosted
deployment defaults to about 1 MB, and larger requests also fail more often on mobile networks, so
0.9 MiB is the size that is safe on every deployment.

Reference: posthog-ios `origin/main` `3a48a94a69213066f1040ef1984cdaf208398817`
(`PostHog/QueueEndpoint+Factories.swift:33` for `snapshotMaxBatchBytes`, `:118-119` for the
snapshot endpoint setting `maxBatchBytes` and deliberately setting no `maxRecordBytes`;
`PostHog/PostHogQueue.swift:476` for the byte flush trigger and `:646-647` for the
check-before-append boundary), from PostHog/posthog-ios#1190 (merge `83de3621`); and
posthog-android `origin/main` `d1974712baf390183d11716b7a5adc5d2e53abc5`
(`posthog/src/main/java/com/posthog/internal/EndpointSpec.kt:144` and `:209-212`), from
PostHog/posthog-android#1049 (merge `e1115b79`). Both PRs record the deployment limits above as
the reason for the value. posthog-js `origin/main` `5f95ec231f52f00587f9f75c6eb08e532ef24b0a`
flushes its replay buffer when the next snapshot would take it over the same value
(`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:178` for
`RECORDING_MAX_EVENT_SIZE`, `:2947` for the check before the snapshot is appended), and
`@posthog/browser` does the same with `MAX_SNAPSHOT_BYTES`
(`packages/browser-next/src/products/session-recording/recorder.ts:74`, `:1122`). Covering tests:
posthog-ios `PostHogTests/PostHogReplayBatchBoundaryTest.swift` (snapshots split at session
boundaries and at the byte limit in one window; a snapshot over the limit is sent alone) and
posthog-android `posthog/src/test/java/com/posthog/internal/PostHogReplayQueueTest.kt`
("snapshots split into requests at the byte cap without crossing session boundaries", "a snapshot
over the byte cap is still sent alone").

#### Scenario: Replay upload splits at the byte target
- **GIVEN** replay has captured snapshots "A", "B" and "C" with the same session ID and distinct ID
- **AND** each snapshot is about 0.4 MiB of snapshot bytes
- **WHEN** all three snapshots are uploaded successfully
- **THEN** the receiver observes "A" and "B" in one replay request and "C" in another
- **AND** no replay request exceeds the replay byte target plus envelope overhead
- **AND** all three snapshots are received, in capture order

#### Scenario: A snapshot over the replay byte target is sent alone
- **GIVEN** replay has captured snapshot "A" of about 0.1 MiB, then snapshot "B" of about 1.5 MiB, then snapshot "C" of about 0.1 MiB, all with the same session ID and distinct ID
- **WHEN** all three snapshots are uploaded successfully
- **THEN** the receiver observes three separate replay requests
- **AND** snapshot "B" is sent on its own rather than dropped

#### Scenario: Queued snapshot bytes reaching the target flush before flushAt
- **GIVEN** a replay-capable client SDK with a replay flush threshold of 50 snapshots and a flush interval of "10 minutes"
- **AND** replay has captured snapshots totalling more than the replay byte target
- **WHEN** no further public SDK call is made and the flush interval has not elapsed
- **THEN** the receiver observes at least one replay request
- **AND** no replay request exceeds the replay byte target plus envelope overhead

### Requirement: Capture v1 batches are byte-aware and server SDKs never shrink them after a 413

An SDK that delivers events through capture v1 SHALL size each event by the bytes it will actually send (UTF-8 of the serialized event, exact or an upper bound, never a character count) and SHALL keep every analytics request at or under a byte target of at most 5 MiB of event bytes. The check SHALL run before appending: when the batch is non-empty and the next event would exceed the target, the batch is sent first and the event starts the next batch, so order is kept and an event larger than the target ships alone. The count thresholds (`flushAt`, `maxBatchSize`) still apply. Serializing each event once and building the body from those bytes is the preferred implementation; SDKs that already measure by a second serialization MAY keep it.

The SDK SHALL NOT impose a per-event analytics size cap below capture's own per-event limit (capture drops an event too large to store and reports it per event); an SDK MAY drop locally only an event larger than the request body limit, which capture can never accept. A `413` response SHALL be terminal on a server SDK: it SHALL NOT halve, split or resend the batch, except that a request carrying exactly one AI event gets the one stripped resend that **Oversized AI events are sent without their content** in `capture-ai` describes. A client SDK MAY halve a batch of more than one event on a `413` and resend it, as `retry-queue` allows; a `413` for a single event is terminal, except for that AI size resend.

Legacy capture: several SDKs batched by count only, enforced per-event caps inherited from older forks (32 KB to 900 KB), and shrank the batch after a `413`.

#### Scenario: A batch closes before it would exceed the byte target (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 10
- **WHEN** capture is called sequentially 3 times with an event named "big-{index}" whose serialized size is about 2 MiB
- **AND** pending captures are flushed
- **THEN** at least 2 capture request should have been received
- **AND** no received request body should exceed the SDK's byte target plus envelope overhead
- **AND** the events "big-0", "big-1" and "big-2" should have been received in that order across the requests

#### Scenario: An event larger than the target ships alone and in order (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 10
- **WHEN** capture is called with distinct id "user-123" and event "small-before"
- **AND** capture is called with an event named "huge" whose serialized size is about 6 MiB
- **AND** capture is called with distinct id "user-123" and event "small-after"
- **AND** pending captures are flushed
- **THEN** exactly 3 capture request should have been received
- **AND** the second request should contain only the event "huge"
- **AND** the events should have been received in the order "small-before", "huge", "small-after"

#### Scenario: A 413 is terminal and the batch is not split (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 2
- **AND** the mock serves these ordered analytics responses:
  | status | body                               |
  | 413    | {"error":"payload_too_large"}      |
  | 200    | {"results":{"*":{"result":"ok"}}}  |
- **WHEN** capture is called with distinct id "user-123" and event "one"
- **AND** capture is called with distinct id "user-123" and event "two"
- **AND** pending captures are flushed
- **AND** 2000 milliseconds elapse without a public SDK call
- **THEN** exactly 1 capture request should have been received
- **AND** the SDK should report the events "one" and "two" as not delivered with status 413

### Requirement: Capture v1 client lanes flush when queued bytes reach the byte target

A client SDK that delivers events through capture v1 SHALL treat the lane's byte target — the at
most 5 MiB of event bytes defined by **Capture v1 batches are byte-aware and server SDKs never
shrink them after a 413** — as a flush trigger as well as a batch boundary. When the bytes queued
on a capture v1 lane reach that target, the SDK SHALL flush the lane without waiting for
`flushAt` or `flushInterval`, and without a further public SDK call. The count and timer triggers
still apply unchanged, as does an explicit `flush()`.

The trigger SHOULD be evaluated against the per-event byte sizes the batcher already tracks for
the byte-aware batch boundary. An SDK whose queue stores events unserialized MAY instead size each
queued event once for this check, after the `capture()` call that queued it has returned, and
serialize it again at flush,
rather than hold the serialized form in memory until the flush.
The SDK MAY defer the check until the current `capture()` call has returned — for example on a
zero-delay timer — so that sizing is not paid on the caller's thread, provided the flush still
happens without any further public SDK call.

The trigger changes when a flush starts, not how it is split: the byte-aware batch boundary still
closes each request at the target, so a lane holding more than one target's worth of bytes is
sent as several requests rather than one oversized one.

A server SDK is NOT required to add this trigger. Its lanes are held in memory and bounded by
count, and posthog-node keeps the count-only trigger; a server SDK MAY adopt the byte trigger.
A wrapper SDK that delegates batching to an underlying platform SDK inherits that SDK's trigger
and implements nothing of its own.

#### Scenario: Queued bytes reaching the target flush before flushAt
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key", flush at 100 and a flush interval of "10 minutes"
- **WHEN** capture is called sequentially 3 times with an event named "big-{index}" whose serialized size is about 2 MiB
- **THEN** at least 1 capture request should have been received without a further public SDK call and before the flush interval elapses
- **AND** no received request body should exceed the SDK's byte target plus envelope overhead

#### Scenario: A lane below the byte target waits for the count or timer trigger
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key", flush at 100 and a flush interval of "10 seconds"
- **WHEN** capture is called sequentially 2 times with an event named "big-{index}" whose serialized size is about 2 MiB
- **THEN** no capture request should have been received
- **AND** after the SDK clock advances by "10 seconds" the events "big-0" and "big-1" should have been received

