## Narrative alignment

When syncing this delta, note in **Behavior** item 4 that Android before 4.0 and Flutter before 6.0
were readiness-only, like Unity. In **Lifecycle behavior**, add to the Flutter note that it carries
the platform result's values and error state into the Dart result rather than dropping them.

The Android and Flutter surface variants and their error-aware classification are already recorded by
`record-android-flutter-error-aware-flag-listeners`.

## ADDED Requirements

### Requirement: Flags-loaded result on an error-aware listener

An error-aware flag-loaded listener SHALL receive, in the SDK's documented representation, all three
of: the keys of the enabled flags, the value of each enabled flag (`true` or its variant string), and
whether the latest load failed. The representation MAY be one result object (posthog-ios 4.0,
posthog-android 4.0, posthog-flutter 6.0 and posthog-react-native 5.0 each pass a
`PostHogFeatureFlagsLoaded` with `flags`, `variants` and `errorsLoading`) or separate arguments
(posthog-js browser passes the flag keys, the variants, and a context carrying `errorsLoading`). This
spec does not require one argument list across platforms. The simpler js-core callback, which has no
error indication, is outside this requirement.

A disabled flag SHALL be omitted from both the keys and the variants rather than carried with a
`false` value, so an empty result and "every flag is off" are the same observation. An SDK SHALL NOT
report a disabled flag as enabled to make the two distinguishable; a caller that needs the full map
reads it through the getter APIs.

The result SHALL describe the latest load on every invocation path, not only after a successful
remote load. A path that serves cached, bootstrapped or last-known values, including the replay to a
late-registered listener, SHALL carry those values, and when the latest load failed it SHALL report
the failure rather than present the retained values as freshly loaded. An SDK SHALL NOT substitute an
empty or synthesized success for a result it cannot determine. Classification of quota-limited and
partial-computation responses is SDK-specific.

Known gap: when posthog-js browser replays the current flags to a late-registered listener, it passes
no context, so a failed latest load is not reported there. posthog-flutter on web reads the missing
context as `errorsLoading: false`.

#### Scenario: Listener result carries the enabled flags and their variants
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** feature flags are loaded with values:
  | key        | value   |
  | beta-ui    | true    |
  | new-layout | variant |
- **THEN** payload-carrying feature flag listeners should receive flags:
  | key        | value   |
  | beta-ui    | true    |
  | new-layout | variant |
- **AND** error-aware feature flag listeners should not be told that loading flags errored

#### Scenario: A disabled flag is left out of the listener result
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** feature flags are loaded with values:
  | key     | value |
  | beta-ui | true  |
  | old-ui  | false |
- **THEN** error-aware feature flag listeners should receive flags:
  | key     | value |
  | beta-ui | true  |
- **AND** error-aware feature flag listeners should not receive flag "old-ui"
