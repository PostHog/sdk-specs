# Spec Delta

## ADDED Requirements

### Requirement: Opt-out discards queued events and cancels pending retries

Calling `optOut()` or `opt_out_capturing()` SHALL discard pending unsent items from in-memory and durable queues (such as analytics, AI, replay, log, and trace queues), cancel flush/retry timers without transmitting, and stop multi-batch drains before another batch (subject to browser `cookieless_mode` below). Later `optIn()` SHALL NOT resurrect discarded items, including after restart. OS-held crash reports stay under "Deferred crash reports honour consent at crash time".

#### Scenario: Pending queued batch is discarded on opt-out
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and request batching enabled
- **AND** capture is called with event "Queued Before Opt Out"
- **WHEN** opt out is called before the batch flushes
- **AND** flush is called and the flush interval elapses
- **THEN** no network request should be sent for "Queued Before Opt Out"

#### Scenario: Pending retry is cancelled on opt-out
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server fails the first ingestion request with status 500
- **AND** capture is called with event "Retry Before Opt Out"
- **AND** the initial attempt fails and schedules a retry
- **WHEN** opt out is called
- **AND** the retry backoff window elapses and connectivity recovery runs
- **THEN** no retry request should be sent for "Retry Before Opt Out"

#### Scenario: Durable queued events are not resurrected after restart and opt-in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a durable event queue
- **AND** capture is called with event "Persisted Before Opt Out"
- **WHEN** opt out is called
- **AND** the application is relaunched
- **AND** opt in is called
- **AND** flush is called
- **THEN** no network request should be sent for "Persisted Before Opt Out"

#### Scenario: Multi-batch drain stops before sending the next batch on opt-out
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and max batch size 1
- **AND** the mock server holds the first ingestion request until released
- **AND** capture is called with event "First Batch" and event "Second Batch"
- **WHEN** flush is started
- **AND** opt out is called while the request for "First Batch" is in flight
- **AND** the first ingestion request is released with status 200
- **THEN** no ingestion request should be sent for "Second Batch"

#### Scenario: Unload or shutdown after opt-out sends no discarded events
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and request batching enabled
- **AND** capture is called with event "Before Unload Opt Out"
- **WHEN** opt out is called
- **AND** page unload or shutdown runs
- **THEN** no network request or beacon should be sent for "Before Unload Opt Out"

### Requirement: In-flight pre-opt-out failures do not re-enqueue retries

Whenever `optOut()` or `opt_out_capturing()` takes effect (excluding browser cookieless no-ops or already-cookieless calls), an HTTP request already in flight MAY complete, as transport requests cannot reliably be recalled. If that pre-opt-out request later fails with a retryable status or transport error, the SDK SHALL NOT enqueue a retry or retain its events for later delivery, even when `optIn()` or cookieless capture runs before the failure callback.

#### Scenario: In-flight request failing after opt-out is not retried
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server holds the first ingestion request until released
- **AND** capture is called with event "In Flight Failure" and flushed immediately
- **WHEN** opt out is called while the request is in flight
- **AND** the mock server releases the in-flight request with status 500
- **AND** the retry backoff window elapses
- **THEN** no retry request should be sent for "In Flight Failure"

#### Scenario: In-flight request failing after opt-out and opt-in is not retried
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server holds the first ingestion request until released
- **AND** capture is called with event "In Flight Re-Opt-In" and flushed immediately
- **WHEN** opt out is called while the request is in flight
- **AND** opt in is called before the in-flight request completes
- **AND** the mock server releases the in-flight request with status 500
- **AND** the retry backoff window elapses and flush is called
- **THEN** no retry request should be sent for "In Flight Re-Opt-In"

### Requirement: Opt-out resets optimistic deduplication markers

Whenever `optOut()` or `opt_out_capturing()` takes effect (excluding browser cookieless no-ops or already-cookieless calls), the SDK SHALL clear optimistic client-side deduplication markers whose event may be unsent or unacknowledged — including `$feature_flag_called` and `$experiment_exposure` trackers, cached person-property hashes, and initial `$set_once` sent markers — so a later `optIn()` does not suppress future events. Markers written only after 2xx need not be cleared.

#### Scenario: Feature flag called event is not suppressed after opt-out drop and opt-in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and request batching enabled
- **AND** cached feature flags contain flag "beta-ui" with value true
- **AND** get feature flag "beta-ui" is called before flushing
- **WHEN** opt out is called
- **AND** opt in is called
- **AND** get feature flag "beta-ui" is called again
- **AND** flush is called
- **THEN** the mock server should receive one "$feature_flag_called" event for flag "beta-ui"

#### Scenario: Feature flag called event is not suppressed after an in-flight failure is abandoned on opt-out
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server holds the first ingestion request until released
- **AND** cached feature flags contain flag "beta-ui" with value true
- **AND** get feature flag "beta-ui" is called and flushed immediately so the queue is empty while the request is in flight
- **WHEN** opt out is called while the request is in flight
- **AND** the mock server releases the in-flight request with status 500
- **AND** opt in is called
- **AND** get feature flag "beta-ui" is called again
- **AND** flush is called
- **THEN** after opt-in the mock server should receive one accepted "$feature_flag_called" event for flag "beta-ui"
- **AND** no retry request should be sent for the failed pre-opt-out attempt

#### Scenario: Person properties are not suppressed after opt-out drop and opt-in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and request batching enabled
- **AND** person properties are captured before flushing
- **WHEN** opt out is called
- **AND** opt in is called
- **AND** the same person properties are captured again
- **AND** flush is called
- **THEN** the mock server should receive an event carrying those person properties

### Requirement: Browser cookieless on-reject preserves cookieless capture on opt-out

In browser SDKs with `cookieless_mode: 'on_reject'`, calling `opt_out_capturing()` while opted in SHALL discard pending non-cookieless queues and retries and suppress retries for in-flight non-cookieless failures before entering cookieless mode, then continue cookieless capture. Calling `opt_out_capturing()` while already cookieless SHALL preserve queued, retrying, and in-flight cookieless events. `cookieless_mode: 'always'` remains a no-op for `opt_out_capturing()`.

#### Scenario: Opting out from non-cookieless mode in cookieless on-reject discards pending non-cookieless events and continues cookieless capture
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** a fresh browser SDK initialized with `cookieless_mode: 'on_reject'` and request batching enabled
- **AND** the user is opted in (non-cookieless mode)
- **AND** capture is called with event "Pre-Reject Non-Cookieless Event"
- **WHEN** `opt_out_capturing()` is called before the batch flushes
- **AND** capture is called with event "Cookieless After Reject"
- **AND** the flush interval elapses
- **THEN** no network request should be sent for "Pre-Reject Non-Cookieless Event"
- **AND** the mock server should receive "Cookieless After Reject" as a cookieless event

#### Scenario: Calling opt-out while already in cookieless on-reject mode preserves queued cookieless events
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** a fresh browser SDK initialized with `cookieless_mode: 'on_reject'` and request batching enabled
- **AND** the SDK is already capturing in cookieless mode
- **AND** capture is called with event "Queued Cookieless Event"
- **WHEN** `opt_out_capturing()` is called before the batch flushes
- **AND** the flush interval elapses
- **THEN** the mock server should receive "Queued Cookieless Event" as a cookieless event

#### Scenario: Opt-out is a no-op in cookieless always mode
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** a fresh browser SDK initialized with `cookieless_mode: 'always'` and request batching enabled
- **AND** capture is called with event "Always Cookieless Event"
- **WHEN** `opt_out_capturing()` is called before the batch flushes
- **AND** the flush interval elapses
- **THEN** the mock server should receive "Always Cookieless Event"
