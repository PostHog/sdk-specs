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

1. **Resolve replay enablement.** Replay is gated first on the local replay configuration **and** the remote `sessionRecording` config both being active. If either disables replay, no recording occurs and no further control gates recording.
2. **Evaluate the linked feature flag.** When `linkedFlag` is set, resolve it against the loaded feature flags: a boolean flag must be `true`; a `{ flag, variant }` must resolve to the configured variant; a string flag pointing at a multivariate flag is satisfied for any present variant; a missing flag is not satisfied (an SDK that keeps its cached flags on a quota-limited response evaluates the cached value). Reading the linked flag sends no `$feature_flag_called` (see "Linked feature flag gating").
3. **Make the sampling decision.** When `sampleRate` is set, compute a deterministic decision keyed on the current session id, persist it for the session, and re-decide when the session id rotates or the rate changes. The remote rate is delivered as a string (a decimal between `"0.0"` and `"1.0"`) and is parsed to a number before comparison. `0.0` never samples in; `1.0` (or an absent rate) always samples in.
4. **Track event triggers.** When `eventTriggers` is set, watch events captured on the client (emitted through the capture API or by autocapture); the first such event whose name matches any configured trigger activates replay for the current session. Matching is by event name as the event passes through the capture pipeline — triggers are not evaluated server-side. Activation persists for that session and is re-armed on a new session.
5. **Track URL triggers and blocklist (URL-capable SDKs).** When `urlTriggers` is set, a current URL matching any trigger activates replay for the session. When `urlBlocklist` is set, replay pauses while the current URL matches and resumes when it no longer matches.
6. **Apply the minimum-duration gate.** When `minimumDurationMilliseconds` is set, buffer captured replay data and withhold a session's replay data until its captured activity reaches the minimum; sessions that never reach it are not emitted.
7. **Combine the controls.** Decide whether replay is active by combining the configured controls; controls that are not configured are ignored.
   - **Restrictive (AND)** — record only when every configured control is satisfied. This is the canonical default, the behavior when `triggerMatchType` is absent or `all`, and the only mode on mobile SDKs.
   - **Permissive (OR)** — on SDKs that expose `triggerMatchType: 'any'`, record when any configured control is satisfied: a matching trigger records even at a `0.0` sample rate, and a sampled-in session records before any trigger fires.
8. **Re-evaluate on change.** Re-run the decision when the session id rotates, the remote config updates, or feature flags change, starting or stopping replay so the live state matches the controls.
9. **Do not emit analytics events directly.** This logic controls replay capture state. The linked flag and flag leg reads send no `$feature_flag_called` (see "Linked feature flag gating"). Any replay snapshots or `$snapshot` traffic come from the replay subsystem once recording is active.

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
- **feature flags** — supply the linked-flag value; reading it sends no `$feature_flag_called` (see "Linked feature flag gating").
- **session manager** — supplies the session id that keys sampling and trigger activation; rotation re-arms triggers and re-decides sampling.
- **before-send hook** — runs inside the capture pipeline before an event reaches event-trigger matching, so an event it drops cannot activate a trigger; see the before-send hook spec.
- **`start-session-recording` / `stop-session-recording`** — the manual control surface. The browser start API can override specific local start gates for the next attempt; mobile manual start still respects event triggers.
- **`is-session-replay-active`** — reflects whether these controls currently allow recording.
- **session-replay-privacy** — masking/redaction applies once these controls allow capture.
- **hybrid / embedded native SDK** — in `posthog-react-native` and `posthog-flutter` the capture pipeline and the replay subsystem may live on different layers, so the ingestion-control decision must be coordinated across layers (see "Hybrid (multi-layer) SDK ingestion controls").

## Requirements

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

The SDK SHALL activate replay for the current session the first time the client captures an analytics event whose name matches any configured trigger, when the remote `sessionRecording` config specifies `eventTriggers` (a list of event names). Event triggers SHALL be matched against events captured on the client — those emitted through the SDK's capture API or by autocapture — by event name, as each event passes through the SDK's capture pipeline; they are not evaluated server-side. Because matching happens within the capture pipeline, it observes the event **after** the before-send hook stage (see the before-send hook spec): an event that before-send drops SHALL NOT activate a trigger. Activation SHALL persist for the remainder of that session and SHALL NOT carry over to a new session — a new session requires a fresh matching event. While event triggers are configured and the current session has not been activated (and no other control would independently activate it), the SDK SHALL NOT be actively recording.

SDKs MAY buffer pre-activation activity and flush it retroactively when a trigger fires (web), or begin capture only at activation (mobile); both are allowed variations.

This requirement applies to all replay-capable SDKs.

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

### Requirement: A held epoch survives an explicit stop and restart in the same session

On an SDK that implements "Interaction hold for unconfirmed-activity recording epochs", an explicit stop of session recording (`stopSessionRecording()` or the platform's equivalent) SHALL NOT discard the held epoch's buffered replay data. The hold suppresses the stop's final flush, so an SDK that clears the buffer there loses every snapshot taken before the stop, and an app that stops and restarts recording inside one session ships a recording that begins at the last restart, or none at all. The SDK SHALL keep the buffered data together with the epoch's hold state: its hold reason, whether the epoch is eligible for the clean-unload release, and whether it reached the emission size cap.

The next start of session recording SHALL adopt the kept data only when all of the following hold:

- the session id and the window id are unchanged since the stop;
- the new epoch has not buffered replay data of its own;
- the configuration that decides masking, blocking and redaction of recorded content is unchanged since the kept data was captured — the recorder fixed that masking when it captured the frames and cannot re-apply a stricter setting to them, so any change SHALL discard them; and
- identity did not switch between two identified users. An anonymous visitor who signs in keeps the data, because the epoch is that person's; a later switch to another identified user discards it.

Otherwise the SDK SHALL discard the kept data.

Adopted data SHALL stay held under the new epoch's hold: it is emitted only when that hold releases, as "Interaction hold for unconfirmed-activity recording epochs" describes, and the other emission gates — sampling, group eligibility, the effective minimum duration, and the URL blocklist — still apply to the restarted epoch. A kept rotation-born hold reason SHALL carry across the restart, so an adopted epoch never becomes a fresh-start hold that ships on a clean unload; the adopted epoch is eligible for that release only when both the new epoch and the kept epoch were. A kept epoch that had reached the emission size cap SHALL stay at the cap after the restart, so repeated restarts cannot grow a held buffer past it.

The SDK SHALL discard rather than keep the held data when:

- the stop is part of a session rotation restart, or the session or window id changes before the restart;
- the SDK is opted out. The SDK SHALL take that decision when the stop is called, so consent restored before a deferred stop finishes does not keep the data;
- the application discards buffered replay data explicitly (a `discard()`-style call); or
- a switch between identified users happens, whether the recorder is running, stopped, or still finishing a deferred stop.

Repeated stops before the next start SHALL keep the data. When a stop defers its teardown until queued replay events finish compressing and a start overtakes that stop, the SDK SHALL process those queued events into the kept buffer before the restart adopts it, unless the data is to be discarded or the epoch has already reached the emission size cap.

This requirement applies to the same SDKs as the interaction hold (currently posthog-js / web). An SDK that stays stopped before activation rather than buffering holds no epoch across a stop, and nothing here applies to it.

Reference: posthog-js [#6049](https://github.com/PostHog/posthog-js/pull/6049) (`41c7a37c0`), `packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts` (`_clearOrCarryHeldBuffer` keeps the buffer and the hold state at a stop, `_adoptHeldBufferCarriedAcrossStop` applies the adoption conditions at the next start, `_canReuseHeldData` compares the masking configuration and the identified distinct id, `discardHeldDataOnStop` is called by the core on an opt-out or a switch between identified users) and `packages/browser/src/extensions/replay/session-recording.ts`. Covering tests: `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts` ("held data saved across a stop and start in the same session": "ships the held data from before the restart once the visitor interacts", "discards the held data when masking gets stricter while recording is stopped", "discards the held data when another identified user signs in while recording is stopped", "keeps the held data when an anonymous visitor signs in while recording is stopped"), `lazy-sessionrecording-reset-rotation.test.ts` ("stop and start within one session": "keeps the held data through a repeated stop before the restart", "keeps a rotation-born hold from shipping on unload after the restart", "discards the held data when the session changes while stopped", "discards the held data when stopped by an opt-out", "keeps an overflowed held buffer bounded across many restarts", "does not restore held data after discard()"), and `lazy-sessionrecording-compression.test.ts` ("keeps held events still awaiting compression when a restart overtakes the deferred stop", "discards a held epoch stopped by an opt-out even when consent returns before compression finishes").

#### Scenario: A stop and restart in the same session keeps the held data
- **GIVEN** session replay is enabled
- **AND** a recording epoch is held with no confirmed user activity
- **WHEN** stop session recording is called
- **THEN** no replay data should be emitted
- **WHEN** start session recording is called in the same session and window
- **THEN** the data buffered before the stop should still be held
- **WHEN** the client captures a genuine user interaction event
- **THEN** the replay data buffered before the stop and after the restart should be emitted

#### Scenario: A restart without an interaction still emits nothing
- **GIVEN** session replay is enabled
- **AND** a recording epoch is held with no confirmed user activity
- **WHEN** stop session recording is called
- **AND** stop session recording is called again
- **AND** start session recording is called in the same session and window
- **THEN** the data buffered before the stop should still be held
- **AND** no replay data should be emitted

#### Scenario: An adopted rotation-born hold is not shipped on a clean unload
- **GIVEN** session replay is enabled
- **AND** a rotated session is held with no confirmed user activity
- **WHEN** stop session recording is called
- **AND** start session recording is called in the same session and window
- **WHEN** the page or app unloads cleanly
- **THEN** the held replay data should be discarded, not shipped

#### Scenario: A session change while stopped discards the held data
- **GIVEN** session replay is enabled
- **AND** a recording epoch is held with no confirmed user activity
- **WHEN** stop session recording is called
- **AND** the session id changes
- **AND** start session recording is called
- **THEN** the data buffered before the stop should be discarded
- **WHEN** the client captures a genuine user interaction event
- **THEN** no replay data from before the stop should be emitted

#### Scenario: An opt-out at the stop discards the held data
- **GIVEN** session replay is enabled
- **AND** a recording epoch is held with no confirmed user activity
- **AND** the client has opted out of capturing
- **WHEN** stop session recording is called
- **AND** the client opts back in to capturing
- **AND** start session recording is called in the same session and window
- **THEN** the data buffered before the stop should be discarded

#### Scenario: Stricter masking while stopped discards the held data
- **GIVEN** session replay is enabled
- **AND** a recording epoch is held with no confirmed user activity
- **WHEN** stop session recording is called
- **AND** the configuration that decides masking of recorded content changes
- **AND** start session recording is called in the same session and window
- **THEN** the data buffered before the stop should be discarded
