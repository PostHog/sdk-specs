## MODIFIED Requirements

### Requirement: Linked feature flag gating

When the remote `sessionRecording` config specifies a `linkedFlag`, the SDK SHALL evaluate it against the loaded feature flags to decide whether the linked-flag control is satisfied:

- A boolean linked flag is satisfied when the flag's value is `true`; an absent, quota-limited, or `false` flag is not satisfied.
- A `{ flag, variant }` linked flag is satisfied only when the flag's resolved variant equals the configured variant.
- A string linked flag pointing at a multivariate flag is satisfied for any present variant value.

Evaluating the linked flag SHALL report the flag as called through the SDK's ordinary flag-called path. The dedupe of `feature-flag-called-tracker`, the client-level feature flag event setting (on SDKs that have one, see "Client-level feature flag event default"), and the `$feature_flag_called` event shape then apply to this read unchanged. The SDK SHALL NOT capture the event by a separate path.

- A flag that has a value (`true`, `false`, or a variant) SHALL be reported with that value.
- A flag that has no value (absent from the loaded flags, or failed to evaluate) SHALL send no event from this read. A quota-limited `/flags` response is not a no-value case by itself: an SDK that keeps its cached flags on that response reports the cached value.
- The SDK SHALL NOT skip the report for any flag key. A linked flag is a customer flag.
- The SDK SHALL report the flag where it evaluates the linked flag, and SHALL NOT report it again on each recording decision. Where the SDK evaluates the linked flag differs by SDK, and so does the report:
  - posthog-ios and posthog-android evaluate it when they apply the cached config at start-up, the remote config, or the `/flags` response, also when the app has replay off locally. The posthog-ios report at start-up sends nothing, because it runs before the SDK can capture.
  - The browser evaluates it in the replay recorder, so it reports only after the recorder loads.
  - posthog-react-native reports V2 flag legs only while replay is on in the JavaScript layer (see "Hybrid (multi-layer) SDK ingestion controls").
- The SDK SHALL run the report after it commits the `/flags` response state (the flags, their metadata, and the loaded-from-remote state), so the event carries the fresh value, the fresh metadata, and `$used_bootstrap_value: false`.
- Before the first `/flags` response of a launch, a report can carry a cached or bootstrapped value. When `/flags` then returns another value, the dedupe key changes and the SDK sends a second event.
- A report can run application code through `beforeSend`. An SDK that reports several flags in one pass SHOULD stop the pass when `reset()` made the flags load stale.

Exception, mobile V1: posthog-ios and posthog-android read a `{ flag, variant }` linked flag as a string. When that flag has a boolean value, they send no event. This is a known difference, not changed here.

A `$feature_flag_called` event for a flag that an experiment uses counts as an exposure (see `experiment-exposure`). So each user whose SDK evaluates the linked flag is exposed to an experiment on that flag, also when the user never reaches the experiment's own code. For a variant that an experiment rule assigned, the browser's read also sends `$experiment_exposure`.

When the linked flag is the only configured control, recording SHALL be active if and only if the control is satisfied. How an unsatisfied linked flag interacts with other configured controls is governed by the combination requirements (AND vs OR).

This requirement applies to all replay-capable SDKs.

Reference: this behavior is decided, not taken from posthog-js. posthog-js `origin/main` `4d7ccd3bebd5a4ab8c05d17370df3ce4f942c528` sends no event when it evaluates the linked flag (`packages/browser-common/src/replay/trigger-matching.ts:477-501`), and the spec treats that as a gap in posthog-js. The reference is posthog-ios `origin/main` `b31b041e2b91f6a2109eed183ec7c6cd04abcc19` (`PostHog/PostHogRemoteConfig.swift:402-456`; the `{ flag, variant }` string read at `:429-432`; the start-up report at `:347-376` reaches `PostHog/PostHogSDK.swift:3648-3650` before the SDK sets `remoteConfig` at `:249`) and posthog-android `origin/main` `30b710d632c0d508bf6a57a3c0741748d25af940` (`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:238-295`; the string read at `:271`). The report after the committed `/flags` state comes from PostHog/posthog-ios#1140 (merge `48072ee9`, released in 4.2.3) and PostHog/posthog-android#1013 (merge `faf16573`). The browser's `$experiment_exposure` for an experiment split is at posthog-js `packages/browser-common/src/flag-events.ts:18-24` and `packages/browser-common/src/feature-flags.ts:1634`.

Covering tests: posthog-ios `PostHogTests/PostHogRemoteConfigTest.swift:723` (boolean linked flag), `:797` (variant linked flag), `:936` (client-level setting disabled), `:824` (the report after a `/flags` response sees the committed flags), `:873` and `:903` (`reset()` during the load or the V1 report); posthog-android `posthog/src/test/java/com/posthog/PostHogTest.kt:5520` (event sent, assertion at `:5566`) and `:5672` (client-level setting disabled), `posthog/src/test/java/com/posthog/internal/PostHogRemoteConfigTest.kt:4531` (quota-limited response reports the cached value), `:4549` (cached config at start-up), `posthog/src/test/java/com/posthog/PostHogBootstrapTest.kt:561` (`$used_bootstrap_value: false` after `/flags`). No test on these SDKs covers the dedupe, the `false` value, or the absent flag: those scenarios are decision-based. The `reset()` rule for a pass over several flags is a SHOULD: no merged SDK code covers it yet.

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

#### Scenario: An enabled linked flag is reported as called
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** exactly one "$feature_flag_called" event for "replay-flag" with response true should be captured

#### Scenario: A linked flag variant is reported with its value
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to flag "replay-flag" variant "test"
- **AND** feature flag "replay-flag" resolves to variant "control" for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** exactly one "$feature_flag_called" event for "replay-flag" with response "control" should be captured

#### Scenario: A disabled linked flag is reported with the value false
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is evaluated as false for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** exactly one "$feature_flag_called" event for "replay-flag" with response false should be captured

#### Scenario: Reloading flags with the same value sends no second event
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **AND** one "$feature_flag_called" event for "replay-flag" with response true has been captured
- **WHEN** feature flags reload and "replay-flag" is still enabled
- **THEN** no further "$feature_flag_called" event for "replay-flag" should be captured

#### Scenario: A disabled client-level feature flag event setting suppresses the report
- **GIVEN** session replay is enabled
- **AND** the client-level feature flag event setting is disabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** no "$feature_flag_called" event for "replay-flag" should be captured

#### Scenario: An absent linked flag sends no event
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** the loaded feature flags contain no value for "replay-flag"
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** no "$feature_flag_called" event for "replay-flag" should be captured

### Requirement: Hybrid (multi-layer) SDK ingestion controls

The SDK SHALL treat the ingestion-control decision as one logical decision across layers when it is composed of a managed layer (e.g. Dart, JavaScript) over an embedded native SDK that owns replay capture (e.g. `posthog-ios` / `posthog-android`). In such SDKs the analytics capture pipeline and the replay subsystem can live on different layers, so the controls SHALL be coordinated rather than evaluated independently per layer:

- **Event triggers SHALL evaluate against the same client-captured events regardless of layer.** Where capture and replay live on different layers — for example `posthog-react-native`, which captures analytics in JavaScript while replay runs natively — the SDK SHALL forward each client-captured event name to the layer that performs event-trigger matching, so triggers match the events the application actually captures. Where the managed layer already routes capture through the embedded native SDK's own capture pipeline — for example `posthog-flutter` — this happens through that pipeline and no additional forwarding is required.
- **The layers SHALL share a single session id.** The sampling decision and trigger-activation persistence are both keyed on the session id, so the managed and native layers SHALL agree on the current session id; otherwise their sampling decisions and "activation persists for the session" guarantees diverge.
- **Trigger groups SHALL be evaluated by the layer that owns the analytics capture pipeline.** When the remote config selects trigger groups (`session-replay-trigger-groups`) in an SDK whose managed layer owns analytics capture — for example the JavaScript layer of `posthog-react-native` — the managed layer SHALL evaluate the groups, and the embedded native SDK SHALL apply none of the V1 gating fields for that host ("Ignore the V1 gating fields under trigger groups" in `session-replay-trigger-groups`); it SHALL keep the replay enablement gate and the URL blocklist, and SHALL apply the minimum duration and the local sample rate the managed layer hands it. The single logical decision then includes the union across groups and the effective group minimum; the managed layer SHALL hand that minimum to the native layer, which holds and releases replay data by it as the minimum-duration gate describes. The managed layer SHALL hand the native layer only the app's local sample rate, never the remote V1 `sampleRate`, and the native layer SHALL apply it as the cap after the group decision ("Local sample rate under trigger groups" in `session-replay-trigger-groups`). Where the managed layer already routes capture through the embedded native SDK's own capture pipeline — for example `posthog-flutter` — the native SDK owns the capture pipeline: it SHALL evaluate the groups and compute the effective group minimum itself, and no hand-off is required ("Hybrid SDKs" in `session-replay-trigger-groups`). This rule is a cross-SDK decision for hybrid SDKs; no single-layer reference exhibits it.
- **Exactly one layer SHALL report each replay flag as called.** The layer that evaluates the linked flag or a flag leg SHALL make the `$feature_flag_called` report of "Linked feature flag gating", and the other layer SHALL NOT report the same evaluation. In `posthog-react-native`, the embedded native SDK reports the V1 linked flag, and the JavaScript layer reports the flag legs of trigger groups, because it evaluates the groups. This rule is a cross-SDK decision for hybrid SDKs; no single-layer reference exhibits it.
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

#### Scenario: One layer reports the replay flag in a hybrid SDK
- **GIVEN** a hybrid SDK whose managed layer captures analytics and whose native layer owns replay
- **AND** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** the managed layer should report "replay-flag" as called
- **AND** exactly one "$feature_flag_called" event for "replay-flag" should be captured
