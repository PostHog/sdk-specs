## MODIFIED Requirements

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
