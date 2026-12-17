# Mark User Activity Specification

## Purpose

`mark-user-activity` is the optional public client API through which a host application tells the SDK that the visitor is active, for engagement the SDK cannot observe through platform input.

Sessions and session replay treat clicks, key presses, scrolls and touches as activity. An application the visitor drives without that input — a voice agent is the clearest case — looks idle to the SDK: the recording goes idle and drops what the app renders, and the session rotates mid-use. This API gives those applications a first-class signal, so they do not fake clicks or hidden media playback to stay "active", which would pollute click, heatmap and rage-click data.

It covers:

- the public signature and what an accepted call means for the session
- the guards that decide whether a call is accepted
- the optional `reason` label and the rule that it never carries user content
- what an accepted call does to an active recording

`session-manager` owns the session timeout this signal feeds, and `session-replay-ingestion-controls` lists an accepted mark among the reasons a held recording epoch is released.

## Applicability

`client` — client SDKs whose sessions and recordings end on an inactivity timeout measured from platform input. The capability is optional: an SDK that exposes no such API is not in violation. Server SDKs are exempt. Implemented today in posthog-js (browser).

## Public signature(s)

### Canonical client signature

```ts
markUserActivity(reason?: string): void
```

## Behavior

1. **Guard the call.** Ignore it unless the SDK is initialized, capturing is on, the surface is visible, the SDK has a session to extend, and at least a second has passed since the last accepted call.
2. **Refresh the session first.** Touch the session's last-activity state before anything else, so a call after the inactivity timeout rotates the session and the rest of the call applies to the new one.
3. **Mark an active recording.** When replay is recording, add a `$user_activity` marker that the recorder treats as a genuine interaction.
4. **Return.** The call enqueues no analytics event of its own and does not throw.

## State & lifecycle

### State read

- SDK initialization and capture state
- surface visibility
- session manager state and the time of the last accepted mark
- replay-active state

### State written

- the session's last-activity time, and the session id when the call rotates it
- the time of the last accepted mark
- the recording's idle state and its interaction hold, through the marker

## Error handling

- The call does not throw into host application code.
- A `reason` the SDK cannot accept is dropped; the mark itself still applies.
- With replay unavailable or not recording, the call still counts for the session.

## Interactions

- **`session-manager`** — the mark is an activity signal like a captured event; the inactivity timeout and maximum session length rules are unchanged.
- **`session-replay-ingestion-controls`** — an accepted mark releases a held recording epoch, and an ignored one does not.
- **`opt-in` / consent** — a mark made while capturing is off does nothing.

## Requirements

### Requirement: Public API to report activity the SDK cannot observe

A client SDK MAY expose a public method that lets the host application report that the visitor is active, for engagement the SDK cannot observe through platform input. The API is optional, but an SDK that offers it SHALL follow this canonical signature, adapting naming and types to platform idioms:

```ts
markUserActivity(reason?: string): void
```

Where an SDK exposes it, a call that passes the guards below SHALL count as confirmed user activity for the current session, exactly as a captured interaction does: the SDK SHALL refresh the session's last-activity state before it does anything else with the call, so a call that arrives after the idle timeout rotates the session and the rest of the call applies to the new session.

The method SHALL return without a value, SHALL NOT throw into host application code, and SHALL NOT, by itself, enqueue an analytics event. Reporting activity is not the same as capturing an interaction: it tells the SDK the visitor is still there, it does not claim a click, a key press, a scroll or a touch happened, so it SHALL NOT appear in autocapture, heatmap or rage-click data.

This requirement applies to client SDKs whose sessions and recordings end on an inactivity timeout measured from platform input. Server SDKs and SDKs without an activity-driven session timeout are exempt.

#### Scenario: An activity mark keeps a silent session alive
- **GIVEN** a client SDK with session replay enabled and a visible page
- **AND** the session has had no platform input since it started
- **WHEN** the application marks user activity repeatedly, at a gap shorter than the session's inactivity timeout
- **THEN** the session id should not rotate
- **AND** no autocapture, heatmap or rage-click data should be produced by the marks

#### Scenario: An activity mark after the idle timeout starts the new session
- **GIVEN** a client SDK with session replay enabled and a visible page
- **AND** the session's inactivity timeout has elapsed since the last activity
- **WHEN** the application marks user activity
- **THEN** the session id should rotate to a new session
- **AND** the mark should count as confirmed user activity for the new session

### Requirement: Activity marks only count on a visible, capturing session

An SDK that exposes the activity mark SHALL ignore a call, changing no session or replay state, when any of the following holds:

- the SDK is not initialized, or capturing is disabled — including while the person is opted out
- the page, screen or app is not currently visible to the visitor, for example a background browser tab or a prerender
- the SDK is running without any persisted identity (cookieless-style modes), where there is no session state to extend
- the call arrives less than one second after the last call the SDK acted on

A hidden surface SHALL be checked before the session is touched, not after: a background tab that keeps reporting activity must not rotate its session, wake a recording, or ship replay data nobody watched. The throttle exists because any script on the page can call the method in a loop, and every accepted call writes to session and recording state.

#### Scenario: A mark on a hidden page changes nothing
- **GIVEN** a client SDK with session replay enabled
- **AND** the page is not visible
- **WHEN** the application marks user activity
- **THEN** the session's last-activity state should not change
- **AND** the session id should not rotate
- **AND** no replay data should be emitted

#### Scenario: A mark while opted out changes nothing
- **GIVEN** a client SDK on a visible page
- **AND** the person is opted out of capturing
- **WHEN** the application marks user activity
- **THEN** the session's last-activity state should not change
- **AND** no replay data should be emitted

#### Scenario: Marks closer together than one second are ignored
- **GIVEN** a client SDK with session replay enabled and a visible page
- **WHEN** the application marks user activity twice, 100 milliseconds apart
- **THEN** only the first mark should be acted on

### Requirement: An activity reason is a short label, never user content

The optional `reason` argument SHALL be treated as a fixed label that identifies the kind of engagement, such as `voice_turn`. Replay masking SHALL NOT be applied to it, so the SDK SHALL accept only a short label shape — at most 64 characters of letters, digits, `_`, `.` or `-` — and SHALL drop any other value, keeping the mark itself. The SDK SHALL document that callers pass a constant label and never what the visitor said, their name, or any other personal data.

#### Scenario: A label-shaped reason is kept
- **GIVEN** a client SDK with session replay recording on a visible page
- **WHEN** the application marks user activity with reason "voice_turn"
- **THEN** the replay marker should carry reason "voice_turn"

#### Scenario: A reason that is not label-shaped is dropped
- **GIVEN** a client SDK with session replay recording on a visible page
- **WHEN** the application marks user activity with a reason that is a sentence of free text
- **THEN** the replay marker should carry no reason
- **AND** the mark should still count as user activity

### Requirement: An accepted mark reaches an active recording

When session replay is recording for the current session, an accepted activity mark SHALL be added to the recording as a replay-level marker that the recorder treats as a genuine interaction, so the recording's idle handling and its interaction hold respond to it the way they respond to a click. The marker SHALL be tagged `$user_activity`, so ingestion can count the marked stretch as active time rather than idle. A marker the recorder did not receive from its own SDK instance — for example one relayed from a recorded iframe or added by another instance on the page — SHALL NOT count.

Where replay is not recording, the mark still counts for the session and SHALL NOT start a recording that the SDK's own replay gating has not already allowed.

#### Scenario: A mark wakes an idle recording
- **GIVEN** session replay is recording and the recorder has gone idle with no platform input
- **AND** the page is visible
- **WHEN** the application marks user activity
- **THEN** the recorder should leave the idle state
- **AND** a fresh full snapshot should be taken so playback continues across the idle gap
- **AND** a `$user_activity` marker should be added to the recording

#### Scenario: A mark does not start a recording replay gating has refused
- **GIVEN** session replay is enabled locally but the remote config reports session recording as disabled
- **AND** the page is visible
- **WHEN** the application marks user activity
- **THEN** session recording should remain inactive
- **AND** no replay data should be emitted
