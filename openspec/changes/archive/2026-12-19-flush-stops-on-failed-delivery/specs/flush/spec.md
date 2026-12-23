## ADDED Requirements

### Requirement: A failing flush stops instead of draining events its own error handling captures

A `flush` SHALL return even when every delivery fails and the app's error callback (`on_error`, `error_handler`, or the SDK's equivalent) captures events from inside the failing flush. A server SDK SHALL meet these rules:

- **Bounded by the work it started with.** A flush SHALL stop after a bounded number of consecutive failed deliveries that removed nothing from the queue, rather than continuing on events enqueued after it started. The bound is SDK-defined and MAY be a single pass. A successful delivery resets it.
- **No nested drain.** A `capture` or `flush` call made while a flush of the same queue is running SHALL NOT start a second concurrent drain and SHALL NOT resend the batch in flight. Where flush returns a status, the re-entrant call SHALL report that it did not flush rather than block or recurse.
- **No empty batches.** A flush SHALL NOT send a request with no records. Where a flush can be suspended or can wait, and another drain empties the queue meanwhile, the suspended flush SHALL stop instead of sending an empty batch.
- **Reports the failure.** Where flush returns a status, it SHALL report failure when a delivery failed during the flush, not only when a supplied timeout elapsed. The same applies to a `shutdown` that returns a status.
- **Serialization errors are not delivery failures.** An event the SDK cannot encode SHALL be reported through the error callback and SHALL NOT count toward the bound above or stop the drain; the remaining batches SHALL still be attempted.
- **Shutdown still drains.** Because `shutdown` stops accepting new captures first, its drain SHALL still attempt the remaining queued batches after a failed delivery, bounded by the shutdown timeout rather than by the rule above.
- **Events stay queued.** Events the error callback captured, and events a stopped flush did not deliver, SHALL stay queued where the SDK keeps them, and SHALL be sent by a later flush once delivery recovers.

#### Scenario: A failing flush stops when its error callback captures events (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and an error callback that captures event "send_failed" for distinct ID "user-123"
- **AND** capture is called with event "Original" and distinct ID "user-123"
- **AND** the mock server will fail every ingestion request with status 500
- **WHEN** flush is called without a timeout
- **THEN** the call should return within the SDK's bound on consecutive failed deliveries
- **AND** the call should report that the flush did not succeed
- **AND** the event named "send_failed" should remain queued

#### Scenario: A flush called from the error callback does not start a second drain (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and an error callback that calls flush
- **AND** capture is called with event "Original" and distinct ID "user-123"
- **AND** the mock server will fail every ingestion request with status 500
- **WHEN** flush is called
- **THEN** the mock server should receive one ingestion request
- **AND** the flush called from the error callback should report that it did not flush

#### Scenario: A later flush sends the held events once delivery recovers (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and an error callback that captures event "send_failed" for distinct ID "user-123"
- **AND** capture is called with event "Original" and distinct ID "user-123"
- **AND** the mock server will fail every ingestion request with status 500
- **AND** flush is called and reports that it did not succeed
- **WHEN** the mock server will accept ingestion requests with status 200
- **AND** flush is called
- **THEN** the mock server should receive events:
  | event       |
  | Original    |
  | send_failed |
- **AND** the event queue should be empty after a successful flush
