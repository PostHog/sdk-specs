@private @canonical_behavior @acceptance @local_feature_flag_evaluator @server
Feature: The project's timezone in local evaluation of config version 1 flags
  The definitions feed names the project's timezone in its top-level "timezone". A config
  version 1 date without an offset is read in that timezone when the SDK knows it, as the
  flags service reads it, and as before when the SDK does not know it.

  # Contract 12.1.0 of the rules v2 contract (posthog-sdk-test-harness#126) adds the feed's
  # "timezone". The definitions service serves each document as given.

  Background:
    Given an isolated SDK with empty persistent storage
    And the mock PostHog server is reset

  @case:<case_id>
  Scenario Outline: A config version 1 date without an offset is read in the feed's timezone
    Midnight on March 31 is 2024-03-30T23:00:00Z in Europe/Oslo and 2024-03-31T00:00:00Z
    in UTC. A missing timezone and a name that the runtime cannot resolve keep the result
    that local evaluation gave before the feed carried the timezone.

    Given the definitions service serves this typed document:
      """application/json
      {"definitions":{<timezone>"flags":[{"id":1,"key":"launch-window","active":true,"filters":{"groups":[{"properties":[{"key":"signed_up_at","type":"person","operator":"is_date_before","value":<value>}],"rollout_percentage":100}]}}],"group_type_mapping":{},"cohorts":{}}}
      """
    And the SDK is initialized for native local evaluation with JSON arguments:
      """application/json
      {"project_token":"phc_test_key","config":{"secret_key":"phx_test_key"}}
      """
    When the local flag getter is called with JSON arguments:
      """application/json
      {"key":"launch-window","distinct_id":"person-example","person_properties":{"signed_up_at":"<signed_up_at>"}}
      """
    Then the local flag getter should return JSON <result>
    And no remote flag evaluation path should have been requested

    Examples:
      | case_id                     | timezone                        | value                  | signed_up_at         | result |
      | v1-oslo-filter-date         | "timezone":"Europe/Oslo",       | "2024-03-31"           | 2024-03-30T23:30:00Z | false  |
      | v1-oslo-property-date       | "timezone":"Europe/Oslo",       | "2024-03-31T00:00:00Z" | 2024-03-31T00:30:00  | true   |
      | v1-no-timezone-filter-date  |                                 | "2024-03-31"           | 2024-03-30T23:30:00Z | true   |
      | v1-unresolvable-timezone    | "timezone":"Mars/Olympus_Mons", | "2024-03-31"           | 2024-03-30T23:30:00Z | true   |
