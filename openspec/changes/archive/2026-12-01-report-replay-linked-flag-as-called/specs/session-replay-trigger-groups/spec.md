## MODIFIED Requirements

### Requirement: Flag leg

A group's `flag` leg SHALL be satisfied by the same rules as the V1 linked flag in
`session-replay-ingestion-controls`: a boolean flag key is satisfied when the flag is `true`; a
`{ flag, variant }` object is satisfied only when the flag resolves to that variant; a flag key
string pointing at a multivariate flag is satisfied for any present variant; a missing flag is not
satisfied, and a quota-limited response is handled as for the V1 linked flag. The SDK SHALL read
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
  the V1 linked flag, the report at start-up sends nothing on posthog-ios and posthog-android.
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

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/triggerGroups.test.ts:97`
("should create matcher with feature flag" — boolean form). The `{ flag, variant }` form inside a
group: No posthog-js test on `origin/main` covers this; decision-based (the source reuses
`LinkedFlagMatching`, whose variant handling the V1 requirement already covers).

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
- **THEN** session recording should not be active
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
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

#### Scenario: Repeated recording decisions send no further event
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **AND** a "$feature_flag_called" event has been enqueued for flag "replay-flag" with value "true"
- **WHEN** the SDK resolves whether to record the current session again without a flags load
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
