## MODIFIED Requirements

### Requirement: Flag leg

A group's `flag` leg SHALL be satisfied by the following rules, applied to the resolved flag
value. When the value is a boolean, the leg is satisfied by `true` and not by `false`, whether or
not the leg configures a variant. When the value is a string, a `{ flag, variant }` object is
satisfied only when the value equals that variant, and a flag key with no variant is satisfied by
any non-empty string. A missing flag is not satisfied, and a quota-limited response is handled as
for the V1 linked flag. Unlike the V1 linked flag in `session-replay-ingestion-controls`, a boolean
`true` satisfies a leg that configures a variant. This can occur when a flag changes from
multivariate to boolean after the group was saved, because nothing clears the stored variant, or
when the Team API stores a variant for a flag that is not multivariate. The leg is then satisfied
for every user the flag returns `true` for, including users outside the originally configured
variant. This is a deliberate fail-open choice that matches the shipped SDKs. The SDK SHALL read
the flag value from the loaded flags. The leg is re-evaluated when feature flags change.

The SDK SHALL NOT send `$feature_flag_called` when it evaluates a group's flag leg, for any flag
and whatever the SDK's switch for flag-called events says, by every rule of "Linked feature flag
gating" in `session-replay-ingestion-controls`: the read sends no event, does not mark the dedupe of
`feature-flag-called-tracker`, and leaves no marker. This holds for a `{ flag, variant }` leg whose
flag has a boolean value, for two groups that name two flags, for any SDK-internal read of a flag-leg flag
on posthog-ios and posthog-android while the app has replay off locally, and for the V1 `linkedFlag` that trigger
groups ignore. The application's own read of the same flag SHALL still send its event.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `90117b1089d96f13183540e1c1f7664a7c6800ba`
(`packages/browser-common/src/replay/trigger-matching.ts:530` reports the flag from the flags
callback through `_reportFlagCalled`, `:572-588`, which reads `featureFlags.getFeatureFlag(flag)` and
sends the event; the group matcher reuses the same `LinkedFlagMatching`, so the pending posthog-js
change that removes the call stops the report for the V1 linked flag and for every flag leg). The
no-report rule is decided by the experiments team (PostHog/posthog-js#6138), and the archived change
`report-replay-linked-flag-as-called` is reversed. No merged SDK test covers it yet.

The boolean value with a configured variant: posthog-js `origin/main` `66c908867a1d6ed86448c9f749360892df3756b1`
(`packages/browser-common/src/replay/trigger-matching.ts:483-484`) checks
`isBoolean(variantForFlagKey)` before it compares `linkedVariant`, so a boolean value decides the
match whatever variant is configured.
posthog-android `origin/main` `2096bec46`
(`posthog/src/main/java/com/posthog/internal/replay/PostHogTriggerGroupsEvaluator.kt:325`,
`is Boolean -> value`) and posthog-ios `origin/main` `e0a11adb99`
(`PostHog/Replay/PostHogTriggerGroupsEvaluator.swift:260-261`) do the same. The V1 linked flag
differs across SDKs. posthog-js V1 uses the same `LinkedFlagMatching`, so a boolean `true` matches.
posthog-android `origin/main` `f7c80566f5`
(`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:272-273`), posthog-ios
`origin/main` `c9f13f9d64` (`PostHog/PostHogRemoteConfig.swift:429-430`), and posthog-react-native
at posthog-js `origin/main` `c281db5217` (`packages/react-native/src/posthog-rn.ts:1204`) require
the V1 value to equal the variant string, so a boolean `true` does not satisfy a V1 `{ flag, variant }`. The flags
service also resolves the analogous flag-dependency filter the other way: a string filter never
matches a boolean value (posthog `origin/master` `9b690de036`,
`rust/feature-flags/src/flags/flag_matching_utils.rs:910-911`). At the same ref, the Team API
accepts a `variant` on a group flag without a check of the flag type
(`posthog/api/team/session_recording_settings.py:219-230`). Why the case is
reachable, at posthog `origin/master` `fa4a501d8c`: the flags service returns boolean `true` only
for a match with no variant (`rust/feature-flags/src/flags/flag_matching.rs:139-143`), variant
rollout percentages must sum to 100 (`products/feature_flags/backend/filters_validation.py:82-88`),
and the UI offers a variant only for a multivariate flag
(`frontend/src/lib/components/IngestionControls/triggers/FlagTrigger/VariantSelector.tsx:63`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/triggerGroups.test.ts:97`
("should create matcher with feature flag" — boolean form). The `{ flag, variant }` form inside a
group: No posthog-js test on `origin/main` covers this; decision-based (the source reuses
`LinkedFlagMatching`, whose variant handling the V1 requirement already covers). Boolean `true`
with a configured variant: No posthog-js test on `origin/main` covers this; source only.
posthog-android `origin/main` `f7c80566f5`
(`posthog/src/test/java/com/posthog/internal/replay/PostHogTriggerGroupsEvaluatorTest.kt:275-282`)
and posthog-ios `origin/main` `c9f13f9d64`
(`PostHogTests/PostHogTriggerGroupsEvaluatorTests.swift:287-295`) cover it ("flag leg with variant
matches the variant or a boolean true").

#### Scenario: A boolean flag leg activates a group
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: A flag leg with a variant must match the variant
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with flag condition "replay-flag" variant "test" and a sample rate of 1.0
- **AND** feature flag "replay-flag" resolves to variant "control" for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: A boolean true flag value satisfies a flag leg with a variant
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with flag condition "replay-flag" variant "test" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: A flag leg sends no usage event
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: A variant flag leg whose flag has a boolean value sends no usage event
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with flag condition "replay-flag" variant "test" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: Two groups that name two flags send no usage event
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group "A" with boolean flag condition "flag-a" and a sample rate of 1.0
- **AND** the remote config configures a trigger group "B" with boolean flag condition "flag-b" and a sample rate of 1.0
- **AND** feature flag "flag-a" is enabled for the user
- **AND** feature flag "flag-b" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "flag-a"
- **AND** no event named "$feature_flag_called" should be enqueued for flag "flag-b"

#### Scenario: Mobile sends no usage event for a flag leg with replay off locally
- **GIVEN** the SDK is initialized with token "test-token" and session replay disabled in local config
- **AND** feature flag events are enabled
- **AND** the application has not called `startSessionRecording()`
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "session-replay-flag" and a sample rate of 1.0
- **WHEN** a flags response arrives in which feature flag "session-replay-flag" is enabled for the user
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "session-replay-flag"
- **AND** session recording should not be active

#### Scenario: The application read of a flag leg's flag still sends a usage event
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **WHEN** get feature flag "replay-flag" is called
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"

### Requirement: No group evaluation before replay is enabled or started

The SDK SHALL NOT evaluate trigger groups while session replay is disabled in the local
configuration (the browser `disable_session_recording`, the mobile `sessionReplay = false`) and the
application has not called `startSessionRecording()`: a captured event SHALL NOT match an event leg, and no remembered-screen check SHALL run (see "Remembered screen (mobile)"). A
group that such an event would have matched stays pending. After `startSessionRecording()`, the SDK
SHALL evaluate trigger groups as in the rest of this capability; the explicit start runs the
remembered-screen check. With session replay enabled in the local
configuration, this requirement does not apply.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `6cd9664513`
(`packages/browser/src/extensions/replay/session-recording.ts:155-160`: `_isRecordingEnabled` is
false while `disable_session_recording` is set; `:172-205`: `startIfEnabledOrStop` then stops
without loading the recorder; `external/lazy-loaded-session-recorder.ts:1357-1361`: the
`eventCaptured` trigger listener exists only in the loaded recorder).

Covering test: no posthog-js test on `origin/main` covers an event captured before the start;
the behavior follows from the code path above.

#### Scenario: An event before the explicit start does not activate a group
- **GIVEN** session replay is disabled in the local configuration
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "checkout_started" and a sample rate of 1.0
- **WHEN** the client captures an event named "checkout_started"
- **AND** the application calls `startSessionRecording()`
- **THEN** session recording should not be active because the group is pending
- **WHEN** the client captures an event named "checkout_started"
- **THEN** session recording should be active
