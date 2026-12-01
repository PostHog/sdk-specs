## MODIFIED Requirements

### Requirement: Flag leg

A group's `flag` leg SHALL be satisfied by the same rules as the V1 linked flag in
`session-replay-ingestion-controls`: a boolean flag key is satisfied when the flag is `true`; a
`{ flag, variant }` object is satisfied only when the flag resolves to that variant; a flag key
string pointing at a multivariate flag is satisfied for any present variant; a missing or
quota-limited flag is not satisfied. The SDK SHALL read the flag value from the loaded flags. The leg is re-evaluated when
feature flags change.

The SDK SHALL report each flag that a group's flag leg names as called, by the rules of "Linked
feature flag gating" in `session-replay-ingestion-controls`: through the SDK's ordinary flag-called
path, so the dedupe of `feature-flag-called-tracker`, the client-level feature flag event setting
(on SDKs that have one), and the event shape apply unchanged. A flag that has a value (`true`,
`false`, or a variant) SHALL be reported with that value, also a `{ flag, variant }` leg whose flag
has a boolean value. A flag that has no value (absent from the loaded flags, or failed to evaluate)
SHALL send no event from this read. The SDK SHALL NOT skip the report for any flag key. The
experiment exposure effect of that requirement applies to each reported flag.

The SDK SHALL report each distinct flag once per evaluation, not once per group. When several
groups name the same flag, the SDK SHALL make one report for that flag, and the tracker dedupe then
applies. The SDK SHALL report where it evaluates the groups' flags, and SHALL NOT report on each
recording decision. posthog-ios and posthog-android SHALL report the flag legs on each path where
they report the V1 linked flag: the cached config at start-up, the remote config, and the `/flags`
response. So the first report of a launch can carry a cached or bootstrapped value until `/flags`
responds, and a changed value then sends a second event. The report SHALL run after the SDK commits
the `/flags` response state, as for the V1 linked flag. A pass that reports several flags can run
application code through `beforeSend`, so the SDK SHOULD stop the pass when `reset()` made the flags
load stale. The V1 `linkedFlag` is not applied under trigger groups (see "Ignore the V1 gating
fields under trigger groups"), and the SDK SHALL NOT report it. In a hybrid SDK, the layer that
evaluates the groups reports the flag legs (see "Hybrid SDKs").

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `4d7ccd3bebd5a4ab8c05d17370df3ce4f942c528`
(`packages/browser-common/src/replay/trigger-matching.ts:611` constructs a `LinkedFlagMatching`
for the group matcher and `:630` feeds it `linkedFlag: group.conditions.flag`, so the group reuses
the V1 matcher unchanged; the matcher reads the flag from the `variants` map that `onFeatureFlags`
passes to its callback, `:477-501`).

The report is decided, not taken from posthog-js. posthog-js at that SHA sends no event for a flag
leg, and the spec treats that as a gap in posthog-js. No merged SDK code ships this report for
trigger groups yet; posthog-ios and posthog-android report the V1 `linkedFlag` only
(`PostHog/PostHogRemoteConfig.swift:402-456`, `posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:238-295`,
read at the SHAs given in "Linked feature flag gating"). The order after the committed `/flags`
state follows PostHog/posthog-ios#1140 and PostHog/posthog-android#1013, which fix it for the V1
report. The rest of the requirement is decision-based, and no merged test covers it.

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
- **AND** the remote config sets `version` to 2 and configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** exactly one "$feature_flag_called" event for "replay-flag" with response true should be captured

#### Scenario: Two groups that name the same flag produce one report
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures two trigger groups "g1" and "g2", each with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one "$feature_flag_called" event for "replay-flag" should be captured

#### Scenario: Two groups that name two flags produce one report each
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group "g1" with boolean flag condition "flag-a" and a trigger group "g2" with boolean flag condition "flag-b", each with a sample rate of 1.0
- **AND** feature flags "flag-a" and "flag-b" are enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one "$feature_flag_called" event for "flag-a" should be captured
- **AND** exactly one "$feature_flag_called" event for "flag-b" should be captured

#### Scenario: A disabled client-level feature flag event setting suppresses the flag leg report
- **GIVEN** session replay is enabled
- **AND** the client-level feature flag event setting is disabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** no "$feature_flag_called" event for "replay-flag" should be captured

#### Scenario: A flag leg with no value sends no event
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** the loaded feature flags contain no value for "replay-flag"
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** no "$feature_flag_called" event for "replay-flag" should be captured

#### Scenario: Repeated recording decisions send no further event
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **AND** one "$feature_flag_called" event for "replay-flag" with response true has been captured
- **WHEN** the SDK resolves whether to record the current session again without a flags load
- **THEN** no further "$feature_flag_called" event for "replay-flag" should be captured

#### Scenario: The V1 linked flag is not reported under trigger groups
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2, configures a trigger group with boolean flag condition "group-flag" and a sample rate of 1.0, and sets V1 `linkedFlag` "v1-flag"
- **AND** feature flags "group-flag" and "v1-flag" are enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one "$feature_flag_called" event for "group-flag" should be captured
- **AND** no "$feature_flag_called" event for "v1-flag" should be captured
