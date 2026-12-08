# Session Replay Ingestion Controls Specification

## Purpose

`session-replay-ingestion-controls` is the client-side decision logic that determines whether session replay capture is active for the current session, based on the remote `sessionRecording` configuration delivered alongside feature flags. It governs the **automatic** record / don't-record decision — distinct from the manual `start-session-recording` / `stop-session-recording` APIs.

It exists because session replay must respect a set of server-driven "ingestion controls" — a replay enablement flag, an optional linked feature flag, sampling, event triggers, URL triggers, a URL blocklist, and a minimum duration — and because SDKs differ in how those controls are **combined**. Under the V1 configuration, web (`posthog-js`) supports a restrictive (AND) and a permissive (OR) combination, while mobile SDKs (`posthog-ios`, `posthog-android`) implement only the restrictive (AND) combination. V2 trigger groups, which every platform can receive, are specified in `session-replay-trigger-groups`.

Scope note: this spec covers the **V1** trigger configuration — the flat `sessionRecording` fields below (`version: 1`). V2 "trigger groups" (`version: 2`, a `triggerGroups` array with per-group sampling and minimum duration, event property filters, and union across groups) are carried in the **same** remote config and specified in `session-replay-trigger-groups`, which also owns the rule for choosing between the two versions. When trigger groups apply, this spec's per-session controls — linked flag, sampling, event and URL triggers, minimum duration, and match type — do not apply; the replay enablement gate, the URL blocklist, and the interaction hold still do. The flat V1 fields remain part of the wire config alongside `version`/`triggerGroups` for SDKs that do not implement trigger groups, so V1 is current shipping behavior rather than removed legacy.

## Applicability

`client` — browser and UI/mobile SDKs that own session replay capture. Server SDKs do not observe a session timeline or record replay payloads. Hybrid SDKs that embed a native replay SDK (`posthog-react-native`, `posthog-flutter`) are in scope; because their capture pipeline and replay subsystem can live on different layers, see "Hybrid (multi-layer) SDK ingestion controls".

## Public signature(s)

No public API. The controls arrive in the remote `sessionRecording` config (resolved together with feature flags) and gate replay automatically. The relevant inputs:

```ts
// remote sessionRecording config (resolved with feature flags).
// Master enablement is the presence of this config: the server returns a
// falsy/absent `sessionRecording` (e.g. `false`) to disable replay entirely.
sessionRecording: {
  linkedFlag?: string | { flag: string; variant: string } | null
  sampleRate?: string | null                            // decimal 0.0–1.0, delivered as a string; parse before use
  minimumDurationMilliseconds?: number | null
  eventTriggers?: string[]
  urlTriggers?: { url: string; matching: 'regex' }[]    // URL-capable SDKs only
  urlBlocklist?: { url: string; matching: 'regex' }[]   // URL-capable SDKs only
  triggerMatchType?: 'all' | 'any'  // SDKs with a configurable match type (web); absent ⇒ 'all'
  version?: 1 | 2                   // 2 selects trigger groups; see session-replay-trigger-groups
}
```

Local replay configuration (e.g. browser `session_recording`, native `sessionReplayConfig`) supplies the local master switch and a sample-rate fallback. These controls have no caller-facing method; their observable effect is whether replay is active, which the `is-session-replay-active` API reports.

## Behavior

1. **Resolve replay enablement.** Replay is gated first on the local replay configuration **and** the remote `sessionRecording` config both being active. If either disables replay, no recording occurs and no further control gates recording. posthog-ios and posthog-android still evaluate and report the linked flag when the app has replay off locally (see "Linked feature flag gating").
2. **Evaluate the linked feature flag.** When `linkedFlag` is set, resolve it against the loaded feature flags: a boolean flag must be `true`; a `{ flag, variant }` must resolve to the configured variant; a string flag pointing at a multivariate flag is satisfied for any present variant; a missing flag is not satisfied (an SDK that keeps its cached flags on a quota-limited response evaluates the cached value). Evaluating the linked flag reports it as called through the ordinary flag-called path (see "Linked feature flag gating").
3. **Make the sampling decision.** When `sampleRate` is set, compute a deterministic decision keyed on the current session id, persist it for the session, and re-decide when the session id rotates or the rate changes. The remote rate is delivered as a string (a decimal between `"0.0"` and `"1.0"`) and is parsed to a number before comparison. `0.0` never samples in; `1.0` (or an absent rate) always samples in.
4. **Track event triggers.** When `eventTriggers` is set, watch events captured on the client (emitted through the capture API or by autocapture); the first such event whose name matches any configured trigger activates replay for the current session. Matching is by event name as the event passes through the capture pipeline — triggers are not evaluated server-side. Activation persists for that session and is re-armed on a new session.
5. **Track URL triggers and blocklist (URL-capable SDKs).** When `urlTriggers` is set, a current URL matching any trigger activates replay for the session. When `urlBlocklist` is set, replay pauses while the current URL matches and resumes when it no longer matches.
6. **Apply the minimum-duration gate.** When `minimumDurationMilliseconds` is set, buffer captured replay data and withhold a session's replay data until its captured activity reaches the minimum; sessions that never reach it are not emitted.
7. **Combine the controls.** Decide whether replay is active by combining the configured controls; controls that are not configured are ignored.
   - **Restrictive (AND)** — record only when every configured control is satisfied. This is the canonical default, the behavior when `triggerMatchType` is absent or `all`, and the only mode on mobile SDKs.
   - **Permissive (OR)** — on SDKs that expose `triggerMatchType: 'any'`, record when any configured control is satisfied: a matching trigger records even at a `0.0` sample rate, and a sampled-in session records before any trigger fires.
8. **Re-evaluate on change.** Re-run the decision when the session id rotates, the remote config updates, or feature flags change, starting or stopping replay so the live state matches the controls.
9. **Do not emit analytics events directly.** This logic controls replay capture state. The linked flag and flag leg reports go through the SDK's ordinary flag-called path (see "Linked feature flag gating"). Any replay snapshots or `$snapshot` traffic come from the replay subsystem once recording is active.

## State & lifecycle

### State read

- local and remote replay enablement
- `linkedFlag` config and the resolved feature flags
- `sampleRate` (remote or local fallback) and the persisted sampling decision for the session
- `eventTriggers` and the persisted trigger-activated session id
- `urlTriggers` / `urlBlocklist` and the current URL (URL-capable SDKs)
- `minimumDurationMilliseconds` and the buffered duration of captured activity
- `triggerMatchType` where the SDK supports it
- the current session id

### State written

- the persisted per-session sampling decision
- the persisted trigger-activated session id (event / URL)
- replay-active / paused / buffering runtime state
- session-scoped debug properties where the SDK records them

### Lifecycle behavior

- **Setup:** controls are resolved from cached remote config when the replay integration installs; the SDK subscribes to remote-config updates, event captures, and session-id changes.
- **Capture:** each captured event is checked against event triggers; each navigation is checked against URL triggers and the URL blocklist (URL-capable SDKs).
- **Session rotation:** triggers are re-armed for the new session, sampling is re-decided, and recording is stopped or started to match. Whether the new epoch comes from an inactivity-timeout rotation or a fresh session start, the SDK withholds its buffered replay data until confirmed user activity, an independent trigger, or an explicit recording override releases it (see "Interaction hold for unconfirmed-activity recording epochs").
- **Remote-config update:** controls are re-resolved; recording stops when the session becomes ineligible.
- **Teardown:** stopping replay clears runtime state; persisted per-session decisions remain until the session rotates or storage is reset.

## Error handling

- The gating decision never throws into the host app.
- Malformed or out-of-range config values are ignored with a logged warning (for example, a sample rate outside `0.0`–`1.0` or a negative minimum duration) and treated as unconfigured.
- A missing linked flag is treated as not satisfied (fail closed). This includes a flag that a quota-limited response left without a value; an SDK that keeps its cached flags on a quota-limited response evaluates the cached value.
- Before a configured trigger activates, SDKs either buffer captured activity (web) or stay stopped (mobile); neither emits replay until the session is eligible.

## Concurrency & ordering guarantees

- The sampling decision is deterministic and stable for a given session id, so repeated evaluations within a session agree and a rotated session is re-decided.
- Trigger activation persists for the session and is re-armed on rotation; a control that is not configured never blocks recording.
- Event-capture and session-change listeners may fire from any thread; replay-state writes are serialized onto the replay integration's thread where the platform requires it (mobile posts to the main thread).

## Interactions

- **remote config** — delivers the `sessionRecording` controls, resolved together with feature flags.
- **feature flags** — supply the linked-flag value; evaluating the linked flag reports the flag as called through the ordinary flag-called path (see "Linked feature flag gating").
- **session manager** — supplies the session id that keys sampling and trigger activation; rotation re-arms triggers and re-decides sampling.
- **before-send hook** — runs inside the capture pipeline before an event reaches event-trigger matching, so an event it drops cannot activate a trigger; see the before-send hook spec.
- **`start-session-recording` / `stop-session-recording`** — the manual control surface. The browser start API can override specific local start gates for the next attempt; mobile manual start still respects event triggers.
- **`is-session-replay-active`** — reflects whether these controls currently allow recording.
- **session-replay-privacy** — masking/redaction applies once these controls allow capture.
- **hybrid / embedded native SDK** — in `posthog-react-native` and `posthog-flutter` the capture pipeline and the replay subsystem may live on different layers, so the ingestion-control decision must be coordinated across layers (see "Hybrid (multi-layer) SDK ingestion controls").

## Requirements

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

### Requirement: Sampling gating

The SDK SHALL make a **deterministic** sampling decision keyed on the current session id whenever the remote `sessionRecording` config specifies a `sampleRate` between 0.0 and 1.0 (delivered as a string and parsed to a number), so the same session id always yields the same decision. The SDK SHALL persist the decision for the lifetime of the session and SHALL re-decide when the session id rotates or when the sample rate changes. A sample rate of 0.0 SHALL never sample a session in; a sample rate of 1.0 (or an absent rate) SHALL always sample in. When sampling is the only configured control, a sampled-out session SHALL NOT record.

This requirement applies to all replay-capable SDKs.

#### Scenario: Full sample rate records the session
- **GIVEN** session replay is enabled
- **AND** the remote config sets the recording sample rate to 1.0
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: Zero sample rate does not record the session
- **GIVEN** session replay is enabled
- **AND** the remote config sets the recording sample rate to 0.0
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: Sampling decision is stable within a session
- **GIVEN** session replay is enabled
- **AND** the remote config sets the recording sample rate to 0.5
- **AND** the SDK has made a sampling decision for the current session id
- **WHEN** the SDK re-resolves whether to record the same session id
- **THEN** the sampling decision should be unchanged from the first decision

#### Scenario: New session id re-decides sampling
- **GIVEN** session replay is enabled
- **AND** the remote config sets the recording sample rate to 0.5
- **AND** the SDK has made a sampling decision for the current session id
- **WHEN** the session id rotates and the SDK resolves recording for the new session id
- **THEN** a fresh sampling decision should be made for the new session id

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

### Requirement: URL-trigger gating

When the remote `sessionRecording` config specifies `urlTriggers` (regex patterns), the SDK SHALL activate replay for the current session when the current URL matches any configured trigger. Activation SHALL persist for the remainder of that session.

This requirement applies only to SDKs with a URL / navigation concept (for example the browser SDK). SDKs without URLs — including the mobile SDKs (`posthog-ios`, `posthog-android`) — are exempt and SHALL NOT be required to implement URL triggers.

#### Scenario: Matching URL activates recording
- **GIVEN** a URL-capable SDK with session replay enabled
- **AND** the remote config configures a URL trigger matching "/checkout"
- **AND** session recording is not active
- **WHEN** the current URL changes to one matching "/checkout"
- **THEN** session recording should be active

#### Scenario: Non-matching URL does not activate recording
- **GIVEN** a URL-capable SDK with session replay enabled
- **AND** the remote config configures a URL trigger matching "/checkout"
- **WHEN** the current URL is one that does not match "/checkout"
- **THEN** session recording should not be active

### Requirement: URL blocklist pause and resume

The SDK SHALL pause replay capture while the current URL matches any pattern in the remote `sessionRecording` config's `urlBlocklist` (regex patterns), and SHALL resume capture when the URL no longer matches. The blocklist pause SHALL take effect independently of how the session was activated.

This requirement applies only to SDKs with a URL / navigation concept. SDKs without URLs — including the mobile SDKs — are exempt.

#### Scenario: Navigating to a blocklisted URL pauses recording
- **GIVEN** a URL-capable SDK with session replay enabled and active
- **AND** the remote config configures a URL blocklist matching "/account"
- **WHEN** the current URL changes to one matching "/account"
- **THEN** session recording should be paused

#### Scenario: Navigating away from a blocklisted URL resumes recording
- **GIVEN** a URL-capable SDK with session replay enabled and active
- **AND** the remote config configures a URL blocklist matching "/account"
- **AND** recording is paused because the current URL matches "/account"
- **WHEN** the current URL changes to one that does not match "/account"
- **THEN** session recording should resume

### Requirement: Minimum-duration buffering gate

When the remote `sessionRecording` config uses the V1 trigger configuration and specifies `minimumDurationMilliseconds`, the SDK SHALL buffer captured replay data and SHALL NOT emit a session's replay data until the session's captured activity has reached the configured minimum duration. A session whose captured activity never reaches the minimum SHALL NOT have its replay data emitted. The minimum-duration gate governs when buffered data is emitted; it does not by itself decide whether the other controls activate recording.

When the remote config selects trigger groups (`session-replay-trigger-groups`), `minimumDurationMilliseconds` SHALL NOT apply. The minimum is then the effective group minimum that spec defines — the lowest `minDurationMs` among the activated groups — and it keeps the same role: a release gate on already-activated replay data, never part of the record / don't-record combination.

This requirement applies to all replay-capable SDKs.

#### Scenario: Replay data is withheld below the minimum duration
- **GIVEN** session replay is enabled and otherwise eligible
- **AND** the remote config sets the minimum duration to 5000 milliseconds
- **WHEN** the session has captured less than 5000 milliseconds of activity
- **THEN** the session's replay data should not be emitted

#### Scenario: The V1 minimum does not apply under trigger groups
- **GIVEN** session replay is enabled
- **AND** the remote config selects trigger groups with one group that has no conditions and no `minDurationMs`
- **AND** the remote config also carries a V1 `minimumDurationMilliseconds` of 5000
- **WHEN** the session has captured less than 5000 milliseconds of activity
- **THEN** the session's replay data should be emitted

#### Scenario: Replay data is emitted once the minimum duration is reached
- **GIVEN** session replay is enabled and otherwise eligible
- **AND** the remote config sets the minimum duration to 5000 milliseconds
- **WHEN** the session's captured activity reaches or exceeds 5000 milliseconds
- **THEN** the buffered replay data should be emitted

### Requirement: Restrictive (AND) combination of ingestion controls

When more than one ingestion control is configured, the SDK SHALL record the session only when **all** configured controls are simultaneously satisfied: the linked flag (if configured) is satisfied **and** the session is sampled in (if sampling is configured) **and** every configured trigger (event and, where supported, URL) has activated. Controls that are not configured SHALL be ignored. Until all configured controls are satisfied, the SDK SHALL NOT emit replay for the session (it MAY buffer where supported). The minimum-duration gate is **not** one of these activation controls — it governs when already-activated replay data is emitted (see "Minimum-duration buffering gate") and is never part of the AND/OR combination.

This is the canonical default combination. Every replay-capable SDK SHALL implement it. On SDKs that expose a configurable trigger match type it is the behavior when the match type is absent or set to `all`; on mobile SDKs it is the only supported combination.

#### Scenario: Event trigger with zero sampling does not record even when the event fires
- **GIVEN** session replay is enabled
- **AND** the SDK applies the restrictive (AND) combination
- **AND** the remote config configures event trigger "$pageview" and a sample rate of 0.0
- **WHEN** the client captures an event named "$pageview"
- **THEN** session recording should not be active because sampling did not pass

#### Scenario: All configured controls satisfied records the session
- **GIVEN** session replay is enabled
- **AND** the SDK applies the restrictive (AND) combination
- **AND** the remote config configures event trigger "$pageview" and a sample rate of 1.0
- **WHEN** the client captures an event named "$pageview"
- **THEN** session recording should be active

#### Scenario: Unsatisfied linked flag blocks recording even when sampled in
- **GIVEN** session replay is enabled
- **AND** the SDK applies the restrictive (AND) combination
- **AND** the remote config links recording to boolean flag "replay-flag" and sets a sample rate of 1.0
- **AND** feature flag "replay-flag" is not enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

### Requirement: Permissive (OR) combination of ingestion controls

When an SDK exposes a configurable trigger match type and it is set to `any`, the SDK SHALL record the session when **any** configured control is satisfied: the session is sampled in, **or** any configured trigger (event or URL) has activated, **or** the linked flag is satisfied. As a result a matching event SHALL start recording even at a 0.0 sample rate, and a sampled-in session SHALL record even before any trigger has fired.

This requirement applies only to SDKs that expose a configurable trigger match type (for example the browser SDK). SDKs without a configurable trigger match type — including the mobile SDKs (`posthog-ios`, `posthog-android`) — SHALL always apply the restrictive (AND) combination and are NOT required to satisfy this requirement.

#### Scenario: Matching event records at zero sampling
- **GIVEN** an SDK with a configurable trigger match type and session replay enabled
- **AND** the remote config sets the trigger match type to "any"
- **AND** the remote config configures event trigger "$pageview" and a sample rate of 0.0
- **WHEN** the client captures an event named "$pageview"
- **THEN** session recording should be active

#### Scenario: Sampled-in session records before any trigger fires
- **GIVEN** an SDK with a configurable trigger match type and session replay enabled
- **AND** the remote config sets the trigger match type to "any"
- **AND** the remote config configures event trigger "$pageview" and a sample rate of 1.0
- **WHEN** the SDK resolves whether to record the current session before "$pageview" is captured
- **THEN** session recording should be active

#### Scenario: No control satisfied does not record
- **GIVEN** an SDK with a configurable trigger match type and session replay enabled
- **AND** the remote config sets the trigger match type to "any"
- **AND** the remote config configures event trigger "$pageview" and a sample rate of 0.0
- **WHEN** the SDK resolves whether to record the current session before "$pageview" is captured
- **THEN** session recording should not be active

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

### Requirement: Interaction hold for unconfirmed-activity recording epochs

When a new recording epoch begins — whether from a session id rotating because of an inactivity/idle timeout, or from a fresh (non-rotation) session start — without confirmed user activity for that epoch, the SDK SHALL withhold emitting the epoch's buffered replay data until the earliest of: the first genuine user interaction is captured, an event/URL trigger independently activates recording, or an explicit recording override (for example a `startSessionRecording(...)`-style call, which is explicit intent to record) is invoked. Buffered data held under this rule that is never released SHALL NOT be emitted. A clean page/app unload SHALL release and ship a held fresh-start epoch's buffered data, preserving pre-hold behavior for passive visits (e.g. reading, watching); a held rotation-born epoch's data SHALL NOT be released on unload and is discarded instead — an idle tab that rotates and is never interacted with again must not ship a recording.

When adding the next replay event would make a held epoch's buffered data exceed the emission size cap (the buffer size at which the SDK would otherwise flush a non-held buffer as a single emission), the SDK SHALL stop collecting further replay data for that epoch until the hold is released but SHALL NOT discard what it has already buffered — the cap bounds the memory either way, and discarding would lose the epoch start, which the hold exists to preserve. On release the retained data SHALL be emitted, and the SDK SHALL take a fresh full snapshot so playback is continuous across the gap between the cap and the release point. Reaching the cap SHALL NOT by itself make a held fresh-start epoch ineligible for the clean-unload release. A held epoch at the cap that is never released SHALL still emit nothing.

A trigger group (`session-replay-trigger-groups`) with a matching event leg counts as an event trigger for this release, even while the group stays pending on another leg; a URL-leg or flag-leg match does not, because those legs fire without a human present. Releasing the hold does not by itself make the group eligible: group eligibility, sampling, the effective minimum duration, and the URL blocklist remain separate emission gates. Reference: posthog-js `origin/main` `480395c443`, `packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:1044-1050` (`_onTriggerActivated` releases the hold only for `triggerType === 'event'`; reached from `recording-strategies.ts:504-506` with no combined-status check, `:508-510` at `eb2f69258`; no posthog-js test on `origin/main` covers an event leg on a group that stays pending on another leg, source only). Covering tests: `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:2262` ("an event trigger match releases the hold and ships under the rotated session id"), `:2292` ("an event trigger whose property filters do not match retains the hold"), `:2312` ("a URL trigger activation does not release the hold"), `:2329` ("releases a hold that begins after the initial-flush unhook optimization").

This requirement applies to SDKs whose sessions can start or rotate without a confirmed-interaction signal (currently posthog-js / web). SDKs without this concept, or whose sessions never start/rotate this way, are exempt.

#### Scenario: Idle-timeout rotation withholds recording until interaction
- **GIVEN** session replay is enabled and active
- **AND** the current session is idle with no confirmed user interaction
- **WHEN** the session id rotates because of an inactivity timeout
- **THEN** the rotated session's replay data should be withheld
- **WHEN** the client captures a genuine user interaction event
- **THEN** the withheld replay data should be released and recording should be active

#### Scenario: A fresh session start without confirmed activity is held until interaction
- **GIVEN** session replay is enabled
- **AND** the SDK starts a brand-new session that is not the result of an idle-timeout rotation
- **AND** no user activity has been confirmed for the new session yet
- **WHEN** the SDK resolves whether to record the session
- **THEN** the session's replay data should be withheld
- **WHEN** the client captures a genuine user interaction event
- **THEN** the withheld replay data should be released and recording should be active

#### Scenario: A clean unload ships a held fresh-start epoch but not a held rotation-born epoch
- **GIVEN** session replay is enabled
- **AND** a fresh session start is held with no confirmed user activity
- **WHEN** the page or app unloads cleanly
- **THEN** the held fresh-start epoch's buffered replay data should be released and shipped
- **GIVEN** a rotated session is held with no confirmed user activity
- **WHEN** the page or app unloads cleanly
- **THEN** the held rotation-born epoch's buffered replay data should be discarded, not shipped

#### Scenario: A held epoch at the size cap keeps its data and ships it on release
- **GIVEN** session replay is enabled
- **AND** a recording epoch is held with no confirmed user activity
- **WHEN** adding the next replay event would make the held epoch's buffered data exceed the emission size cap
- **THEN** no replay data should be emitted
- **AND** further replay data for the epoch should not be collected
- **AND** the data buffered before the cap should be retained
- **WHEN** the client captures a genuine user interaction event
- **THEN** the retained buffered data should be emitted
- **AND** a fresh full snapshot should be taken so playback continues across the gap

#### Scenario: A clean unload ships a fresh-start hold that reached the size cap
- **GIVEN** session replay is enabled
- **AND** a fresh session start is held with no confirmed user activity
- **AND** the held epoch has stopped collecting because the next replay event would have made its buffered data exceed the emission size cap
- **WHEN** the page or app unloads cleanly
- **THEN** the retained buffered data should be released and shipped
- **AND** a fresh full snapshot should be taken so playback continues across the gap

#### Scenario: An event-leg trigger-group activation releases the hold but a URL-leg activation does not
- **GIVEN** session replay is enabled and the remote config selects trigger groups
- **AND** a rotated session is held with no confirmed user activity
- **WHEN** a group whose URL leg matches the current URL activates
- **THEN** the held replay data should remain withheld
- **WHEN** the client captures an event that matches a group's event leg
- **THEN** the withheld replay data should be released

#### Scenario: A matching event leg releases the hold while its group stays pending
- **GIVEN** session replay is enabled and the remote config selects trigger groups
- **AND** a group with match type "all" has event condition "$pageview" and a URL condition matching "/checkout"
- **AND** a rotated session is held with no confirmed user activity and the current URL does not match "/checkout"
- **WHEN** the client captures an event named "$pageview"
- **THEN** the hold should be released
- **AND** the group should remain pending
- **AND** no replay data should be emitted
