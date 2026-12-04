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

The SDK SHALL report each flag that a group's flag leg names as called, by every rule of "Linked
feature flag gating" in `session-replay-ingestion-controls`: the ordinary flag-called path and the
switch for flag-called events, the value and no-value rules (with the exception to
`feature-flag-called-tracker`), no skipped flag key, the order after the committed `/flags` state,
the second event on a changed value, the `reset()` SHOULD, the MAY to skip the report during a
failed or stale flags load, and the exposure effect. The flag-leg
report differs from the V1 report only as follows:

- The SDK SHALL report each distinct flag once per evaluation, not once per group. Events cannot
  show this: the tracker dedupe collapses a repeated report of the same value, so no scenario
  covers it.
- A `{ flag, variant }` leg whose flag has a boolean value SHALL be reported with that value. The
  mobile V1 exception does not apply to flag legs.
- posthog-ios and posthog-android SHALL report the flag legs on each path where they report the V1
  linked flag: the cached config at start-up, the remote config, and the `/flags` response. As for
  the V1 linked flag, the report at start-up sends nothing on posthog-ios and posthog-android. This
  holds also when the app has replay off locally. The report does not match the leg, activate a
  group, or start recording.
- The V1 `linkedFlag` is not applied under trigger groups (see "Ignore the V1 gating fields under
  trigger groups"), and the SDK SHALL NOT report it.
- In a hybrid SDK, the layer that owns the replay gating decision for the groups reports the flag
  legs (see "Hybrid (multi-layer) SDK ingestion controls" in `session-replay-ingestion-controls`,
  and "Hybrid SDKs").

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `66c908867a1d6ed86448c9f749360892df3756b1`
(`packages/browser-common/src/replay/trigger-matching.ts:611` constructs a `LinkedFlagMatching`
for the group matcher and `:630` feeds it `linkedFlag: group.conditions.flag`, so the group reuses
the V1 matcher unchanged; the matcher reads the flag from the `variants` map that `onFeatureFlags`
passes to its callback, `:477-501`). `@posthog/browser` builds the same group strategy
(`packages/browser-next/src/products/session-recording/recorder.ts:304-305`).

The report is decided, not taken from posthog-js. posthog-js and `@posthog/browser` at that SHA
send no event for a flag leg: no code under `packages/browser-common/src/replay/`,
`packages/browser/src/extensions/replay/` or `packages/browser-next/src/products/session-recording/`
calls `getFeatureFlag` or `isFeatureEnabled`, the reads that send `$feature_flag_called`. The spec
treats that as a gap. No merged SDK code ships this report for trigger groups yet; posthog-ios and
posthog-android report the V1 `linkedFlag` only (`PostHog/PostHogRemoteConfig.swift:402-456`,
`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:238-295`, read at the SHAs given
in "Linked feature flag gating"). The order after the committed `/flags` state follows
PostHog/posthog-ios#1140 and PostHog/posthog-android#1013, which fix it for the V1 report. The rest
of the requirement is decision-based, and no merged test covers it.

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

#### Scenario: One group's flag leg is reported as called
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "true"

#### Scenario: A variant flag leg whose flag has a boolean value is reported with that value
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with flag condition "replay-flag" variant "test" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "true"

#### Scenario: Two groups that name two flags produce one report each
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group "A" with boolean flag condition "flag-a" and a sample rate of 1.0
- **AND** the remote config configures a trigger group "B" with boolean flag condition "flag-b" and a sample rate of 1.0
- **AND** feature flag "flag-a" is enabled for the user
- **AND** feature flag "flag-b" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "flag-a"
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "flag-b"

#### Scenario: A disabled client-level feature flag event setting suppresses the flag leg report
- **GIVEN** session replay is enabled
- **AND** the client-level feature flag event setting is disabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: A flag leg with no value sends no event
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** the loaded feature flags contain no value for "replay-flag"
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: Mobile reports a flag leg with replay off locally
- **GIVEN** the SDK is initialized with token "test-token" and session replay disabled in local config
- **AND** the application has not called `startSessionRecording()`
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "session-replay-flag" and a sample rate of 1.0
- **WHEN** a flags response arrives in which feature flag "session-replay-flag" is enabled for the user
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "session-replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "session-replay-flag" with value "true"
- **AND** session recording should not be active

#### Scenario: Repeated recording decisions send no further event
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **AND** the SDK resolves whether to record the current session again without a flags load
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: The V1 linked flag is not reported under trigger groups
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "group-flag" and a sample rate of 1.0
- **AND** the remote config also sets V1 linked flag "v1-flag"
- **AND** feature flag "group-flag" is enabled for the user
- **AND** feature flag "v1-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "group-flag"
- **AND** no event named "$feature_flag_called" should be enqueued for flag "v1-flag"

### Requirement: No group evaluation before replay is enabled or started

The SDK SHALL NOT evaluate trigger groups while session replay is disabled in the local
configuration (the browser `disable_session_recording`, the mobile `sessionReplay = false`) and the
application has not called `startSessionRecording()`: a captured event SHALL NOT match an event leg, and no remembered-screen check SHALL run (see "Remembered screen (mobile)"). A
group that such an event would have matched stays pending. After `startSessionRecording()`, the SDK
SHALL evaluate trigger groups as in the rest of this capability; the explicit start runs the
remembered-screen check. The flag-called report of a flag leg is not group evaluation:
posthog-ios and posthog-android SHALL still report each flag that a group's flag leg names, under
"Flag leg", while session replay is disabled in the local configuration. That report does not
match the leg, activate the group, or start recording. With session replay enabled in the local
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

### Requirement: Event leg

A client-captured event SHALL satisfy a group's event leg when its name equals the `name` of a
configured `events` entry **and** that entry's `properties` filters pass against the event (see
"Property filter semantics"). An entry with no `properties`, or an empty list, SHALL match on name
alone. When a group lists the same event name more than once, the entries SHALL be a disjunction:
the leg is satisfied when any one of them matches. Events are observed as they pass through the
capture pipeline, after the before-send hook, exactly as the V1 event trigger in
`session-replay-ingestion-controls` observes them.

The SDK's own `$feature_flag_called` report of a flag leg's flag (see "Flag leg") is a
client-captured event too, so it SHALL satisfy an event leg that names `$feature_flag_called`. For
example, a group with match type `any`, an event leg on `$feature_flag_called`, and a flag leg whose
flag is `false` activates: the flag leg fails, but the report of the `false` value satisfies the
event leg.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:474-509`: per-group
`checkEventTriggerConditions`, then "Treat same-name entries as a disjunction", "An entry with no
properties is treated as an unconditional match", `matchTriggerPropertyFilters(t.properties,
event.properties, personProperties)`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:9315`
("blocks event trigger activation when per-event property filters fail"), `:9354` ("treats
multiple same-name event entries as a disjunction of property filters"), `:9402` ("does not
activate when all same-name event clauses fail");
`packages/browser/src/__tests__/extensions/replay/triggerGroups.test.ts:356-410` (`describe('Event
trigger property evaluation')`).

The own-report rule is decision-based; no merged test covers it. Merged code passes the report to the trigger matcher like any other captured event: posthog-js `origin/main` `1047cd7a18` captures it through the client (`packages/browser-common/src/feature-flags.ts:1905`), emits `eventCaptured` for every capture (`packages/browser/src/posthog-core.ts:2262`), and the recorder matches by name (`packages/browser-common/src/replay/recording-strategies.ts:251-253`, `:481`); posthog-ios `origin/main` `08ba80f8e6` invokes `onEventCaptured` for each queued event (`PostHog/PostHogSDK.swift:2907`), which replay forwards to V1 and group matching (`PostHog/Replay/PostHogReplayIntegration.swift:240-243`); posthog-android `origin/main` `1e5456b1e3` forwards each queued event to the replay handler (`posthog/src/main/java/com/posthog/PostHog.kt:1538-1540`).

#### Scenario: An event leg activates its group
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "checkout_started" and a sample rate of 1.0
- **AND** session recording is not active because no group has activated
- **WHEN** the client captures an event named "checkout_started"
- **THEN** session recording should be active

#### Scenario: An event leg with failing property filters does not activate
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "purchase" filtered on event property "amount" greater than 100, and a sample rate of 1.0
- **WHEN** the client captures an event named "purchase" with property "amount" set to 50
- **THEN** session recording should not be active
- **WHEN** the client captures an event named "purchase" with property "amount" set to 200
- **THEN** session recording should be active

#### Scenario: Same-name event entries are a disjunction
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with two event conditions named "purchase": one filtered on event property "amount" greater than 100 and one filtered on person property "plan" equal to "vip"
- **AND** the current person has property "plan" set to "vip"
- **WHEN** the client captures an event named "purchase" with property "amount" set to 50
- **THEN** session recording should be active

#### Scenario: The SDK's own flag-called report satisfies an event leg
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with match type "any", event condition "$feature_flag_called", boolean flag condition "replay-flag", and a sample rate of 1.0
- **WHEN** a flags response arrives in which feature flag "replay-flag" is evaluated as false for the user
- **THEN** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "false"
- **AND** session recording should be active
