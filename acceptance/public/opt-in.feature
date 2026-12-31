@public @canonical_behavior @acceptance @opt_in @client
Feature: Opt In And Opt Out
  Acceptance tests for the canonical opt in and opt out behavior across PostHog SDKs.

  Background:
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset

  Scenario: Opt out prevents event capture and persists consent state
    Given the SDK is initialized with token "test-token"
    When opt out is called
    Then is opt out should return true
    And persistent storage should contain opt-out state "true"
    When capture is called with event "Blocked"
    Then no event should be enqueued

  Scenario: Opt in re-enables capture and persists consent state
    Given the SDK is initialized with token "test-token"
    And analytics capture is opted out
    When opt in is called
    Then is opt out should return false
    And persistent storage should contain opt-out state "false"
    When capture is called with event "Allowed"
    Then one event named "Allowed" should be enqueued

  Scenario: Opt out can clear local persistence when configured
    Given the SDK is initialized with token "test-token"
    And persistent storage contains identity and super properties
    When opt out is called with local data clearing enabled
    Then persisted identity and super properties should be cleared
    And analytics capture should be opted out

  Scenario: Pending queued batch is discarded on opt-out
    Given the SDK is initialized with token "test-token" and request batching enabled
    And capture is called with event "Queued Before Opt Out"
    When opt out is called before the batch flushes
    And flush is called and the flush interval elapses
    Then no network request should be sent for "Queued Before Opt Out"

  Scenario: Pending retry is cancelled on opt-out
    Given the SDK is initialized with token "test-token"
    And the mock server fails the first ingestion request with status 500
    And capture is called with event "Retry Before Opt Out"
    And the initial attempt fails and schedules a retry
    When opt out is called
    And the retry backoff window elapses and connectivity recovery runs
    Then no retry request should be sent for "Retry Before Opt Out"

  @bounded_durable_queue
  Scenario: Durable queued events are not resurrected after restart and opt-in
    Given the SDK is initialized with token "test-token" and a durable event queue
    And capture is called with event "Persisted Before Opt Out"
    When opt out is called
    And the application is relaunched
    And opt in is called
    And flush is called
    Then no network request should be sent for "Persisted Before Opt Out"

  Scenario: Multi-batch drain stops before sending the next batch on opt-out
    Given the SDK is initialized with token "test-token" and max batch size 1
    And the mock server holds the first ingestion request until released
    And capture is called with event "First Batch" and event "Second Batch"
    When flush is started
    And opt out is called while the request for "First Batch" is in flight
    And the first ingestion request is released with status 200
    Then no ingestion request should be sent for "Second Batch"

  Scenario: Unload or shutdown after opt-out sends no discarded events
    Given the SDK is initialized with token "test-token" and request batching enabled
    And capture is called with event "Before Unload Opt Out"
    When opt out is called
    And page unload or shutdown runs
    Then no network request or beacon should be sent for "Before Unload Opt Out"

  Scenario: In-flight request failing after opt-out is not retried
    Given the SDK is initialized with token "test-token"
    And the mock server holds the first ingestion request until released
    And capture is called with event "In Flight Failure" and flushed immediately
    When opt out is called while the request is in flight
    And the mock server releases the in-flight request with status 500
    And the retry backoff window elapses
    Then no retry request should be sent for "In Flight Failure"

  Scenario: In-flight request failing after opt-out and opt-in is not retried
    Given the SDK is initialized with token "test-token"
    And the mock server holds the first ingestion request until released
    And capture is called with event "In Flight Re-Opt-In" and flushed immediately
    When opt out is called while the request is in flight
    And opt in is called before the in-flight request completes
    And the mock server releases the in-flight request with status 500
    And the retry backoff window elapses and flush is called
    Then no retry request should be sent for "In Flight Re-Opt-In"

  Scenario: Feature flag called event is not suppressed after opt-out drop and opt-in
    Given the SDK is initialized with token "test-token" and request batching enabled
    And cached feature flags contain flag "beta-ui" with value true
    And get feature flag "beta-ui" is called before flushing
    When opt out is called
    And opt in is called
    And get feature flag "beta-ui" is called again
    And flush is called
    Then the mock server should receive one "$feature_flag_called" event for flag "beta-ui"

  Scenario: Feature flag called event is not suppressed after an in-flight failure is abandoned on opt-out
    Given the SDK is initialized with token "test-token"
    And the mock server holds the first ingestion request until released
    And cached feature flags contain flag "beta-ui" with value true
    And get feature flag "beta-ui" is called and flushed immediately so the queue is empty while the request is in flight
    When opt out is called while the request is in flight
    And the mock server releases the in-flight request with status 500
    And opt in is called
    And get feature flag "beta-ui" is called again
    And flush is called
    Then after opt-in the mock server should receive one accepted "$feature_flag_called" event for flag "beta-ui"
    And no retry request should be sent for the failed pre-opt-out attempt

  Scenario: Person properties are not suppressed after opt-out drop and opt-in
    Given the SDK is initialized with token "test-token" and request batching enabled
    And person properties are captured before flushing
    When opt out is called
    And opt in is called
    And the same person properties are captured again
    And flush is called
    Then the mock server should receive an event carrying those person properties

  @browser
  Scenario: Opting out from non-cookieless mode in cookieless on-reject discards pending non-cookieless events and continues cookieless capture
    Given a fresh browser SDK initialized with cookieless_mode "on_reject" and request batching enabled
    And the user is opted in (non-cookieless mode)
    And capture is called with event "Pre-Reject Non-Cookieless Event"
    When opt out is called before the batch flushes
    And capture is called with event "Cookieless After Reject"
    And the flush interval elapses
    Then no network request should be sent for "Pre-Reject Non-Cookieless Event"
    And the mock server should receive "Cookieless After Reject" as a cookieless event

  @browser
  Scenario: Calling opt-out while already in cookieless on-reject mode preserves queued cookieless events
    Given a fresh browser SDK initialized with cookieless_mode "on_reject" and request batching enabled
    And the SDK is already capturing in cookieless mode
    And capture is called with event "Queued Cookieless Event"
    When opt out is called before the batch flushes
    And the flush interval elapses
    Then the mock server should receive "Queued Cookieless Event" as a cookieless event

  @browser
  Scenario: Opt-out is a no-op in cookieless always mode
    Given a fresh browser SDK initialized with cookieless_mode "always" and request batching enabled
    And capture is called with event "Always Cookieless Event"
    When opt out is called before the batch flushes
    And the flush interval elapses
    Then the mock server should receive "Always Cookieless Event"
