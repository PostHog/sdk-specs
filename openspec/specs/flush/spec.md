# Flush Specification

## Purpose

`flush` forces the SDK to attempt immediate delivery of any currently queued events instead of waiting for the normal batch-size or timer-based flush conditions.

It is mainly used when callers need stronger delivery guarantees before a boundary such as:

- app backgrounding / termination
- script exit
- serverless request completion
- tests that need deterministic delivery

## Applicability

`both` — client and server SDKs commonly expose `flush`, but with different operational meaning.

### Client vs. server semantics

| Concern | Client-side | Server-side |
| --- | --- | --- |
| Primary use | Best-effort immediate upload of queued events before app/lifecycle transitions. | Drain the in-process event queue before process/request shutdown. |
| Return type | Often `void` on native/mobile SDKs; Promise on js-core-based SDKs. | Often Promise / blocking call until the queue drains. |
| Replay/snapshot queues | Some SDKs flush both the normal analytics queue and replay/snapshot queues. | Usually just the analytics/event queue. |
| Failure surfacing | Native client SDKs often swallow/log errors; js-core Promise can reject (React Native 5.0+ resolves). | Server SDKs more commonly surface failure through rejection or by blocking until worker completion. |

## Public signatures

### Canonical signature

```ts
flush(): void | Promise<void>
```

### Surface variants

- **posthog-js core / react-native:** `flush(): Promise<void>`; on react-native 5.0+ it resolves when a send fails, and 4.x rejects
- **Flutter:** `flush(): Future<void>`
- **Node:** `flush(): Promise<void>`
- **Ruby:** `flush(timeout: nil): Boolean` — accepts an optional timeout; returns `true` when
  the queue drains within it, `false` if the timeout elapses first. The timeout bounds sync-mode
  clients too: with a send in flight the call returns `false` once the timeout elapses instead of
  waiting out that request and its retries, and a timed call made from an `on_error` callback
  returns `false` right away. Omitting `timeout` preserves the original blocking-until-drained
  behavior.
- **iOS:** `flush(): void`
- **Android:** `flush(): void`
- **Unity:** `Flush(): void`
- **Python:** `flush(): void`

## Behavior

1. **Check whether there is anything pending to send.** If the queue is empty, return immediately.
2. **Bypass normal wait conditions.** Do not wait for `flushAt` or `flushInterval`; attempt delivery now.
3. **Build and send batches until the queue is drained or a failure stops progress.**
4. **Flush related queues when the SDK has them.** Native mobile/client SDKs may also flush replay/snapshot queues.
5. **Return when the current flush cycle is complete.**
   - Promise-based SDKs resolve/reject when the cycle finishes.
   - Void-returning SDKs fire-and-forget the flush on their internal queue/thread/coroutine.

## State & lifecycle

### State read

- pending event queue
- batching configuration (`maxBatchSize`, queue state)
- SDK enabled / opt-out state
- replay/snapshot queue state in SDKs that have separate channels

### State written

- pending queue contents (successful sends remove items)
- retry/backoff state if the flush encounters retryable failures
- internal in-flight flush promise / lock state

### Lifecycle behavior

- `flush()` is often called automatically during shutdown/background transitions.
- Explicit caller-triggered flush uses the same queue and transport machinery as timer/threshold-triggered flushes.
- On Promise-based SDKs, repeated flush calls are usually serialized/deduplicated around the current in-flight flush.
- Server SDKs may also flush on their own when the process exits without the app calling `shutdown`; see **Server SDKs flush queued events when the process exits on its own**.

### Natural-exit flush by SDK

- **Node:** one shared `beforeExit` listener flushes every live client against one shared 5s deadline and cancels in-flight sends at it; the client is not torn down and stays registered; explicit `shutdown()` unregisters it; nothing is installed in the edge build (PostHog/posthog-js#6125)
- **Python:** `atexit` flushes lanes, spans and metrics against one shared 1s deadline, then pauses consumers without joining in-flight requests (`posthog/client.py`)
- **.NET:** `AppDomain.ProcessExit` runs `FlushAsync` with a 5s wait per client (`src/PostHog/PostHogClient.cs`)
- **PHP:** `__destruct` runs `shutdown()` (`lib/Client.php`)
- **Ruby:** a process-wide `at_exit` triggers a flush on every live client without tearing it down and waits within one shared 5s budget for the whole process (background uploads can keep running while later `at_exit` blocks run, until the process exits): the block re-arms when an event is captured after it ran, and every run draws on the same budget, where Node sets a fresh deadline per `beforeExit`; each client stops waiting after two consecutive failed uploads during the exit flush, a client that was shut down is skipped, and a forked child drops the parent's queue and gets its own 5s budget (`lib/posthog/internal/exit_flush.rb`)
- **Rails:** `at_exit` runs the Ruby exit flush, then shuts down Logs (up to its 2s cap) and `PostHog.client` with what is left of that same 5s budget (`posthog-rails/lib/posthog/rails/railtie.rb`)
- **Java (`posthog-server`):** one JVM shutdown hook per client waits up to 5s for a daemon flush of the event queue (which can keep running until the JVM halts if other hooks outlast it), stops at the first failed batch and doesn't close the client; the JVM runs the hooks in parallel; `close()` removes the hook once its flush finishes, unless an interrupt cuts that flush short (`posthog-server/src/main/java/com/posthog/server/internal/PostHogExitFlush.kt`)
- **Rust:** `Drop` drains the lanes, bounded by `shutdown_timeout_ms` (`src/client/blocking.rs`, `src/client/async_client.rs`)
- **Elixir:** the sender traps exits and sends its batch in `terminate/2` on supervisor shutdown (`lib/posthog/sender.ex`)
- **Gaps:** Go (the runtime has no exit hook; apps `defer client.Close()`)

Ruby `at_exit` and the JVM hook also run on SIGTERM, SIGINT, `exit` and `System.exit`, where Node's `beforeExit` doesn't; neither runs on `exit!`, `Runtime.halt` or SIGKILL.

## Error handling

- Client/native SDKs often log and swallow flush failures.
- js-core-based Promise APIs may reject on transport/HTTP failures. posthog-react-native 5.0 resolves instead: events kept for a later send stay queued, and dropped events (for example after a `400` or `401`) are reported on `posthog.on('error')`.
- Python blocks on `queue.join()`; failure handling primarily happens in the consumer thread rather than by raising from `flush()` itself.
- `flush()` should not crash application code under normal conditions.

## Concurrency & ordering guarantees

- Flush drains queued events in FIFO batch order, subject to the surrounding batcher/retry queue behavior.
- Concurrent flush requests are commonly serialized so only one drain runs at a time.
- Events enqueued during a flush may be included in the current drain or left for the next cycle depending on implementation timing.

## Interactions

- **retry-queue / event-batcher** — `flush()` forces those internal components to attempt immediate delivery.
- **shutdown / close** — often implemented as `flush()` plus worker/timer teardown.
- **session replay / snapshot queues** — some client SDKs flush these alongside normal analytics events.
- **opt-out / consent gating** — if the SDK is opted out, future enqueue is blocked; already-queued events may or may not still be flushed depending on SDK policy.

## Requirements

### Requirement: Canonical flush behavior

The SDK SHALL implement the canonical `flush` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

Where `flush` takes a caller-supplied timeout, that timeout SHALL bound the call in every delivery mode the SDK offers, including a synchronous or immediate-send mode. When a delivery is already in flight and the budget runs out, the SDK SHALL return and report that the queue did not drain, rather than waiting out that request and its retries. A timed `flush` called from the SDK's own error callback — which runs inside the in-flight delivery — SHALL return the same way instead of deadlocking or raising. A call made without a timeout keeps the SDK's blocking-until-drained behavior.

#### Scenario: Flush immediately sends queued events (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the event queue contains events:
  | event      | distinct_id |
  | First      | user-123    |
  | Second     | user-123    |
- **WHEN** flush is called
- **THEN** the mock server should receive a batch containing events:
  | event  |
  | First  |
  | Second |
- **AND** the event queue should be empty after a successful flush

#### Scenario: Flush is safe when the queue is empty (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the event queue is empty
- **WHEN** flush is called
- **THEN** the call should not throw
- **AND** no network request should be sent

#### Scenario: Flush keeps events retryable when delivery fails (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the event queue contains events:
  | event | distinct_id |
  | Save  | user-123    |
- **AND** the mock server will fail the next ingestion request with status 503
- **WHEN** flush is called
- **THEN** the call should not throw
- **AND** the event named "Save" should remain queued for retry

### Requirement: Server SDKs flush queued events when the process exits on its own

Where the runtime offers a hook that runs when the host process ends on its own, without the app calling `shutdown`, a server SDK SHOULD use it to deliver events still queued. An SDK that does so SHALL meet these rules:

- **Bounded.** One deadline SHALL cover every queue the client flushes (events, and logs, metrics or spans where it has them). The SDK SHOULD share that deadline across every live client, so many clients don't add up. The value is SDK-defined.
- **Doesn't hold the process open.** At the deadline the SDK SHALL stop, start no further flush or retry, and abandon or cancel sends still in flight, as `shutdown` does when its timeout elapses. A drain also stops when a pass delivers nothing (Behavior step 3), so a failing endpoint gets one attempt. Undelivered records stay queued where the SDK keeps them.
- **Doesn't tear the client down unless the process is certainly ending.** Where the process can continue after the hook (Node's `beforeExit`), the client SHALL keep working: pollers, error tracking and other APIs keep running, and the client stays registered so a later natural exit flushes again. Where the hook is final, or fires because the client itself is being destroyed, the SDK MAY stop its workers or run its full `shutdown`.
- **Never fails the app.** The exit flush SHALL NOT throw, raise or reject, and SHALL NOT change the process exit status. Failures are logged.

The SDK SHALL NOT install the hook where the runtime has none, such as edge or serverless runtimes; there the app flushes through `waitUntil` or a platform wrapper. Explicit `shutdown` remains the guaranteed path: the exit flush is best effort and does not cover signals, forced exits such as `process.exit()`, crashes, or a frozen serverless runtime.

#### Scenario: Queued events are sent when the process exits on its own (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will accept the next ingestion request with status 200
- **GIVEN** the SDK is initialized with token "test-token" in a host process that has a natural-exit hook
- **AND** capture is called with event "Script Ran" and distinct ID "user-123"
- **WHEN** the host process ends on its own without calling flush or shutdown
- **THEN** the mock server should receive event "Script Ran"
- **AND** the process should exit with status 0

#### Scenario: A dead endpoint doesn't hold the process past the deadline (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will hold every ingestion request without responding
- **GIVEN** the SDK is initialized with token "test-token" in a host process that has a natural-exit hook
- **AND** capture is called with event "Script Ran" and distinct ID "user-123"
- **WHEN** the host process ends on its own without calling flush or shutdown
- **THEN** the process should exit within the SDK's exit-flush deadline plus a small margin
- **AND** the process should exit with status 0

#### Scenario: The client keeps working when the process continues after the hook (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will accept ingestion requests with status 200
- **GIVEN** the SDK is initialized with token "test-token" in a host process whose natural-exit hook can be followed by more work
- **AND** capture is called with event "First" and distinct ID "user-123"
- **WHEN** the natural-exit hook runs and the app then captures event "Later" with distinct ID "user-123"
- **THEN** the mock server should receive event "First"
- **AND** feature flags should still evaluate
- **WHEN** the host process ends on its own
- **THEN** the mock server should receive event "Later"

#### Scenario: Edge and serverless runtimes get no exit hook (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **GIVEN** the SDK is initialized with token "test-token" in an edge or serverless runtime that has no natural-exit hook
- **WHEN** capture is called with event "Request Handled" and distinct ID "user-123"
- **THEN** the SDK should not register a process-exit hook
- **AND** the event should be delivered only by a flush or shutdown the app runs, for example through `waitUntil`

