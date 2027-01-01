@public @canonical_behavior @acceptance @group @client
Feature: Group
  Acceptance tests for the canonical group behavior across PostHog SDKs.

  Background:
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset

  Scenario: Group stores group context for future events
    Given the SDK is initialized with token "test-token"
    When group is called with type "company" and key "company-123"
    Then registered groups should include:
      | group_type | group_key   |
      | company    | company-123 |
    When capture is called with event "Viewed Dashboard"
    Then the enqueued event property "$groups" should include group "company" with key "company-123"

  Scenario: Group can include group properties
    Given the SDK is initialized with token "test-token"
    When group is called with type "company", key "company-123", and properties:
      | property | value |
      | plan     | pro   |
    Then one event named "$groupidentify" should be enqueued
    And the enqueued event property "plan" should equal "pro"
    And future events should include group "company" with key "company-123"

  Scenario: Replacing a group key drops that group type's cached flag properties
    Given the SDK is initialized with token "test-token"
    And group is called with type "company", key "company-a", and properties:
      | property | value      |
      | plan     | enterprise |
    When group is called with type "company" and key "company-b"
    And reload feature flags is called
    Then the feature flag request should include group "company" with key "company-b"
    And the feature flag request should not include a group property "plan" for group type "company"

  Scenario: Another group type keeps its cached flag properties
    Given the SDK is initialized with token "test-token"
    And group is called with type "project", key "project-1", and properties:
      | property | value |
      | tier     | gold  |
    And group is called with type "company", key "company-a", and properties:
      | property | value      |
      | plan     | enterprise |
    When group is called with type "company" and key "company-b"
    And reload feature flags is called
    Then the feature flag request should include group property "tier" with value "gold" for group type "project"
    And the feature flag request should not include a group property "plan" for group type "company"

  Scenario: A numerically equal group key keeps the cached flag properties
    Given the SDK is initialized with token "test-token"
    And group is called with type "company", key 42, and properties:
      | property | value      |
      | plan     | enterprise |
    When group is called with type "company" and key "42"
    And reload feature flags is called
    Then the feature flag request should include group property "plan" with value "enterprise" for group type "company"

  Scenario: The first group call for a type keeps properties set before it
    Given the SDK is initialized with token "test-token"
    And set group properties for flags is called for group type "company" with properties:
      | property | value      |
      | plan     | enterprise |
    When group is called with type "company" and key "company-a"
    And reload feature flags is called
    Then the feature flag request should include group property "plan" with value "enterprise" for group type "company"

  Scenario: Group rejects missing type or key
    Given the SDK is initialized with token "test-token"
    When group is called without a group key
    Then group context should not change
    And the SDK should record a validation warning
