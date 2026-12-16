## RENAMED Requirements

- FROM: `### Requirement: Survey targeting flag reads emit no usage event`
- TO: `### Requirement: Survey eligibility flag reads emit no usage event`

## MODIFIED Requirements

### Requirement: Survey eligibility flag reads emit no usage event

The SDK SHALL NOT send the feature flag usage event (`$feature_flag_called`) when it reads a
feature flag to decide whether a survey is eligible. This applies to every eligibility read,
whichever field of the survey definition carried the key — the linked flag, the targeting flag, the
internal targeting flag, or an entry in `feature_flag_keys` — and whatever the key's prefix.

The usage event is deduped once per flag value, and on web the dedupe persists across page loads.
An SDK-internal read that sends the event spends that slot, so a later read by the application sends
nothing, and an experiment that exposes users from the event counts a user the application never
exposed (PostHog/posthog-js#6138). The SDK SHALL therefore read the flag in a way that sends no
event and does not mark the dedupe of `feature-flag-called-tracker`. The SDK SHALL NOT replace the
event with a marker property or a separate event.

The separate read that resolves a linked flag's **variant** SHALL also send no usage event.

The suppression is per read. It SHALL NOT change the client-level flag event setting, and the
application's own read of the same flag SHALL still send its usage event under that setting and
the dedupe, whether or not a survey read the flag first. A flag that only surveys read therefore
has no usage event, and the project's flag usage (last called) shows nothing for it. This is
accepted.

This requirement applies to SDKs that own a survey display lifecycle. Wrapper SDKs whose survey
eligibility runs inside the SDK they wrap conform through that SDK.

Reference: posthog-js `origin/main` `90117b1089d96f13183540e1c1f7664a7c6800ba`
(`packages/browser-common/src/surveys-renderer.tsx:807-809` reads the key with
`send_event: !flagKey.startsWith(SURVEY_TARGETING_FLAG_PREFIX)`, which suppresses only the
`survey-targeting-` prefix, and `:812` reads the variant with `send_event: false`). The pending
posthog-js change sends `send_event: false` for every key. Today only the `survey-targeting-` prefix is silent there, and
every other key still sends the event. An SDK that implements the prefix rule only, such as
posthog-android (`matchesFeatureFlags` at the SHA recorded in `compliance/posthog-android.md`; the prefix rule came from PostHog/sdk-specs#181), needs the same change.

Covering tests: posthog-js `packages/browser-common/tests/surveys-integration.spec.ts:975`
(a regular key), `:1014` (a key without the prefix) and `:1021` (a key with the prefix inside it), each
asserting `send_event: true`; the pending change
flips these three to `send_event: false`. The `survey-targeting-` prefix tests in the same
`describe` already assert `send_event: false`.

#### Scenario: A targeting flag read emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key                     | value |
  | survey-targeting-abc123 | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the targeting flag "survey-targeting-abc123"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "survey-targeting-abc123"

#### Scenario: An ordinary linked flag read emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "beta-program"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"

#### Scenario: A key that only contains the old prefix emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key                            | value |
  | legacy-survey-targeting-abc123 | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "legacy-survey-targeting-abc123"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "legacy-survey-targeting-abc123"

#### Scenario: A feature_flag_keys entry emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | true  |
- **AND** cached surveys include an active survey "survey-1" whose feature_flag_keys include "beta-program"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"

#### Scenario: A targeting flag without the prefix emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key            | value |
  | beta-targeting | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the targeting flag "beta-targeting"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-targeting"

#### Scenario: An internal targeting flag read emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key                     | value |
  | internal-beta-targeting | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the internal targeting flag "internal-beta-targeting"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "internal-beta-targeting"

#### Scenario: A linked flag variant lookup emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | test  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "beta-program" matching variant "test"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"

#### Scenario: The application read of the same flag still emits a usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "beta-program"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"
- **WHEN** get feature flag "beta-program" is called
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "beta-program"

#### Scenario: Globally disabled flag events stay disabled for the application read
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are disabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "beta-program"
- **WHEN** survey eligibility is evaluated
- **AND** get feature flag "beta-program" is called
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"
