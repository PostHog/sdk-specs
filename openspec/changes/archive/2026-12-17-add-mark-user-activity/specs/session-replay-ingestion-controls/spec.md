## MODIFIED Requirements

### Requirement: Interaction hold for unconfirmed-activity recording epochs

When a new recording epoch begins — whether from a session id rotating because of an inactivity/idle timeout, or from a fresh (non-rotation) session start — without confirmed user activity for that epoch, the SDK SHALL withhold emitting the epoch's buffered replay data until the earliest of: the first genuine user interaction is captured, an activity mark the host application reports through the `mark-user-activity` API and the SDK accepts, an event/URL trigger independently activates recording, or an explicit recording override (for example a `startSessionRecording(...)`-style call, which is explicit intent to record) is invoked. Buffered data held under this rule that is never released SHALL NOT be emitted. A clean page/app unload SHALL release and ship a held fresh-start epoch's buffered data, preserving pre-hold behavior for passive visits (e.g. reading, watching); a held rotation-born epoch's data SHALL NOT be released on unload and is discarded instead — an idle tab that rotates and is never interacted with again must not ship a recording.

An accepted activity mark counts because the SDK accepts it only on a visible surface, while capturing is on, and at most once a second (`mark-user-activity`, "Activity marks only count on a visible, capturing session"): a human is present, which is what the hold waits for. A mark the SDK ignores under those guards SHALL NOT release the hold, and a hidden surface SHALL NOT be woken by one — the application cannot release a hold on a background tab by reporting activity there.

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

#### Scenario: An accepted activity mark releases a held epoch
- **GIVEN** session replay is enabled
- **AND** a recording epoch is held with no confirmed user activity
- **AND** the page is visible and capturing is on
- **WHEN** the application marks user activity
- **THEN** the withheld replay data should be released and recording should be active

#### Scenario: An activity mark on a hidden page does not release a held epoch
- **GIVEN** session replay is enabled
- **AND** a recording epoch is held with no confirmed user activity
- **AND** the page is not visible
- **WHEN** the application marks user activity
- **THEN** the held replay data should remain withheld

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
