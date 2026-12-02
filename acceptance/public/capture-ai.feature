@public @canonical_behavior @acceptance @capture-ai @server
Feature: Capture AI
  Acceptance tests for the canonical capture_ai behavior across PostHog server SDKs.

  Background:
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset

  @server
  Scenario: capture_ai returns the event uuid and rides the AI route
    Given the SDK is initialized with token "test-token"
    When capture_ai is called with distinct id "user-123", event "$ai_generation", and properties:
      | property  | value |
      | $ai_model | gpt   |
    Then one event named "$ai_generation" should be enqueued on the AI route
    And the call should return the enqueued event's uuid
    And the enqueued event should include a timestamp and uuid

  @server @requires:null_property_omission
  Scenario: AI capture drops null-valued properties on its delivery route
    Given the SDK is initialized with token "test-token"
    And the SDK supports AI capture with no property-changing hooks or filters
    When capture_ai is called with distinct id "user-123", event "$ai_generation", and custom properties represented by JSON:
      """json
      {"test":null,"nested":{"drop":null},"items":["1",null,2]}
      """
    And the SDK is flushed
    Then one event named "$ai_generation" should be received on the AI batch endpoint
    And its custom properties should equal JSON:
      """json
      {"nested":{},"items":["1",null,2]}
      """
    And the analytics batch endpoint should receive no events

  @server
  Scenario: capture and capture_ai ride separate routes
    Given the SDK is initialized with token "test-token"
    When capture is called with distinct id "user-123", event "button_clicked"
    And capture_ai is called with distinct id "user-123", event "$ai_generation"
    And the SDK is flushed
    Then the analytics batch endpoint should receive only "button_clicked"
    And the AI batch endpoint should receive only "$ai_generation"

  @server
  Scenario: capture never reroutes AI-named events
    Given the SDK is initialized with token "test-token"
    When capture is called with distinct id "user-123", event "$ai_generation"
    And the SDK is flushed
    Then the analytics batch endpoint should receive "$ai_generation"
    And the AI batch endpoint should receive no events

  @server
  Scenario: capture_ai sends an oversized event without its content
    Given the SDK is initialized with token "test-token"
    When capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property larger than the per-event cap, and custom properties represented by JSON:
      """json
      {"$ai_model":"gpt"}
      """
    And the SDK is flushed
    Then one event named "$ai_generation" should be received on the AI batch endpoint
    And its properties should not include "$ai_input"
    And its properties should include "$ai_model" "gpt"
    And its properties should include "$ai_content_removal_reason" "event_too_large"
    And its "$ai_event_bytes_before_removal" should be an integer above the per-event cap
    And the SDK should log one warning naming the event and its byte sizes
    And the SDK should not report the event as dropped
    And the log output should not contain the event's property values

  @server
  Scenario: capture_ai replaces caller-supplied removal properties on an oversized event
    Given the SDK is initialized with token "test-token"
    When capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property larger than the per-event cap, and custom properties represented by JSON:
      """json
      {"$ai_content_removal_reason":"custom","$ai_event_bytes_before_removal":1}
      """
    And the SDK is flushed
    Then one event named "$ai_generation" should be received on the AI batch endpoint
    And its properties should not include "$ai_input"
    And its properties should include "$ai_content_removal_reason" "event_too_large"
    And its "$ai_event_bytes_before_removal" should be an integer above the per-event cap

  @server @requires:immediate_delivery
  Scenario: capture_ai sends an oversized event without its content on immediate delivery
    Given the SDK is initialized with token "test-token"
    And the SDK supports immediate delivery
    And capture_ai is configured for immediate delivery
    When capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property larger than the per-event cap, and custom properties represented by JSON:
      """json
      {"$ai_model":"gpt"}
      """
    And the immediate send completes
    Then one event named "$ai_generation" should be received on the AI batch endpoint
    And its properties should not include "$ai_input"
    And its properties should include "$ai_model" "gpt"
    And its properties should include "$ai_content_removal_reason" "event_too_large"
    And its "$ai_event_bytes_before_removal" should be an integer above the per-event cap
    And the SDK should not report the event as dropped

  @server
  Scenario: capture_ai drops an AI event still oversized without its content
    Given the SDK is initialized with token "test-token"
    When capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property of a few bytes, and a custom property larger than the per-event cap
    And the SDK is flushed
    Then the AI batch endpoint should receive no events
    And the SDK should report the drop or log the event name and byte size
    And the log output should not contain the event's property values

  @server
  Scenario: capture_ai drops an oversized AI event with no content properties
    Given the SDK is initialized with token "test-token"
    When capture_ai is called with distinct id "user-123", event "$ai_generation", and a custom property larger than the per-event cap
    And the SDK is flushed
    Then the AI batch endpoint should receive no events
    And the SDK should report the drop or log the event name and byte size
    And the log output should not contain the event's property values
