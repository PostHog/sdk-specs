@public @canonical_behavior @acceptance @identify
Feature: Identify
  Acceptance tests for the canonical identify behavior across PostHog SDKs.

  @sdk:server @case:acceptance:server:identify:<case_id>
  Scenario Outline: Server identify sends a profile update for explicit distinct id
    Given an isolated SDK instance
    And the SDK is initialized with token "test-token" and flush threshold 20
    When identify is called with JSON arguments:
      """application/json
      {"distinct_id":"<distinct_id>","set":<properties>}
      """
    And pending captures are flushed
    Then exactly 1 capture request should have been received
    And the first request should contain exactly 1 parsed events
    And the first received event field "event" should equal "$identify"
    And the first received event field "distinct_id" should equal "<distinct_id>"
    And the first received event property "$set" should equal JSON <properties>

    Examples:
      | case_id       | distinct_id | properties                                                        |
      | scalar-values | user-123    | {"email":"user@test.test","active":false,"score":0,"note":null} |
      | nested-values | user-456    | {"preferences":{"theme":"dark"},"tags":["beta","team"]}         |

  @server
  Scenario: Server identify keeps person properties out of the event properties
    Given an isolated SDK instance
    And the SDK is initialized with token "test-token" and flush threshold 20
    When identify is called with JSON arguments:
      """application/json
      {"distinct_id":"user-123","set":{"email":"user@test.test","plan":"pro"}}
      """
    And pending captures are flushed
    Then exactly 1 capture request should have been received
    And the first request should contain exactly 1 parsed events
    And the first received event property "$set" should equal JSON {"email":"user@test.test","plan":"pro"}
    And the first received event should not have property "email"
    And the first received event should not have property "plan"
    And the first received event should have property "$lib"
    And the first received event should have property "$lib_version"

  @server
  Scenario: Server identify keeps caller event properties and person properties apart
    Given an isolated SDK instance
    And the SDK surface has a separate argument for the identify event's own properties
    And the SDK is initialized with token "test-token" and flush threshold 20
    When identify is called with JSON arguments:
      """application/json
      {"distinct_id":"user-123","set":{"plan":"pro"},"event_properties":{"source":"signup-form"}}
      """
    And pending captures are flushed
    Then exactly 1 capture request should have been received
    And the first received event property "$set" should equal JSON {"plan":"pro"}
    And the first received event property "source" should equal "signup-form"
    And the first received event should not have property "plan"

  @client
  Scenario: Client identify changes the current distinct id and sends identity properties
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset
    And the SDK is initialized with token "test-token"
    And the current distinct id is "anon-123"
    When identify is called with distinct id "user-123" and properties:
      | property | value          |
      | email    | user@test.test |
    Then get distinct id should return "user-123"
    And one event named "$identify" should be enqueued
    And the enqueued event properties should include:
      | property             | value          |
      | distinct_id          | user-123       |
      | $anon_distinct_id    | anon-123       |
      | $set.email           | user@test.test |

  @client
  Scenario: Identify while opted out updates identity and reloads flags without sending events
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset
    And the SDK is initialized with token "test-token"
    And the current distinct id is "anon-123"
    And analytics capture is opted out
    When identify is called with distinct id "user-123"
    Then get distinct id should return "user-123"
    And the mock server should receive a feature flag request for distinct id "user-123"
    And no event should be enqueued

  @client
  Scenario: Identify while opted out does not suppress the same properties after opt in
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset
    And the SDK is initialized with token "test-token"
    And the current distinct id is "anon-123"
    And analytics capture is opted out
    When identify is called with distinct id "user-123" and properties:
      | property | value          |
      | email    | user@test.test |
    And opt in is called
    And identify is called with distinct id "user-123" and properties:
      | property | value          |
      | email    | user@test.test |
    Then one event named "$set" should be enqueued
    And no event named "$identify" should be enqueued

  @sdk:server
  Scenario: Server identify without explicit or contextual identity generates a personless UUID
    Given an isolated SDK instance
    And the SDK is initialized with token "test-token" and flush threshold 20
    When identify is called with JSON arguments:
      """application/json
      {"set":{"source":"server"}}
      """
    And pending captures are flushed
    Then exactly 1 capture request should have been received
    And the first request should contain exactly 1 parsed events
    And the first received event field "event" should equal "$identify"
    And the first received event field "distinct_id" should be a UUID
    And the first received event property "$set" should equal JSON {"source":"server"}
    And the first received identify event disables person-profile processing

  @client
  Scenario: Client identify validates missing distinct id
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset
    And the SDK is initialized with token "test-token"
    When identify is called without a distinct id
    Then identity state should not change
    And no identity event should be enqueued
