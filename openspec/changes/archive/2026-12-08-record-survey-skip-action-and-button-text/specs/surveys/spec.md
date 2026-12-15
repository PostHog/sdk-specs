## ADDED Requirements

### Requirement: Optional survey questions offer a Skip action

An SDK that renders built-in survey UI SHALL offer a distinct Skip control on an optional question,
separate from Submit, for every question type it renders: open text, rating, single choice, and
multiple choice. The Skip control SHALL be shown whether or not the question has an answer, and SHALL
be shown on an optional question that auto-submits (`skipSubmitButton`) on its own, so a question
with no submit button can still be skipped. Activating Skip SHALL record the question as unanswered
under **Skipped optional survey questions record no answer**, discarding any answer already entered.

Submit SHALL be disabled on an optional question until the question has an answer, using the same
definition of an answer as **Skipped optional survey questions record no answer** (not null;
non-whitespace text; a list with at least one choice; a rating of `0` counts). Submit SHALL keep the
survey's own button text (`submitButtonText` / `buttonText`) and SHALL NOT be relabeled as a skip. A
required question and a link question SHALL NOT show a Skip control.

The Skip control's label is the appearance field `appearance.skipButtonText`. When it is absent,
null, empty, or whitespace-only, the label SHALL default to "Skip". `skipButtonText` SHALL be
translatable per language under `translations[lang].skipButtonText`, the same mechanism used for
other survey appearance labels, and a translated label SHALL apply even when the survey sets no
`appearance`.

An SDK that does not render surveys itself but builds a display model for a host, wrapper, or
framework-native UI layer SHALL carry the resolved `skipButtonText` through that model so the
rendering layer shows the same control.

#### Scenario: An optional question shows a Skip control and disables Submit until answered
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional open text question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** a Skip control should be shown
- **AND** the Submit control should be disabled
- **AND** the Submit control should keep the survey's own submit button text

#### Scenario: An optional auto-submit question still offers Skip
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional single choice question "q1" with appearance field `skipSubmitButton` set to true
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** a Skip control should be shown

#### Scenario: A required question shows no Skip control
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a required open text question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** no Skip control should be shown

#### Scenario: A custom skip button text is used, falling back to "Skip"
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional rating question "q1"
- **AND** survey "survey-1" has appearance field `skipButtonText` set to "Not now"
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** the Skip control's label should be "Not now"

#### Scenario: A blank skip button text defaults to "Skip"
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional rating question "q1"
- **AND** survey "survey-1" has appearance field `skipButtonText` set to a whitespace-only string
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** the Skip control's label should be "Skip"

#### Scenario: A display model carries the skip button text through to a host renderer
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK delegates survey rendering to a host UI layer
- **AND** survey "survey-1" has appearance field `skipButtonText` set to "Not now"
- **WHEN** the display model for survey "survey-1" is built
- **THEN** the display model's `skipButtonText` should be "Not now"
