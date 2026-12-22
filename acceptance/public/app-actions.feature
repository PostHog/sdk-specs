@public @canonical_behavior @acceptance @app-actions @client
Feature: App actions
  Acceptance tests for capturing app action runs, such as iOS App Intents and Android App Functions.

  Background:
    Given a fresh SDK acceptance test harness
    And persistent storage is empty
    And the mock PostHog server is reset

  Scenario: A successful run sends one event right away
    Given the SDK is initialized with token "test-token"
    When a wrapped app action "createNote" succeeds
    Then one event named "$app_action_invoked" should be captured
    And the SDK should start a flush

  Scenario: Only the first outcome is captured
    Given the SDK is initialized with token "test-token"
    And the platform reports the app action's outcome through a callback
    When a wrapped app action "createNote" reports "cancelled" and then "success"
    Then one event named "$app_action_invoked" should be captured
    And its "$app_action_outcome" should be "cancelled"

  Scenario: A successful run carries the required properties
    Given the SDK is initialized with token "test-token"
    When a wrapped app action "createNote" succeeds
    Then the "$app_action_invoked" event should include "$app_action_name" "createNote", "$app_action_outcome" "success" and "$app_action_is_error" false
    And it should include "$app_action_surface" and "$app_action_duration_ms"
    And it should not include "$app_action_error_type"

  Scenario: A failed run is an error
    Given the SDK is initialized with token "test-token"
    When a wrapped app action "createNote" fails with an error of type "SyncError" and message "secret note text"
    Then the "$app_action_invoked" event should include "$app_action_outcome" "error", "$app_action_is_error" true and "$app_action_error_type" "SyncError"
    And no property of the event should contain "secret note text"

  Scenario: A cancelled run is not an error
    Given the SDK is initialized with token "test-token"
    When a wrapped app action "createNote" is cancelled
    Then the "$app_action_invoked" event should include "$app_action_outcome" "cancelled" and "$app_action_is_error" false
    And it should not include "$app_action_error_type"

  Scenario: Parameters are left out by default
    Given the SDK is initialized with token "test-token"
    When a wrapped app action "createNote" succeeds without parameters passed to the wrapper
    Then the "$app_action_invoked" event should not include "$app_action_parameters"

  Scenario: Passed parameters are sent
    Given the SDK is initialized with token "test-token"
    When a wrapped app action "createNote" succeeds with parameter "note_id" set to "n1" passed to the wrapper
    Then the "$app_action_invoked" event should include "$app_action_parameters" with "note_id" set to "n1"

  Scenario: An error reaches the caller unchanged
    Given the SDK is initialized with token "test-token"
    When a wrapped app action "createNote" fails with an error of type "SyncError"
    Then the caller should receive the same error

  Scenario: An action runs before setup
    Given the SDK is not initialized
    When a wrapped app action "createNote" returns "note-1"
    Then the caller should receive "note-1"
    And no event should be captured
    And the SDK should log a warning that PostHog isn't set up
