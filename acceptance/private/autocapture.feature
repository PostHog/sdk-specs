@private @canonical_behavior @acceptance @autocapture @client
Feature: Autocapture
  Acceptance tests for the canonical autocapture behavior across PostHog SDKs.

  Background:
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset

  Scenario: Eligible browser click emits an autocapture event
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user clicks a browser element described by:
      | field      | value        |
      | tag        | button       |
      | label      | Sign up      |
      | screen     | Home         |
    Then one event named "$autocapture" should be enqueued
    And the enqueued event properties should include:
      | property       | value   |
      | $event_type    | click   |
      | $screen_name   | Home    |
    And the enqueued event should include sanitized element hierarchy metadata

  Scenario: Eligible mobile touch emits an autocapture event
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user taps a mobile element handled by touch autocapture described by:
      | field      | value        |
      | tag        | button       |
      | label      | Sign up      |
      | screen     | Home         |
    Then one event named "$autocapture" should be enqueued
    And the enqueued event properties should include:
      | property       | value   |
      | $event_type    | touch   |
      | $screen_name   | Home    |
    And the enqueued event should include sanitized element hierarchy metadata

  Scenario: No-capture markers suppress autocapture
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user interacts with an element marked no-capture
    Then no event named "$autocapture" should be enqueued

  Scenario: Sensitive input values are not captured
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user interacts with a password input containing "secret-password"
    Then no enqueued autocapture property should contain "secret-password"

  # The six value-filtering scenarios below use steps no adapter binds yet (visible text, captured
  # attribute values, and the captured element text assertions). The feature is not opted into the
  # integration suite, so nothing runs them today.
  Scenario: A card number inside element text is removed and the rest kept
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user interacts with an element whose visible text is "Pay with 4111 1111 1111 1111 now"
    Then one event named "$autocapture" should be enqueued
    And no enqueued autocapture property should contain "4111 1111 1111 1111"
    And the captured element text should still contain "Pay with"

  Scenario: Text with nothing sensitive in it is captured unchanged
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user interacts with an element whose visible text is "Card ending 1111"
    Then one event named "$autocapture" should be enqueued
    And the captured element text should equal "Card ending 1111"

  Scenario: An attribute holding a card number is not captured and the element is
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user interacts with an element carrying a captured attribute whose value is "4111111111111111"
    Then one event named "$autocapture" should be enqueued
    And no enqueued autocapture property should contain "4111111111111111"

  Scenario: A whole-value social security number is not captured
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user interacts with an element carrying a captured attribute whose value is "123-45-6789"
    Then one event named "$autocapture" should be enqueued
    And no enqueued autocapture property should contain "123-45-6789"

  Scenario: A UUID whose digit groups read as a card number is kept
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user interacts with an element carrying a captured attribute whose value is a UUID whose digit groups form a Luhn-valid card number
    Then one event named "$autocapture" should be enqueued
    And the captured attribute value should equal the UUID

  Scenario: An over-length value is dropped without being scanned
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When the user interacts with an element carrying a captured attribute whose value is longer than 100000 characters
    Then one event named "$autocapture" should be enqueued
    And that attribute value should not be captured

  Scenario: Repeated setup does not install duplicate autocapture observers
    Given the SDK is initialized with token "test-token" and autocapture enabled
    When setup is called again with autocapture enabled
    And the user interacts with an element described by:
      | field | value  |
      | tag   | button |
    Then exactly one event named "$autocapture" should be enqueued for that interaction
