# Opt In Specification

## Purpose

`opt-in` and `opt-out` control whether the client SDK is allowed to capture and persist analytics data for the current installation/session.

They are a tightly-coupled pair:

- **`opt-out`** disables future capture
- **`opt-in`** re-enables capture after an opt-out

These APIs are primarily **local consent/state mutations**. In most SDKs they do not emit analytics events themselves, though the browser SDK has additional consent-specific behavior.

## Applicability

`client` — opt-in/opt-out are client-side consent/capture-gating APIs. Server SDKs are stateless per call and generally do not expose a comparable persistent per-user consent toggle.

## Public signatures

### Canonical client signatures

```ts
optIn(): void | Promise<void>
optOut(): void | Promise<void>
```

### Surface variants

- **posthog-js core / react-native:** `optIn()` / `optOut()`
- **iOS:** `optIn()` / `optOut()`
- **Android:** `optIn()` / `optOut()`
- **Flutter:** `optIn()` / `optOut()` (since 5.51.0) — `enable()` / `disable()` were deprecated in 5.51.0 and removed in 6.0
- **Unity:** `OptIn()` / `OptOut()` static methods
- **browser:** `opt_in_capturing(options?)` / `opt_out_capturing()`

Browser-specific opt-in accepts extra options such as a custom capture event name/properties for the consent action.

## Behavior

### `optOut`

1. **Guard / no-op if unavailable.** Disabled or uninitialized SDKs no-op.
2. **Persist opted-out state.** Store a local flag indicating capture is disabled.
3. **Block future capture.** Subsequent `capture(...)`, `group(...)`, and related APIs short-circuit while opted out. `identify(...)` does not short-circuit: it still updates local identity state and person properties for flags, and reloads feature flags when the distinct id changes. Only its `$identify` / `$set` event is not captured (see `identify`).
4. **Keep the decision across restarts.** The opted-out state is persisted locally in audited SDKs so it survives app restarts.
5. **Apply SDK-specific cleanup if needed.** Data the SDK accepted while opted in stays deliverable, including queued, retried, offline, or deferred data; opt-out stops new capture and does not discard that data. Client SDKs also stop auxiliary systems such as session replay — every mobile client SDK, and the browser SDK (see "Browser opt-out stops session replay and opt-in records afresh"). Mobile client SDKs that stop session replay also record there and then whether the app wanted it, because that decides what opt-in restarts. A mobile client SDK whose fatal crashes are recorded by a platform mechanism it cannot turn off also records at opt-out that consent is off, so a crash recorded after that point is not sent on a later launch.

### `optIn`

1. **Guard / no-op if unavailable.** Disabled or uninitialized SDKs no-op.
2. **Persist opted-in state.** Clear the local opt-out flag so capture becomes allowed again.
3. **Re-enable future capture.** Subsequent analytics APIs are processed normally.
4. **Re-enable SDK subsystems if needed.** Some SDKs restart paused integrations or queues. Where a mobile client SDK restarts session replay, a new session starts first; the browser SDK restarts replay in the same session, from a full snapshot.
5. **Keep the decision across restarts.** The opted-in state is persisted locally in audited SDKs.

## State & lifecycle

### State read

- current opt-out / consent state
- SDK enabled / initialization state

### State written

- persistent opt-out flag / consent status storage

### Lifecycle behavior

- Opt-out persists until the caller explicitly opts back in, or until `reset()` in SDKs where reset clears the opt-out state.
- Opt-in restores normal capture for future calls only; already-dropped events are not recreated.
- Browser consent-specific APIs may additionally reset or reinitialize persistence/session state when switching between consent modes.

## Error handling

- These APIs should not throw in normal operation.
- Repeated calls in the same state are typically harmless no-ops.
- Disabled / unavailable SDKs no-op.
- Storage failures are generally swallowed/logged rather than surfaced to application code.

## Concurrency & ordering guarantees

- Consent-state reads/writes are serialized by the SDK's normal storage / locking model.
- A `capture(...)` call issued after `optOut()` completes observes the opted-out state and is dropped.
- A `capture(...)` call issued after `optIn()` completes is allowed again.
- If a capture races with an opt transition, callers may observe either the pre-transition or post-transition behavior depending on ordering; no partial state is exposed.

## Interactions

- **`capture` / `group` / `alias`** — all are gated by the opt-out state in audited client SDKs.
- **`identify`** — opt-out blocks only the `$identify` / `$set` event. `identify` still updates local identity state (distinct id, anonymous id, identified flag) and person properties for flags, and reloads feature flags when the distinct id changes. Feature flag loading is not gated by opt-out. `bootstrap` follows the same rule: opt-out suppresses event emission, not the local identity state.
- **`reset`** — in several audited SDKs, reset clears the persisted opt-out state, so opt-out should not be treated as stronger-than-reset privacy state.
- **Session replay / integrations** — some SDKs stop or restart them when opt state changes. Where a mobile
  client SDK restarts replay on opt-in, the requirements below govern the new session and the restart decision. Opt-in restarts
  replay the app wanted at opt-out even when sampling, a linked flag, or an event trigger held it off then; those
  gates are evaluated again in the new session.
- **Deferred crash reports** — where a mobile client SDK reconstructs a fatal crash on a later launch, the report follows the
  consent state at the time of the crash (see "Deferred crash reports honour consent at crash time" below): a report recorded
  while opted out is never sent, and a consented report found by an opted-out launch waits for opt-in.
- **Browser consent APIs** — browser uses richer consent semantics than the mobile/core SDKs and maps opt-in/out to persistence and cookieless-mode behavior. The mobile replay restart requirements below — the new session and the restart decision — do not apply to it; the browser has its own replay requirement, "Browser opt-out stops session replay and opt-in records afresh".

## Requirements

### Requirement: Canonical opt-in behavior

The SDK SHALL implement the canonical `opt-in` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Opt out prevents event capture and persists consent state
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** opt out is called
- **THEN** is opt out should return true
- **AND** persistent storage should contain opt-out state "true"
- **WHEN** capture is called with event "Blocked"
- **THEN** no event should be enqueued

#### Scenario: Opt in re-enables capture and persists consent state
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** analytics capture is opted out
- **WHEN** opt in is called
- **THEN** is opt out should return false
- **AND** persistent storage should contain opt-out state "false"
- **WHEN** capture is called with event "Allowed"
- **THEN** one event named "Allowed" should be enqueued

#### Scenario: Opt out can clear local persistence when configured
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** persistent storage contains identity and super properties
- **WHEN** opt out is called with local data clearing enabled
- **THEN** persisted identity and super properties should be cleared
- **AND** analytics capture should be opted out

### Requirement: Opt-in restarts session replay in a new session

A mobile client SDK (iOS, Android, React Native, or Flutter on a native platform) that stops session replay while opted out SHALL start a new session before replay restarts on opt-in, so that no frame recorded after consent is attributed to the session that was active while the user was opted out. The requirement is on the observable outcome: after opt-in restarts replay, the current session id SHALL differ from the one in use at opt-out. Where a wrapper owns the session id rather than the native SDK, the wrapper SHALL perform the rotation. When the app wanted replay at opt-out, opt-in SHALL start the new session even if a linked flag or remote config that has not loaded keeps replay from starting, so that a later start does not resume the session that was active while the user was opted out. This requirement does not apply to browser `opt_in_capturing` / `opt_out_capturing`, which have their own consent semantics, or to Flutter on web, which leaves replay to posthog-js.

#### Scenario: Opt in restarts replay in a new session
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** session replay is configured and eligible to start
- **AND** the current session id is "session-123"
- **AND** session recording is active
- **WHEN** opt out is called
- **AND** opt in is called
- **THEN** session recording should be active
- **WHEN** get session id is called
- **THEN** the returned session id should not be "session-123"

#### Scenario: Opt in starts a new session while a linked flag holds replay off
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** session replay is enabled
- **AND** the remote config links recording to flag "replay-flag" variant "test"
- **AND** feature flag "replay-flag" resolves to variant "control" for the user
- **AND** the current session id is "session-123"
- **WHEN** opt out is called
- **AND** opt in is called
- **THEN** session recording should not be active
- **WHEN** get session id is called
- **THEN** the returned session id should not be "session-123"

### Requirement: Opt-in restarts the session replay the app wanted at opt-out

A mobile client SDK (iOS, Android, React Native, or Flutter on a native platform) that stops session replay while opted out SHALL decide at opt-out whether opt-in restarts session replay, from whether the app wanted replay then, not from whether it was recording. The app wants replay when session replay is enabled in its configuration or it called `startSessionRecording()`, and it has not called `stopSessionRecording()` since. When the app wanted replay, opt-in SHALL restart it in a new session even if sampling, a linked flag, or an event trigger held it off at opt-out; those gates SHALL be evaluated again for the new session. The SDK SHALL NOT restart a recording the app stopped before opting out: consent does not undo an explicit `stopSessionRecording()`. A start or stop call made while opted out SHALL NOT change that decision, because replay is stopped or uninstalled then. At launch the decision SHALL start from the configuration, so an application that launches opted out with session replay enabled records on its first opt-in. This requirement does not apply to the browser SDK or to Flutter on web: a browser `stopSessionRecording()` stays in effect through opt-out and opt-in, including when it is called while opted out.

#### Scenario: Opt in keeps a recording the app stopped stopped
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** session replay is configured and eligible to start
- **AND** session recording is active
- **WHEN** stop session recording is called
- **AND** opt out is called
- **AND** opt in is called
- **THEN** session recording should remain inactive
- **AND** is session replay active should return false

#### Scenario: Opt in restarts a recording the app started manually
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** session replay is not configured locally
- **AND** the current session id is "session-123"
- **WHEN** start session recording is called
- **AND** opt out is called
- **AND** opt in is called
- **THEN** session recording should be active
- **WHEN** get session id is called
- **THEN** the returned session id should not be "session-123"

#### Scenario: Opt in restarts replay that an event trigger held off at opt out
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** session replay is enabled
- **AND** the remote config configures event trigger "$pageview"
- **AND** the current session id is "session-123"
- **AND** session recording is inactive
- **WHEN** opt out is called
- **AND** opt in is called
- **THEN** session recording should not be active
- **WHEN** the trigger event is captured
- **THEN** session recording should be active
- **WHEN** get session id is called
- **THEN** the returned session id should not be "session-123"

#### Scenario: Stopping a recording while opted out does not block the restart
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** session replay is configured and eligible to start
- **AND** session recording is active
- **WHEN** opt out is called
- **AND** stop session recording is called
- **AND** opt in is called
- **THEN** session recording should be active

#### Scenario: An application that launched opted out records on its first opt in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** session replay is configured and eligible to start
- **AND** analytics capture is opted out
- **WHEN** opt in is called
- **THEN** session recording should be active

### Requirement: Browser opt-out stops session replay and opt-in records afresh

The browser SDK SHALL stop session replay when the visitor opts out, so that nothing recorded while
opted out is buffered, compressed, queued for retry, or sent, and SHALL start a new recording when
consent returns. Consent is enforced where the recorder collects data, not only where it sends it.

- **Hand over, then stop, before the consent change takes effect.** Before `opt_out_capturing()`
  stores the new consent value, the SDK SHALL give the recorder the chance to pass what it can
  already send to capture, and SHALL then stop it. Replay data recorded before the opt-out follows
  the rule for every other event captured before an opt-out (see `optOut` step 5): once captured, the
  request queue delivers it. A failure while handing over SHALL be logged and SHALL NOT prevent the
  opt-out from taking effect.
- **Data still held at the opt-out is kept for the same session, not parked for the next page.**
  Data the recorder holds until the first interaction SHALL stay with the stopped recorder, so a
  recording started later in the same session can adopt it and send it once that recording's hold is
  released. The opt-out itself SHALL NOT discard it. Data that any stop discards — held for a trigger
  or under the minimum duration — is discarded as on any other stop. Held data SHALL NOT be parked
  for a later page load, which could restore it under different masking settings.
- **Nothing recorded after the opt-out is retained.** While opted out, the SDK SHALL drop recorder
  events before they reach the buffer or the compression queue, and SHALL NOT queue recorder work for
  retry. A buffer filled before the opt-out SHALL be held rather than handed to capture, which would
  drop it.
- **Opt-in records afresh.** When consent returns — `opt_in_capturing()`, or a `clear_opt_in_out_capturing()`
  or `reset()` that leaves a state in which capture is allowed — the SDK SHALL run its normal replay
  start checks again, and the recording that follows SHALL begin with a full snapshot, because the
  player never saw the DOM changes made while opted out. Every ordinary start gate still applies:
  configuration, sampling, triggers, a linked flag, and an explicit `stopSessionRecording()`, which
  stays in effect through opt-out and opt-in (see `stop-session-recording`).
- **Consent changed in another browsing context.** A recorder SHALL treat a consent change it did not
  make as an interruption, including an opt-out that an opt-in already reversed before the recorder
  next read consent, and SHALL resume only from a full snapshot. The browser SDK does this by storing
  the time of the last opt-out next to the consent value, under the same storage key with `_out_at`
  appended, in the same cookie or local storage and with the same scope, and by comparing that time
  wherever it reads consent; clearing the stored consent leaves the time in place. The time is
  compared for change only, never for ordering, so a clock set backwards cannot hide an opt-out. An
  SDK MAY use another mechanism with the same observable outcome.

This requirement covers the browser SDK, and Flutter on web through it. The browser SDK does not
rotate the session on opt-in: "Opt-in restarts session replay in a new session" and "Opt-in restarts
the session replay the app wanted at opt-out" remain mobile-only, and a recording that starts after a
browser opt-in continues the same session, distinguished by its full snapshot. Cookieless `on_reject`
mode is out of scope: it resets identity on opt-out and discards the recorder.

Older recorder bundles and older cores are expected to pair with this behavior rather than defeat it:
a recorder paired with a core that does not stop it SHALL still drop what it records while opted out
and keep what it buffered before, and a core paired with a recorder that cannot hand over SHALL still
opt out.

#### Scenario: Opting out stops the recording and keeps what was already sendable
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** session replay is configured and eligible to start
- **AND** session recording is active
- **AND** the visitor has interacted with the page so recording data can be sent
- **WHEN** opt out is called
- **THEN** session recording should not be active
- **AND** the recording data captured before the opt out should be sent

#### Scenario: Nothing recorded while opted out is sent after opting back in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** session replay is configured and eligible to start
- **AND** session recording is active
- **WHEN** opt out is called
- **AND** the page changes while the visitor is opted out
- **AND** opt in is called
- **THEN** no snapshot describing the changes made while opted out should be sent

#### Scenario: Opting back in starts a new recording from a full snapshot
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** session replay is configured and eligible to start
- **AND** session recording is active
- **AND** opt out is called
- **WHEN** opt in is called
- **THEN** session recording should be active
- **AND** the first snapshot sent after the opt in should be a full snapshot

#### Scenario: An explicit stop is not undone by opting back in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** session replay is configured and eligible to start
- **AND** stop session recording is called
- **AND** opt out is called
- **WHEN** opt in is called
- **THEN** session recording should not be active

#### Scenario: Clearing the stored consent starts recording again when capture is allowed
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** session replay is configured and eligible to start
- **AND** opt out is called
- **WHEN** the stored consent state is cleared
- **AND** capture is allowed in the resulting state
- **THEN** session recording should be active

### Requirement: Deferred crash reports honour consent at crash time

A client SDK that reconstructs a terminating failure on a later launch rather than capturing it in-process (a native crash, an out-of-memory termination, or any failure recorded by a platform mechanism that outlives the process; iOS, Android, and React Native and Flutter on a native platform through the native SDK) SHALL decide whether to send the reconstructed `$exception` from the consent state at the time of the failure, not from the consent state at the time the report is found. A report of a failure that occurred while the SDK was opted out SHALL NOT be sent on any later launch, regardless of the consent state at that launch. A report of a failure that occurred while the SDK was opted in SHALL remain deliverable: when the launch that finds it is opted out, the SDK SHALL leave the report in place and SHALL deliver it once the user opts in, where the platform still holds it, and SHALL NOT discard or acknowledge it merely because opt-out happened later. The requirement is on the observable outcome, not the mechanism: because the recording mechanism usually cannot be disabled once installed, the SDK MAY mark the recording context at opt-out so that a report recorded after that point carries the marker, or MAY persist the opt-out intervals and compare each report's failure time against them. Where the SDK writes identity or event properties into the crash context (see `exception-steps`, "Crash-durable persistence for fatal-crash SDKs"), opting out SHALL also stop that context from carrying the user's identity or properties into any later failure. Reports recorded by SDK versions that predate the consent signal are out of scope and MAY be sent. This requirement does not apply to the browser SDK, to Flutter on web, or to uncaught-exception handlers that capture in-process, whose `$exception` is gated at capture time by `consent-gating`.

#### Scenario: A crash recorded while opted out is not sent after opt in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the SDK reconstructs terminating failures on a later launch
- **AND** analytics capture is opted out
- **WHEN** a terminating failure is recorded at "2025-01-01T00:10:00Z"
- **AND** the application is relaunched
- **AND** opt in is called
- **THEN** no event named "$exception" should be enqueued
- **AND** no event named "$exception" should be sent

#### Scenario: A crash recorded while opted in is delivered once consent returns
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the SDK reconstructs terminating failures on a later launch
- **AND** analytics capture is opted in
- **WHEN** a terminating failure is recorded at "2025-01-01T00:10:00Z"
- **AND** the application is relaunched with analytics capture opted out
- **THEN** no event named "$exception" should be enqueued
- **AND** no network request should be sent
- **WHEN** opt in is called
- **THEN** one event named "$exception" should be enqueued
- **AND** that event should describe the failure recorded at "2025-01-01T00:10:00Z"

#### Scenario: A crash after a runtime opt out is not sent after opt in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the SDK reconstructs terminating failures on a later launch
- **WHEN** opt out is called
- **AND** a terminating failure is recorded at "2025-01-01T00:10:00Z"
- **AND** the application is relaunched
- **AND** opt in is called
- **THEN** no event named "$exception" should be enqueued
- **AND** no event named "$exception" should be sent

### Requirement: Consent event is captured once per opt-in transition

An SDK that captures a consent event when the caller opts in — `$opt_in` in the browser — SHALL
capture it only when the call changes the stored consent state. When the caller is already opted
in, the SDK SHALL capture no consent event.

Consent managers commonly call the opt-in API from a consent-change callback that fires on every
page load once consent is stored, so capturing on every call sends one consent event per page view
that records nothing the previous one did not.

A caller-supplied consent event name is the same event under another name and SHALL be suppressed
on the same terms.

Consent already stored and read back by a later page load or SDK instance counts as already opted
in. Opting out and opting back in, and a `reset()` followed by an opt-in, are transitions and SHALL
capture the consent event again.

Suppression covers the consent event only. Everything else the opt-in path does — persisting the
consent state, resuming capture, draining queued work, and restarting subsystems such as session
replay and surveys — SHALL still run on a repeat call.

#### Scenario: Opting in twice captures one consent event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the SDK captures a consent event on opt in
- **WHEN** opt in is called
- **THEN** one consent event should be enqueued
- **WHEN** opt in is called again
- **THEN** no further consent event should be enqueued

#### Scenario: A custom consent event name is suppressed on the same terms
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the SDK captures a consent event on opt in
- **AND** analytics capture is opted in
- **WHEN** opt in is called with a custom consent event name
- **THEN** no event with that name should be enqueued

#### Scenario: Stored consent read on a later load captures no consent event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** the mock PostHog server is reset
- **AND** persistent storage contains opt-out state "false"
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the SDK captures a consent event on opt in
- **WHEN** opt in is called
- **THEN** no consent event should be enqueued

#### Scenario: Opting out and back in captures the consent event again
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the SDK captures a consent event on opt in
- **AND** analytics capture is opted in
- **WHEN** opt out is called
- **AND** opt in is called
- **THEN** one consent event should be enqueued

#### Scenario: A repeat opt in still resumes capture
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** analytics capture is opted in
- **WHEN** opt in is called again
- **THEN** is opt out should return false
- **AND** persistent storage should contain opt-out state "false"
- **WHEN** capture is called with event "Allowed"
- **THEN** one event named "Allowed" should be enqueued
