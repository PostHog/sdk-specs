## ADDED Requirements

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
