## Narrative alignment

When syncing this delta, replace the **Browser consent APIs** bullet under **Interactions** so that it
still says browser consent semantics are richer than the mobile/core ones, that the mobile replay
restart requirements (new session, restart decision) do not apply to it, and that the browser has its
own replay requirement below. In **Behavior**, `optOut` step 5 and `optIn` step 4 should no longer read
as if only mobile SDKs stop and restart replay on a consent change.

## ADDED Requirements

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
