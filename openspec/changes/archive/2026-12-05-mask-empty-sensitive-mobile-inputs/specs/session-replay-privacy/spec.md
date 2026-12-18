## ADDED Requirements

### Requirement: A sensitive mobile text input is masked while it is empty

Native mobile replay SHALL decide an editable text input's mask rectangle from the input's sensitivity alone, and SHALL NOT make it conditional on the input currently holding text or a placeholder. An input is sensitive here through the all-text-inputs flag, an explicit mask marker such as `ph-no-capture`, secure text entry, or a sensitive content type such as an email address or a password. A sensitive input that is empty when masks are measured SHALL get the same mask rectangle as a filled one.

Masks are measured on the main thread before the frame is rendered, and some capture paths render later. Autofill, the keyboard, or app code can fill an empty input between the two, and an input left unmasked for being empty then renders its value unredacted. This is the "fail closed for uncertain snapshots" rule of Behavior item 11 applied to an input whose content the measurement cannot yet see.

A masked input SHALL still be walked for its subviews, so a subview drawn outside the input's bounds stays masked.

A non-editable text view that is sensitive only through a category flag or a mask marker MAY keep a text-presence check, because its content cannot change between measurement and rendering. One that is sensitive through secure text entry or a sensitive content type SHALL be masked while empty, like any other input.

An empty sensitive input therefore renders as a masked block rather than an empty field.

This applies to every SDK whose native mobile replay measures these masks, including wrapper SDKs that delegate capture to posthog-ios or posthog-android (posthog-react-native, posthog-flutter, posthog-kmp). posthog-android has never applied a text-presence check to a sensitive input; posthog-ios 4.x applies this from [#1153](https://github.com/PostHog/posthog-ios/pull/1153).

#### Scenario: An empty sensitive input filled after masks are measured stays masked
- **GIVEN** mobile session replay is recording
- **AND** a sensitive text input is empty and has no placeholder when mask rectangles are measured
- **WHEN** the input is filled before that frame renders
- **THEN** the recorded frame masks the input's rectangle
- **AND** the frame does not contain the input's text

#### Scenario: An empty input is masked by the all-text-inputs flag
- **GIVEN** mobile session replay is recording
- **AND** the resolved all-text-inputs flag is `true`
- **WHEN** a replay frame is captured with an empty text input that has no placeholder
- **THEN** the input's rectangle is masked

#### Scenario: An empty input that is not sensitive is not masked
- **GIVEN** mobile session replay is recording
- **AND** the resolved all-text-inputs flag is `false`
- **WHEN** a replay frame is captured with an empty text input that is not secure, not marked, and has no sensitive content type
- **THEN** the input's rectangle is not masked
