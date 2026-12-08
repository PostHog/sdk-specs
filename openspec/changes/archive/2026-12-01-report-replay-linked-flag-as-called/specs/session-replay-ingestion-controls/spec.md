## MODIFIED Requirements

### Requirement: Linked feature flag gating

When the remote `sessionRecording` config specifies a `linkedFlag`, the SDK SHALL evaluate it against the loaded feature flags to decide whether the linked-flag control is satisfied:

- A boolean linked flag is satisfied when the flag's value is `true`; an absent or `false` flag is not satisfied.
- A `{ flag, variant }` linked flag is satisfied only when the flag's resolved variant equals the configured variant.
- A string linked flag pointing at a multivariate flag is satisfied for any present variant value.
- A quota-limited `/flags` response is not a separate case. An SDK that drops its flags on that response sees the flag as absent. An SDK that keeps its cached flags on that response evaluates the cached value, and reports it.

Evaluating the linked flag SHALL report the flag as called through the SDK's ordinary flag-called path, subject to the SDK's switch for flag-called events, where the SDK has one (see "Client-level feature flag event default" in `feature-flag-called-tracker`). The dedupe of `feature-flag-called-tracker` and the `$feature_flag_called` event shape then apply to this read unchanged. The SDK SHALL NOT capture the event by a separate path.

- A flag that has a value (`true`, `false`, or a variant) SHALL be reported with that value.
- A flag that has no value (absent from the loaded flags, or failed to evaluate) SHALL send no event from this read. This is a deliberate exception to "A missing flag reports no value" in `feature-flag-called-tracker`: that requirement gives the event of a read that reports a missing flag, and the replay read does not report one. It also does not follow "Failed direct getter evaluations report evaluation_failed" in `feature-flag-called-tracker`. A failed flag that keeps a cached value has a value, and is reported with it.
- The SDK SHALL NOT skip the report for any flag key. A linked flag is a customer flag.
- The SDK SHALL report the flag where it evaluates the linked flag, and SHALL NOT report it again on each recording decision. Where the SDK evaluates the linked flag differs by SDK, and so does the report:
  - posthog-ios and posthog-android evaluate it when they apply the cached config at start-up, the remote config, or the `/flags` response, also when the app has replay off locally. This report is not recording, so "Replay enablement gate" does not stop it. The report at start-up sends nothing on either SDK, because it runs before the SDK can capture.
  - posthog-js and `@posthog/browser` evaluate it in the replay recorder, so they report only after the recorder loads.
  - In posthog-react-native, the JavaScript layer evaluates and reports the V1 linked flag, at start-up and on every flags load while replay is enabled locally. The embedded native SDK does not report it (see "Hybrid (multi-layer) SDK ingestion controls").
- The SDK SHALL run the report after it commits the `/flags` response state (the flags, their metadata, and the loaded-from-remote state), so the event carries the fresh value and the fresh metadata and, for a bootstrapped flag, `$used_bootstrap_value: false` (see `bootstrap`).
- Before the first `/flags` response of a launch, a report can carry a cached or bootstrapped value. When `/flags` then returns another value, the dedupe key changes and the SDK sends a new event. With an unchanged value, whether a reload sends a second event follows the reload rule of `feature-flag-called-tracker`.
- A report can run application code through `beforeSend`. An SDK that reports several flags in one pass SHOULD stop the pass when `reset()` made the flags load stale.
- The SDK MAY skip the report while its latest flags load failed, or while its flag cache is stale by the SDK's cache lifetime setting. The report then follows the next successful flags load. This keeps a read in a flags callback from starting a new flags load. A quota-limited response that keeps cached flags is not a failed load.

Exception, mobile V1: posthog-ios and posthog-android read a `{ flag, variant }` linked flag as a string. When that flag has a boolean value, they send no event. This is a known difference, not changed here.

Linking replay to a flag that an experiment uses exposes every user whose SDK evaluates the flag, also when the user never reaches the experiment's own code, and on posthog-ios and posthog-android also when the app has replay off locally. For a config version 1 flag, ingestion derives the exposure from the `$feature_flag_called` event (see `experiment-exposure`). For a config version 2 flag, the report is a tracked read and follows "Experiment exposure trigger" in `experiment-exposure` unchanged, so it also sends `$experiment_exposure` when the record meets that requirement's conditions. The SDK's switch for flag-called events, where the SDK has one, stops both. posthog-js and `@posthog/browser` have no client-level switch, only a per-read option. In posthog-js an application that wants no report must drop both events for that flag in `before_send`, which also drops its own reads of the flag. `@posthog/browser` has no `before_send` hook for events today.

When the linked flag is the only configured control, recording SHALL be active if and only if the control is satisfied. How an unsatisfied linked flag interacts with other configured controls is governed by the combination requirements (AND vs OR).

This requirement applies to all replay-capable SDKs.

Reference: this behavior is decided, not taken from posthog-js. posthog-js `origin/main` `66c908867a1d6ed86448c9f749360892df3756b1` sends no event when it evaluates the linked flag (`packages/browser-common/src/replay/trigger-matching.ts:477-501`), and the spec treats that as a gap in posthog-js. `@posthog/browser` runs the same matcher (`packages/browser-next/src/products/session-recording/recorder.ts:208`). Neither browser product has an SDK-wide switch for flag-called events, only a per-read option: posthog-js `origin/main` `30c730999` has the per-call `send_event` (`packages/types/src/feature-flags.ts:102`) and the `before_send` hook (`packages/types/src/posthog-config.ts:2466`), and `@posthog/browser` has `sendFeatureFlagEvent` (`packages/browser-next/src/products/flags/flags-options.ts:29`) and no `before_send` hook for events. The reference is posthog-ios `origin/main` `c9f13f9d6444035811b0f03eb6ee732c92c9dfe9` (`PostHog/PostHogRemoteConfig.swift:402-456`; the `{ flag, variant }` string read at `:429-432`; the start-up report at `:347-376` reaches `PostHog/PostHogSDK.swift:3648-3650` before the SDK sets `remoteConfig` at `:249`) and posthog-android `origin/main` `9655a57226aa2ce2ec8d7c5663e19cc6c98c5db5` (`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:238-295`; the string read at `:272`; the start-up report at `:215` and `:1305` reaches `posthog/src/main/java/com/posthog/PostHog.kt:2823-2825` before the SDK sets `remoteConfigHolder` at `:490`). The report after the committed `/flags` state comes from PostHog/posthog-ios#1140 (merge `48072ee9`, released in 4.2.3) and PostHog/posthog-android#1013 (merge `faf16573`). The rule that a failed flag that keeps a cached value is reported with it is decision-based. posthog-android conforms: it re-arms replay from the merged flags (`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:1059-1061`, `:1099` at `9655a572`). posthog-ios re-arms replay from the response-only flags after a `/flags` response with `errorsWhileComputingFlags` (`PostHog/PostHogRemoteConfig.swift:648`, from `:565`; failed records dropped at `:1461`, at `c9f13f9d6`), so a linked flag that keeps its cached value through that response sends no event. No merged test covers it. The MAY to skip the report during a failed or stale flags load is decision-based: posthog-js `origin/main` treats its flag cache as stale past `cacheTtlMs` (`packages/browser-common/src/feature-flags.ts:802-809`), and a read of a stale cache returns `undefined` (`:1579-1581`), but posthog-js does not yet send the replay report that this rule applies to.

Covering tests: posthog-ios `PostHogTests/PostHogRemoteConfigTest.swift:723` (boolean linked flag), `:797` (variant linked flag), `:936` (client-level setting disabled), `:824` (the report after a `/flags` response sees the committed flags), `:873` and `:903` (`reset()` during the load or the V1 report); posthog-android `posthog/src/test/java/com/posthog/PostHogTest.kt:5520` (event sent, assertion at `:5566`) and `:5672` (client-level setting disabled), `posthog/src/test/java/com/posthog/internal/PostHogRemoteConfigTest.kt:4531` (quota-limited response reports the cached value), `:4549` (cached config at start-up), `posthog/src/test/java/com/posthog/PostHogBootstrapTest.kt:561` (`$used_bootstrap_value: false` after `/flags`). No test on these SDKs covers the `false` value, the absent flag, or the second event on a changed value: those scenarios are decision-based. The `reset()` rule for a pass over several flags is a SHOULD: no merged SDK code covers it yet.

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
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "true"

#### Scenario: A linked flag variant is reported with its value
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to flag "replay-flag" variant "test"
- **AND** feature flag "replay-flag" resolves to variant "control" for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "control"

#### Scenario: A disabled linked flag is reported with the value false
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is evaluated as false for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "false"

#### Scenario: The report after the first flags response carries the fresh value
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** no feature flags are cached or bootstrapped
- **WHEN** a flags response arrives in which feature flag "replay-flag" is enabled for the user
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "true"

#### Scenario: A changed value in the flags response sends a second event
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is bootstrapped as enabled
- **AND** a "$feature_flag_called" event has been enqueued for flag "replay-flag" with value "true"
- **WHEN** a flags response arrives in which feature flag "replay-flag" is evaluated as false for the user
- **THEN** two "$feature_flag_called" events should be enqueued for flag "replay-flag"
- **AND** the "$feature_flag_called" event for flag "replay-flag" with value "false" should have property "$used_bootstrap_value" equal to false

#### Scenario: A quota-limited flags response reports the cached value
- **GIVEN** session replay is enabled
- **AND** the SDK keeps its cached feature flags on a quota-limited flags response
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is cached as enabled
- **WHEN** a flags response arrives that is quota-limited for feature flags
- **THEN** session recording should be active
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "true"

#### Scenario: A disabled client-level feature flag event setting suppresses the report
- **GIVEN** session replay is enabled
- **AND** the client-level feature flag event setting is disabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: An absent linked flag sends no event
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** the loaded feature flags contain no value for "replay-flag"
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: A variant linked flag with a boolean value sends no event on the mobile V1 path
- **GIVEN** session replay is enabled
- **AND** the SDK reads a variant linked flag as a string
- **AND** the remote config links recording to flag "replay-flag" variant "test"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

### Requirement: Hybrid (multi-layer) SDK ingestion controls

The SDK SHALL treat the ingestion-control decision as one logical decision across layers when it is composed of a managed layer (e.g. Dart, JavaScript) over an embedded native SDK that owns replay capture (e.g. `posthog-ios` / `posthog-android`). In such SDKs the analytics capture pipeline and the replay subsystem can live on different layers, so the controls SHALL be coordinated rather than evaluated independently per layer:

- **Event triggers SHALL evaluate against the same client-captured events regardless of layer.** Where capture and replay live on different layers — for example `posthog-react-native`, which captures analytics in JavaScript while replay runs natively — the SDK SHALL forward each client-captured event name to the layer that performs event-trigger matching, so triggers match the events the application actually captures. Where the managed layer already routes capture through the embedded native SDK's own capture pipeline — for example `posthog-flutter` — this happens through that pipeline and no additional forwarding is required.
- **The layers SHALL share a single session id.** The sampling decision and trigger-activation persistence are both keyed on the session id, so the managed and native layers SHALL agree on the current session id; otherwise their sampling decisions and "activation persists for the session" guarantees diverge.
- **Trigger groups SHALL be evaluated by the layer that owns the analytics capture pipeline.** When the remote config selects trigger groups (`session-replay-trigger-groups`) in an SDK whose managed layer owns analytics capture — for example the JavaScript layer of `posthog-react-native` — the managed layer SHALL evaluate the groups, and the embedded native SDK SHALL apply none of the V1 gating fields for that host ("Ignore the V1 gating fields under trigger groups" in `session-replay-trigger-groups`); it SHALL keep the replay enablement gate and the URL blocklist, and SHALL apply the minimum duration and the local sample rate the managed layer hands it. The single logical decision then includes the union across groups and the effective group minimum; the managed layer SHALL hand that minimum to the native layer, which holds and releases replay data by it as the minimum-duration gate describes. The managed layer SHALL hand the native layer only the app's local sample rate, never the remote V1 `sampleRate`, and the native layer SHALL apply it as the cap after the group decision ("Local sample rate under trigger groups" in `session-replay-trigger-groups`). Where the managed layer already routes capture through the embedded native SDK's own capture pipeline — for example `posthog-flutter` — the native SDK owns the capture pipeline: it SHALL evaluate the groups and compute the effective group minimum itself, and no hand-off is required ("Hybrid SDKs" in `session-replay-trigger-groups`). This rule is a cross-SDK decision for hybrid SDKs; no single-layer reference exhibits it.
- **Exactly one layer SHALL report each replay flag as called.** The layer that owns the replay gating decision SHALL make the `$feature_flag_called` report of "Linked feature flag gating" for the flags that decision reads, and the other layer SHALL NOT report the same evaluation. The report follows the client-level flag-called setting of the layer that makes it. When the managed layer owns the replay gating decision, the embedded native SDK SHALL NOT report the replay flags (the V1 linked flag and the flag legs) for that host, and the managed layer's report follows the managed layer's own setting. The managed layer passes no flag-called setting to native for this report, because on posthog-android the client-level setting also controls `$feature/*` and `$active_feature_flags` on native events (posthog-android `origin/main` `1e5456b1e3` `posthog/src/main/java/com/posthog/PostHog.kt:920-937`), so passing it would change other events. In `posthog-react-native` the JavaScript layer owns the V1 gating decision: while replay is enabled locally, it checks the linked flag at start-up and on every flags load, and starts native replay only when the check passes (posthog-js `66c908867a1d6ed86448c9f749360892df3756b1` `packages/react-native/src/posthog-rn.ts:751`, `:756-761`, `:4189`). So the JavaScript layer reports the V1 linked flag, `false` included, and the flag legs of trigger groups, which it also evaluates, through its ordinary flag-called path, with the app's identity, groups and person properties, and the embedded native SDK does not report them. Today the JavaScript layer reads the linked flag with `getKnownFeatureFlags` and reports nothing (`:4413-4414`), and native reports the V1 linked flag from its own flags context with its default setting of on (posthog-ios `origin/main` `08ba80f8e6` `PostHog/PostHogConfig.swift:108`, posthog-android `origin/main` `1e5456b1e3` `posthog/src/main/java/com/posthog/PostHogConfig.kt:72`). This is an implementation gap, tracked in compliance (posthog-react-native). The native skip and the JavaScript report ship in separate packages, so an app whose native SDK skips the report while its JavaScript package does not report yet sends no V1 report. The native skip reaches an app only when the `@posthog/react-native-plugin` native pins admit the native release that adds it; today they are posthog-ios `.upToNextMinor(from: "4.2.2")` and posthog-android `[4.2.3,4.3.0)` (posthog-js `origin/main` `2eddb7c51` `packages/react-native-plugin/ios/Package.swift:36`, `packages/react-native-plugin/android/build.gradle:88`). This rule is a cross-SDK decision for hybrid SDKs; no single-layer reference exhibits it.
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
- **GIVEN** a hybrid SDK whose managed layer captures analytics and owns the replay gating decision, and whose native layer owns replay
- **AND** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: A disabled managed-layer flag event setting suppresses the report in a hybrid SDK
- **GIVEN** a hybrid SDK whose managed layer captures analytics and owns the replay gating decision, and whose native layer owns replay
- **AND** session replay is enabled
- **AND** the managed layer's client-level feature flag event setting is disabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: An enabled linked flag is reported once in a hybrid SDK
- **GIVEN** a hybrid SDK whose managed layer captures analytics and owns the replay gating decision, and whose native layer owns replay
- **AND** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "true"

#### Scenario: A disabled linked flag is reported once in a hybrid SDK
- **GIVEN** a hybrid SDK whose managed layer captures analytics and owns the replay gating decision, and whose native layer owns replay
- **AND** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is evaluated as false for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "false"

### Requirement: Replay enablement gate

The SDK SHALL capture session replay only when replay is enabled **both** locally (the SDK's replay configuration) **and** remotely (the `sessionRecording` remote config resolves to active). If either source disables replay, the SDK SHALL NOT record, regardless of any other ingestion control. This gate is a precondition for every other requirement in this capability, except the flag-called report of "Linked feature flag gating" and of a flag leg in `session-replay-trigger-groups`, which does not record.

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

### Requirement: Event-trigger gating

The SDK SHALL activate replay for the current session the first time the client captures an analytics event whose name matches any configured trigger, when the remote `sessionRecording` config specifies `eventTriggers` (a list of event names). Event triggers SHALL be matched against events captured on the client — those emitted through the SDK's capture API or by autocapture — by event name, as each event passes through the SDK's capture pipeline; they are not evaluated server-side. Because matching happens within the capture pipeline, it observes the event **after** the before-send hook stage (see the before-send hook spec): an event that before-send drops SHALL NOT activate a trigger. The SDK's own `$feature_flag_called` report of a replay flag (see "Linked feature flag gating") is a client-captured event too, so it SHALL satisfy an event trigger that names `$feature_flag_called`. Activation SHALL persist for the remainder of that session and SHALL NOT carry over to a new session — a new session requires a fresh matching event. While event triggers are configured and the current session has not been activated (and no other control would independently activate it), the SDK SHALL NOT be actively recording.

SDKs MAY buffer pre-activation activity and flush it retroactively when a trigger fires (web), or begin capture only at activation (mobile); both are allowed variations.

This requirement applies to all replay-capable SDKs.

Reference for the own-report rule: decision-based, no merged test covers it. Merged code passes the report to the trigger matcher like any other captured event: posthog-js `origin/main` `1047cd7a18` captures it through the client (`packages/browser-common/src/feature-flags.ts:1905`), emits `eventCaptured` for every capture (`packages/browser/src/posthog-core.ts:2262`), and the recorder matches by name (`packages/browser-common/src/replay/recording-strategies.ts:251-253`, `:481`); posthog-ios `origin/main` `08ba80f8e6` invokes `onEventCaptured` for each queued event (`PostHog/PostHogSDK.swift:2907`), which replay forwards to V1 and group matching (`PostHog/Replay/PostHogReplayIntegration.swift:240-243`); posthog-android `origin/main` `1e5456b1e3` forwards each queued event to the replay handler (`posthog/src/main/java/com/posthog/PostHog.kt:1538-1540`).

#### Scenario: Matching event activates recording
- **GIVEN** session replay is enabled
- **AND** the remote config configures event trigger "$pageview"
- **AND** session recording is not active because the trigger has not fired
- **WHEN** the client captures an event named "$pageview"
- **THEN** session recording should be active

#### Scenario: Non-matching events do not activate recording
- **GIVEN** session replay is enabled
- **AND** the remote config configures event trigger "$pageview"
- **WHEN** the client captures an event named "some_other_event"
- **THEN** session recording should not be active

#### Scenario: Activation persists for the rest of the session
- **GIVEN** session replay is enabled
- **AND** the remote config configures event trigger "$pageview"
- **AND** an event named "$pageview" has activated recording for the current session
- **WHEN** the SDK re-resolves whether to record the same session
- **THEN** session recording should remain active

#### Scenario: New session requires a fresh matching event
- **GIVEN** session replay is enabled
- **AND** the remote config configures event trigger "$pageview"
- **AND** an event named "$pageview" has activated recording for the current session
- **WHEN** the session id rotates to a new session
- **THEN** session recording should not be active until the client captures "$pageview" again

#### Scenario: An event dropped by before-send does not activate the trigger
- **GIVEN** session replay is enabled
- **AND** the remote config configures event trigger "$pageview"
- **AND** a before-send hook drops events named "$pageview"
- **WHEN** the client captures an event named "$pageview"
- **THEN** session recording should not be active

#### Scenario: The SDK's own flag-called report satisfies an event trigger
- **GIVEN** session replay is enabled
- **AND** the remote config links recording to boolean flag "replay-flag"
- **AND** the remote config configures event trigger "$feature_flag_called"
- **AND** no feature flags are cached or bootstrapped
- **WHEN** a flags response arrives in which feature flag "replay-flag" is enabled for the user
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** session recording should be active
