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
5. **Discard pending queues, cancel retries, and apply SDK-specific cleanup.** Opting out discards pending unsent items from in-memory and durable disk-backed queues (such as analytics, AI, replay, log, and trace queues), cancels scheduled flush and retry timers without transmitting, stops multi-batch drain loops before dispatching another batch, prevents late failure callbacks of in-flight pre-opt-out requests from re-enqueueing retries (even across a subsequent `optIn()`), and clears optimistic client-side deduplication markers whose corresponding events may be unsent or unacknowledged whenever opt-out takes effect (excluding browser cookieless no-ops or already-cookieless calls; see the requirements below). A network request of session replay that is not in an event yet is dropped, and already-captured queued `$snapshot` events are discarded (see `session-replay-network-timing`). Some SDKs also stop auxiliary systems such as session replay. Mobile client SDKs that stop session replay also record there and then whether the app wanted it, because that decides what opt-in restarts. A mobile client SDK whose fatal crashes are recorded by a platform mechanism it cannot turn off also records at opt-out that consent is off, so a crash recorded after that point is not sent on a later launch; OS-held deferred crash reports recorded while opted in remain governed by "Deferred crash reports honour consent at crash time" below.

### `optIn`

1. **Guard / no-op if unavailable.** Disabled or uninitialized SDKs no-op.
2. **Persist opted-in state.** Clear the local opt-out flag so capture becomes allowed again.
3. **Re-enable future capture.** Subsequent analytics APIs are processed normally.
4. **Re-enable SDK subsystems if needed.** Some SDKs restart paused integrations or queues. Where a mobile client SDK restarts session replay, a new session starts first.
5. **Keep the decision across restarts.** The opted-in state is persisted locally in audited SDKs.

## State & lifecycle

### State read

- current opt-out / consent state
- SDK enabled / initialization state

### State written

- persistent opt-out flag / consent status storage

### Lifecycle behavior

- Opt-out persists until the caller explicitly opts back in, or until `reset()` in SDKs where reset clears the opt-out state.
- Opt-out discards queued and retrying events by default; callers that want a final pre-opt-out event delivered must flush (or send it instantly) before calling `optOut()`.
- Opt-in restores normal capture for future calls only; dropped or discarded pre-withdrawal events are never recreated or resurrected.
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
- An HTTP request already in flight when `optOut()` is called MAY complete because transport requests cannot reliably be recalled, but its late failure callback MUST NOT enqueue a retry or retain events, even if `optIn()` ran before the failure arrived. Multi-batch drain loops stop before starting another batch once opted out.

## Interactions

- **`capture` / `group` / `alias`** — all are gated by the opt-out state in audited client SDKs.
- **`identify`** — opt-out blocks only the `$identify` / `$set` event. `identify` still updates local identity state (distinct id, anonymous id, identified flag) and person properties for flags, and reloads feature flags when the distinct id changes. Feature flag loading is not gated by opt-out. `bootstrap` follows the same rule: opt-out suppresses event emission, not the local identity state.
- **`reset`** — in several audited SDKs, reset clears the persisted opt-out state, so opt-out should not be treated as stronger-than-reset privacy state.
- **Session replay / integrations** — some SDKs stop or restart them when opt state changes. Where a mobile
  client SDK restarts replay on opt-in, the requirements below govern the new session and the restart decision. Opt-in restarts
  replay the app wanted at opt-out even when sampling, a linked flag, or an event trigger held it off then; those
  gates are evaluated again in the new session.
- **Queues, retries, and deduplication** — `optOut()` discards pending in-memory and durable disk queues (such as analytics, AI, replay, log, and trace queues), cancels flush/retry timers without transmitting, stops multi-batch drains before starting another batch, and prevents late in-flight failure callbacks from re-enqueueing retries (see `flush` and `retry-queue`). Whenever opt-out takes effect (excluding browser cookieless no-ops or already-cookieless calls), optimistic client-side deduplication markers (`$feature_flag_called`, `$experiment_exposure`, cached person-property hashes, initial `$set_once` sent markers) are cleared so a later `optIn()` does not silently suppress future events (see `feature-flag-called-tracker`, `experiment-exposure`, and `set-person-properties`).
- **Deferred crash reports** — where a mobile client SDK reconstructs a fatal crash on a later launch, the report follows the
  consent state at the time of the crash (see "Deferred crash reports honour consent at crash time" below), separately from runtime SDK event queues: a report recorded
  while opted out is never sent, and a consented report found by an opted-out launch stays untouched in platform storage and waits for opt-in (sending no network requests while opted out).
- **Browser consent APIs** — browser uses richer consent semantics than the mobile/core SDKs and maps opt-in/out to persistence and cookieless-mode behavior. Under `cookieless_mode: 'on_reject'`, opting out from non-cookieless mode discards pending non-cookieless queues and retries and suppresses retries for in-flight non-cookieless failures before switching to cookieless capture, while calling `opt_out_capturing()` while already cookieless preserves queued, retrying, and in-flight cookieless events; `cookieless_mode: 'always'` remains a no-op. Cross-tab opt-out signals also prevent other tabs from flushing or unloading stale queues while opted out. The mobile replay restart requirements below do not apply to browser.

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

### Requirement: Opt-out discards queued events and cancels pending retries

Calling `optOut()` or `opt_out_capturing()` SHALL discard pending unsent items from in-memory and durable queues (such as analytics, AI, replay, log, and trace queues), cancel flush/retry timers without transmitting, and stop multi-batch drains before another batch (subject to browser `cookieless_mode` below). Later `optIn()` SHALL NOT resurrect discarded items, including after restart. OS-held crash reports stay under "Deferred crash reports honour consent at crash time".

#### Scenario: Pending queued batch is discarded on opt-out
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and request batching enabled
- **AND** capture is called with event "Queued Before Opt Out"
- **WHEN** opt out is called before the batch flushes
- **AND** flush is called and the flush interval elapses
- **THEN** no network request should be sent for "Queued Before Opt Out"

#### Scenario: Pending retry is cancelled on opt-out
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server fails the first ingestion request with status 500
- **AND** capture is called with event "Retry Before Opt Out"
- **AND** the initial attempt fails and schedules a retry
- **WHEN** opt out is called
- **AND** the retry backoff window elapses and connectivity recovery runs
- **THEN** no retry request should be sent for "Retry Before Opt Out"

#### Scenario: Durable queued events are not resurrected after restart and opt-in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a durable event queue
- **AND** capture is called with event "Persisted Before Opt Out"
- **WHEN** opt out is called
- **AND** the application is relaunched
- **AND** opt in is called
- **AND** flush is called
- **THEN** no network request should be sent for "Persisted Before Opt Out"

#### Scenario: Multi-batch drain stops before sending the next batch on opt-out
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and max batch size 1
- **AND** the mock server holds the first ingestion request until released
- **AND** capture is called with event "First Batch" and event "Second Batch"
- **WHEN** flush is started
- **AND** opt out is called while the request for "First Batch" is in flight
- **AND** the first ingestion request is released with status 200
- **THEN** no ingestion request should be sent for "Second Batch"

#### Scenario: Unload or shutdown after opt-out sends no discarded events
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and request batching enabled
- **AND** capture is called with event "Before Unload Opt Out"
- **WHEN** opt out is called
- **AND** page unload or shutdown runs
- **THEN** no network request or beacon should be sent for "Before Unload Opt Out"

### Requirement: In-flight pre-opt-out failures do not re-enqueue retries

Whenever `optOut()` or `opt_out_capturing()` takes effect (excluding browser cookieless no-ops or already-cookieless calls), an HTTP request already in flight MAY complete, as transport requests cannot reliably be recalled. If that pre-opt-out request later fails with a retryable status or transport error, the SDK SHALL NOT enqueue a retry or retain its events for later delivery, even when `optIn()` or cookieless capture runs before the failure callback.

#### Scenario: In-flight request failing after opt-out is not retried
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server holds the first ingestion request until released
- **AND** capture is called with event "In Flight Failure" and flushed immediately
- **WHEN** opt out is called while the request is in flight
- **AND** the mock server releases the in-flight request with status 500
- **AND** the retry backoff window elapses
- **THEN** no retry request should be sent for "In Flight Failure"

#### Scenario: In-flight request failing after opt-out and opt-in is not retried
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server holds the first ingestion request until released
- **AND** capture is called with event "In Flight Re-Opt-In" and flushed immediately
- **WHEN** opt out is called while the request is in flight
- **AND** opt in is called before the in-flight request completes
- **AND** the mock server releases the in-flight request with status 500
- **AND** the retry backoff window elapses and flush is called
- **THEN** no retry request should be sent for "In Flight Re-Opt-In"

### Requirement: Opt-out resets optimistic deduplication markers

Whenever `optOut()` or `opt_out_capturing()` takes effect (excluding browser cookieless no-ops or already-cookieless calls), the SDK SHALL clear optimistic client-side deduplication markers whose event may be unsent or unacknowledged — including `$feature_flag_called` and `$experiment_exposure` trackers, cached person-property hashes, and initial `$set_once` sent markers — so a later `optIn()` does not suppress future events. Markers written only after 2xx need not be cleared.

#### Scenario: Feature flag called event is not suppressed after opt-out drop and opt-in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and request batching enabled
- **AND** cached feature flags contain flag "beta-ui" with value true
- **AND** get feature flag "beta-ui" is called before flushing
- **WHEN** opt out is called
- **AND** opt in is called
- **AND** get feature flag "beta-ui" is called again
- **AND** flush is called
- **THEN** the mock server should receive one "$feature_flag_called" event for flag "beta-ui"

#### Scenario: Feature flag called event is not suppressed after an in-flight failure is abandoned on opt-out
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server holds the first ingestion request until released
- **AND** cached feature flags contain flag "beta-ui" with value true
- **AND** get feature flag "beta-ui" is called and flushed immediately so the queue is empty while the request is in flight
- **WHEN** opt out is called while the request is in flight
- **AND** the mock server releases the in-flight request with status 500
- **AND** opt in is called
- **AND** get feature flag "beta-ui" is called again
- **AND** flush is called
- **THEN** after opt-in the mock server should receive one accepted "$feature_flag_called" event for flag "beta-ui"
- **AND** no retry request should be sent for the failed pre-opt-out attempt

#### Scenario: Person properties are not suppressed after opt-out drop and opt-in
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and request batching enabled
- **AND** person properties are captured before flushing
- **WHEN** opt out is called
- **AND** opt in is called
- **AND** the same person properties are captured again
- **AND** flush is called
- **THEN** the mock server should receive an event carrying those person properties

### Requirement: Browser cookieless on-reject preserves cookieless capture on opt-out

In browser SDKs with `cookieless_mode: 'on_reject'`, calling `opt_out_capturing()` while opted in SHALL discard pending non-cookieless queues and retries and suppress retries for in-flight non-cookieless failures before entering cookieless mode, then continue cookieless capture. Calling `opt_out_capturing()` while already cookieless SHALL preserve queued, retrying, and in-flight cookieless events. `cookieless_mode: 'always'` remains a no-op for `opt_out_capturing()`.

#### Scenario: Opting out from non-cookieless mode in cookieless on-reject discards pending non-cookieless events and continues cookieless capture
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** a fresh browser SDK initialized with `cookieless_mode: 'on_reject'` and request batching enabled
- **AND** the user is opted in (non-cookieless mode)
- **AND** capture is called with event "Pre-Reject Non-Cookieless Event"
- **WHEN** `opt_out_capturing()` is called before the batch flushes
- **AND** capture is called with event "Cookieless After Reject"
- **AND** the flush interval elapses
- **THEN** no network request should be sent for "Pre-Reject Non-Cookieless Event"
- **AND** the mock server should receive "Cookieless After Reject" as a cookieless event

#### Scenario: Calling opt-out while already in cookieless on-reject mode preserves queued cookieless events
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** a fresh browser SDK initialized with `cookieless_mode: 'on_reject'` and request batching enabled
- **AND** the SDK is already capturing in cookieless mode
- **AND** capture is called with event "Queued Cookieless Event"
- **WHEN** `opt_out_capturing()` is called before the batch flushes
- **AND** the flush interval elapses
- **THEN** the mock server should receive "Queued Cookieless Event" as a cookieless event

#### Scenario: Opt-out is a no-op in cookieless always mode
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** a fresh browser SDK initialized with `cookieless_mode: 'always'` and request batching enabled
- **AND** capture is called with event "Always Cookieless Event"
- **WHEN** `opt_out_capturing()` is called before the batch flushes
- **AND** the flush interval elapses
- **THEN** the mock server should receive "Always Cookieless Event"
