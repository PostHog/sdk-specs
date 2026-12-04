## ADDED Requirements

### Requirement: Skipped optional survey questions record no answer

An SDK SHALL record an optional question the respondent leaves without an answer as unanswered,
with a null response value, for every question type. This covers the question's Skip action and an
empty submit where the renderer still allows one. It SHALL NOT record an empty
string for an open text question, an empty list for a multiple choice question, or any other
placeholder. The question's response properties on `survey sent` and `survey dismissed` SHALL be
null or omitted. Skipping SHALL discard any answer the respondent entered before skipping.

A response SHALL count as an answer only when it is not null and, for text, contains a
non-whitespace character, and, for a list of choices, contains at least one choice. A rating of `0`
is an answer. A blank text or empty list response SHALL be recorded as unanswered, whether the SDK's
own UI produced it or a host or wrapper renderer passed it to the SDK.

`$survey_partially_completed` on `survey dismissed` SHALL be true only when at least one question
has an answer. A survey that the respondent dismisses after only skipping questions SHALL be
reported with `$survey_partially_completed` false.

#### Scenario: Skipping an optional open text question records no answer
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a single optional open text question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** the user skips question "q1"
- **THEN** one event named "survey sent" should be enqueued
- **AND** the enqueued event property `$survey_response_q1` should be null or absent

#### Scenario: Skipping an optional multiple choice question records no answer
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a single optional multiple choice question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** the user skips question "q1"
- **THEN** one event named "survey sent" should be enqueued
- **AND** the enqueued event property `$survey_response_q1` should be null or absent

#### Scenario: Skipping discards an answer already entered
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a single optional open text question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** the user types "Great" into question "q1"
- **AND** the user skips question "q1"
- **THEN** one event named "survey sent" should be enqueued
- **AND** the enqueued event property `$survey_response_q1` should be null or absent

#### Scenario: Dismissing after only skipping is not a partial response
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional open text question "q1" followed by a question "q2"
- **AND** survey "survey-1" is visible
- **WHEN** the user skips question "q1"
- **AND** survey "survey-1" is dismissed
- **THEN** one event named "survey dismissed" should be enqueued
- **AND** the enqueued event properties should include:
  | property                    | value |
  | $survey_partially_completed | false |

#### Scenario: Dismissing after answering a question is a partial response
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional open text question "q1" followed by a question "q2"
- **AND** survey "survey-1" is visible
- **WHEN** the user submits question "q1" with response "Great"
- **AND** survey "survey-1" is dismissed
- **THEN** one event named "survey dismissed" should be enqueued
- **AND** the enqueued event properties should include:
  | property                    | value |
  | $survey_partially_completed | true  |

#### Scenario: A blank response from a wrapper renderer is recorded as unanswered
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK delegates survey rendering to a host UI layer
- **AND** survey "survey-1" has an optional open text question "q1" followed by a question "q2"
- **AND** survey "survey-1" is visible
- **WHEN** the host UI layer submits question "q1" with response ""
- **AND** survey "survey-1" is dismissed
- **THEN** one event named "survey dismissed" should be enqueued
- **AND** the enqueued event property `$survey_response_q1` should be null or absent
- **AND** the enqueued event properties should include:
  | property                    | value |
  | $survey_partially_completed | false |
