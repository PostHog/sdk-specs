## ADDED Requirements

### Requirement: Open choice label is shown as written

An SDK that renders built-in survey UI SHALL show the label of a single or multiple choice question's
open choice (`hasOpenChoice`) exactly as the survey defines it. It SHALL NOT add punctuation, such as
a trailing colon, to the label. A label that already ends in punctuation SHALL be shown unchanged,
without the punctuation doubled.

#### Scenario: An open choice label is shown without an added colon
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a single choice question "q1" with choices "A" and an open choice "Other"
- **AND** survey "survey-2" has a single choice question "q1" with choices "A" and an open choice "Other:"
- **WHEN** surveys "survey-1" and "survey-2" are rendered
- **THEN** the open choice of survey "survey-1" should be labeled "Other"
- **AND** the open choice of survey "survey-2" should be labeled "Other:"
