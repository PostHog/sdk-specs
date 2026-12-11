## MODIFIED Requirements

### Requirement: Replay enablement gate

The SDK SHALL capture session replay only when replay is enabled **both** locally (the SDK's replay configuration) **and** remotely (the `sessionRecording` remote config resolves to active). If either source disables replay, the SDK SHALL NOT record, regardless of any other ingestion control. This gate is a precondition for every other requirement in this capability, except the no-send rule of "Linked feature flag gating", which holds whether or not replay is enabled.

This requirement applies to all replay-capable SDKs.

#### Scenario: Remote config disables replay
- **GIVEN** session replay is configured locally
- **AND** the remote config reports session recording as disabled
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: Local config disables replay even when remote is active
- **GIVEN** session replay is disabled in local config
- **AND** the remote config reports session recording as active
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: Both local and remote enable replay with no other controls
- **GIVEN** session replay is configured locally
- **AND** the remote config reports session recording as active with no linked flag, sampling, or triggers
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

### Requirement: Linked feature flag gating

When the remote `sessionRecording` config specifies a `linkedFlag`, the SDK SHALL evaluate it against the loaded feature flags to decide whether the linked-flag control is satisfied:

- A boolean linked flag is satisfied when the flag's value is `true`; an absent or `false` flag is not satisfied.
- A `{ flag, variant }` linked flag is satisfied only when the flag's resolved variant equals the configured variant.
- A string linked flag pointing at a multivariate flag is satisfied for any present variant value.
- A quota-limited `/flags` response is not a separate case. An SDK that drops its flags on that response sees the flag as absent. An SDK that keeps its cached flags on that response evaluates the cached value.

Evaluating the linked flag SHALL NOT send `$feature_flag_called`, for any flag key and whatever the
SDK's switch for flag-called events says. The read is SDK-internal: the SDK reads the flag to decide
whether to record, not because the application asked for the value. The event is deduped once per flag
value (and on web the dedupe persists across page loads), so an internal read that sends it spends
the slot and can make an experiment on that flag count users the application never exposed
(PostHog/posthog-js#6138). The SDK SHALL read the linked flag in a way that sends no event and does
not mark the dedupe of `feature-flag-called-tracker`. The same holds for each flag a trigger group's
flag leg names (see "Flag leg" in `session-replay-trigger-groups`).

- The SDK SHALL NOT replace the event with a marker property, a separate event, or a report on
  another path. The application's own read of the same flag SHALL still send its event under
  `feature-flag-called-tracker`, whether or not the replay read came first.
- The replay read SHALL NOT change the client-level flag event setting, and a read that the
  application makes under a disabled setting stays silent as before.
- The read follows the same rules for every SDK: evaluating the linked flag at start-up, on the remote
  config, on the `/flags` response, or in the replay recorder sends nothing, also when the app has
  replay off locally on posthog-ios and posthog-android.
- A flag that is only read by replay has no usage event, so the project's flag usage (last called)
  shows nothing for it. This is accepted.
- Replay linked flag reads no longer expose users to an experiment on the flag, for config version 1 or
  config version 2 (see `experiment-exposure`).

When the linked flag is the only configured control, recording SHALL be active if and only if the control is satisfied. How an unsatisfied linked flag interacts with other configured controls is governed by the combination requirements (AND vs OR).

This requirement applies to all replay-capable SDKs.

Reference: this behavior is decided by the experiments team, not taken from a merged SDK. posthog-js
`origin/main` `90117b1089d96f13183540e1c1f7664a7c6800ba` reports the linked flag today through
`_reportFlagCalled` (`packages/browser-common/src/replay/trigger-matching.ts:530` calls it from the
flags callback, `:572-588` defines it and reads the flag through `featureFlags.getFeatureFlag(flag)`,
which sends the event); the pending posthog-js change removes the call. posthog-ios and posthog-android
report the linked flag today (posthog-ios `PostHog/PostHogRemoteConfig.swift:402-456` at
`c9f13f9d6444035811b0f03eb6ee732c92c9dfe9`, posthog-android
`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:238-295` at
`9655a57226aa2ce2ec8d7c5663e19cc6c98c5db5`, carried from the archived change
`report-replay-linked-flag-as-called`, not re-read here) and need the same change. This change
reverses that archived change for the V1 linked flag.

Covering tests: none yet; decision-based. The pending posthog-js change adds the covering tests for the
replay read.

#### Scenario: Boolean linked flag enabled activates recording
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: Linked flag absent or disabled prevents recording
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is not enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: Linked flag variant must match
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to flag "replay-flag" variant "test"
- **AND** feature flag "replay-flag" resolves to variant "test" for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: Linked flag variant mismatch prevents recording
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to flag "replay-flag" variant "test"
- **AND** feature flag "replay-flag" resolves to variant "control" for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: An enabled linked flag sends no usage event
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: A linked flag variant sends no usage event
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config links recording to flag "replay-flag" variant "test"
- **AND** feature flag "replay-flag" resolves to variant "control" for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: A disabled linked flag sends no usage event
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is evaluated as false for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: A flags response sends no usage event for the linked flag
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** no feature flags are cached or bootstrapped
- **WHEN** a flags response arrives in which feature flag "replay-flag" is enabled for the user
- **THEN** session recording should be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: A quota-limited flags response sends no usage event for the cached linked flag
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the SDK keeps its cached feature flags on a quota-limited flags response
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is cached as enabled
- **WHEN** a flags response arrives that is quota-limited for feature flags
- **THEN** session recording should be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: Mobile sends no usage event for the linked flag with replay off locally
- **GIVEN** session replay is disabled in local config
- **AND** feature flag events are enabled
- **AND** the application has not called `startSessionRecording()`
- **AND** the remote config links recording to boolean flag "replay-flag"
- **WHEN** a flags response arrives in which feature flag "replay-flag" is enabled for the user
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** session recording should not be active

#### Scenario: The application read of the linked flag still sends a usage event
- **GIVEN** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **WHEN** get feature flag "replay-flag" is called
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "true"

### Requirement: Hybrid (multi-layer) SDK ingestion controls

The SDK SHALL treat the ingestion-control decision as one logical decision across layers when it is composed of a managed layer (e.g. Dart, JavaScript) over an embedded native SDK that owns replay capture (e.g. `posthog-ios` / `posthog-android`). In such SDKs the analytics capture pipeline and the replay subsystem can live on different layers, so the controls SHALL be coordinated rather than evaluated independently per layer:

- **Event triggers SHALL evaluate against the same client-captured events regardless of layer.** Where capture and replay live on different layers — for example `posthog-react-native`, which captures analytics in JavaScript while replay runs natively — the SDK SHALL forward each client-captured event name to the layer that performs event-trigger matching, so triggers match the events the application actually captures. Where the managed layer already routes capture through the embedded native SDK's own capture pipeline — for example `posthog-flutter` — this happens through that pipeline and no additional forwarding is required.
- **The layers SHALL share a single session id.** The sampling decision and trigger-activation persistence are both keyed on the session id, so the managed and native layers SHALL agree on the current session id; otherwise their sampling decisions and "activation persists for the session" guarantees diverge.
- **Trigger groups SHALL be evaluated by the layer that owns the analytics capture pipeline.** When the remote config selects trigger groups (`session-replay-trigger-groups`) in an SDK whose managed layer owns analytics capture — for example the JavaScript layer of `posthog-react-native` — the managed layer SHALL evaluate the groups, and the embedded native SDK SHALL apply none of the V1 gating fields for that host ("Ignore the V1 gating fields under trigger groups" in `session-replay-trigger-groups`); it SHALL keep the replay enablement gate and the URL blocklist, and SHALL apply the minimum duration and the local sample rate the managed layer hands it. The single logical decision then includes the union across groups and the effective group minimum; the managed layer SHALL hand that minimum to the native layer, which holds and releases replay data by it as the minimum-duration gate describes. The managed layer SHALL hand the native layer only the app's local sample rate, never the remote V1 `sampleRate`, and the native layer SHALL apply it as the cap after the group decision ("Local sample rate under trigger groups" in `session-replay-trigger-groups`). Where the managed layer already routes capture through the embedded native SDK's own capture pipeline — for example `posthog-flutter` — the native SDK owns the capture pipeline: it SHALL evaluate the groups and compute the effective group minimum itself, and no hand-off is required ("Hybrid SDKs" in `session-replay-trigger-groups`). This rule is a cross-SDK decision for hybrid SDKs; no single-layer reference exhibits it.
- **No layer SHALL report a replay flag as called.** Neither the managed layer nor the embedded native SDK sends `$feature_flag_called` when it reads the V1 linked flag or a flag leg for the replay gating decision (see "Linked feature flag gating"). In `posthog-react-native` the JavaScript layer owns the V1 gating decision and evaluates the linked flag and the flag legs with a read that sends no event; the embedded native SDK evaluates the flags it holds the same way. Today both layers report: the JavaScript layer reports the V1 linked flag and the flag legs (posthog-js `origin/main` `2714f86d1` `packages/react-native/src/posthog-rn.ts:3698-3755`, released in posthog-react-native 5.2.0 via PostHog/posthog-js#6026), and native reports the V1 linked flag from its own flags context (posthog-ios `origin/main` `08ba80f8e6` `PostHog/PostHogConfig.swift:108`, posthog-android `origin/main` `1e5456b1e3` `posthog/src/main/java/com/posthog/PostHogConfig.kt:72`, carried from the archived change `report-replay-linked-flag-as-called`). Both reports go away with the SDK changes. The application's own read of the flag on the managed layer still sends its event. This rule is a cross-SDK decision for hybrid SDKs; no single-layer reference exhibits it.
- **Replay capture MAY be native, managed, or split across layers.** Which layer renders snapshots is an allowed variation; the gating decision (enablement, linked flag, sampling, triggers, minimum duration, trigger groups and their effective minimum) SHALL remain one logical decision regardless.

This requirement applies only to hybrid SDKs that span a managed layer and an embedded native replay SDK. Single-layer SDKs (browser, native iOS/Android) are unaffected.

#### Scenario: Managed-layer event activates replay in the native layer
- **GIVEN** a hybrid SDK whose managed layer captures analytics and whose native layer owns replay
- **AND** session replay is enabled
- **AND** the remote config configures event trigger "$pageview"
- **AND** session recording is not active because the trigger has not fired
- **WHEN** the client captures an event named "$pageview" on the managed layer
- **THEN** the event name should be forwarded to the layer that matches event triggers
- **AND** session recording should be active

#### Scenario: Layers share one session id for a consistent decision
- **GIVEN** a hybrid SDK whose managed layer captures analytics and whose native layer owns replay
- **AND** session replay is enabled
- **AND** the remote config sets the recording sample rate to 0.0
- **WHEN** the managed and native layers resolve whether to record the current session
- **THEN** both layers should use the same session id
- **AND** both layers should reach the same sampling decision

#### Scenario: Managed layer owns trigger groups in a hybrid SDK
- **GIVEN** a hybrid SDK whose managed layer captures analytics and whose native layer owns replay
- **AND** session replay is enabled
- **AND** the remote config selects trigger groups with one group whose event leg is "$pageview" and whose `minDurationMs` is 2000
- **WHEN** the client captures an event named "$pageview" on the managed layer
- **THEN** the managed layer should activate the group and start recording in the native layer
- **AND** the native layer should apply no V1 linked flag, remote sample rate, or trigger gate for that host
- **AND** the native layer should hold the session's replay data until 2000 milliseconds of activity, the minimum the managed layer handed it

#### Scenario: Neither layer reports the replay flag in a hybrid SDK
- **GIVEN** a hybrid SDK whose managed layer captures analytics and owns the replay gating decision, and whose native layer owns replay
- **AND** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: Neither layer reports a trigger group flag leg in a hybrid SDK
- **GIVEN** a hybrid SDK whose managed layer captures analytics and owns the replay gating decision, and whose native layer owns replay
- **AND** session replay is enabled
- **AND** feature flag events are enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"
