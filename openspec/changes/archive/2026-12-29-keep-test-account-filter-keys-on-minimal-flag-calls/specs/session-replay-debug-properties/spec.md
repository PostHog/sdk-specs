## MODIFIED Requirements

### Requirement: Attach debug properties to every captured event except `$snapshot`

The replay debug properties SHALL come in two tiers. The *required keys* are the ones the recording
buttons and the replay capture diagnostics read from individual events:

- on every platform: `$recording_status`, `$sdk_debug_replay_event_trigger_status`,
  `$sdk_debug_replay_linked_flag_trigger_status`, and `$sdk_debug_replay_internal_buffer_length`;
- on the browser only, additionally: `$sdk_debug_recording_script_not_loaded`,
  `$sdk_debug_replay_url_trigger_status`, `$sdk_debug_replay_rrweb_error`, and
  `$sdk_debug_replay_flushed_size`.

Every other replay debug key belongs to the *optional replay debug bundle*, which is gated and
throttled by the two requirements that follow; the queue-depth key belongs to neither tier and has
its own requirement.

The SDK SHALL attach each required key that is available to every captured event **except**
`$snapshot`: custom events, `$feature_flag_called`, `$$heatmap`, and eligible SDK events inside a
throttle window all carry them. A required key is *available* when the SDK's current replay state
produces a value for it: a mobile SDK without a replay integration produces only `$recording_status: disabled` (see "Attach the disabled shape when replay is not configured"),
posthog-js without the session-recording extension produces none, and an SDK whose replay is
intentionally off produces only `$recording_status: disabled` (see "Attach only the disabled shape while replay is intentionally off").
While replay is intentionally off, no required key other than `$recording_status` is attached:
the trigger statuses, `$sdk_debug_replay_internal_buffer_length`, and the browser-only required
keys are all withheld. `$snapshot` events (the
replay payload itself) SHALL carry neither the required keys, the optional bundle, nor the
queue-depth key — they are already replay data, not a report about replay. The only replay debug
keys a `$snapshot` event MAY carry are the browser's four drop counters (see "`$snapshot` events
MAY carry the browser's replay drop counters"). When the outgoing event is the minimal
`$feature_flag_called` envelope (the allowlisted properties sent when the call is gated and the
flag has no experiment), the SDK SHALL strip `$recording_status` and every `$sdk_debug_*` key
along with everything else not on that allowlist, except a key that the team's keep list names (see
`feature-flag-called-tracker`, "Per-team keep list for minimal flag-called events"); the full `$feature_flag_called` envelope carries
the required keys like any other event.

Reference: posthog-js `origin/main` `928990ded` (posthog-js#5144) — `REQUIRED_REPLAY_PROPERTIES`
(`packages/browser/src/posthog-core.ts:190-200`); `calculateEventProperties` copies a key when
it is required or the optional bundle is allowed (`:2166-2175`), after the `$snapshot` early
return (`:2133`); `$snapshot` is also listed in `EVENTS_WITHOUT_REPLAY_DEBUG_PROPERTIES` (`:201`).
The off-state exception is posthog-js at `origin/main` `16e3f63b9`: the required list is
`packages/browser/src/posthog-core.ts:193-202` and the merge `:2304-2313`; with no lazy recorder,
`sdkDebugProperties` supplies only `{ $recording_status }` next to the session-persisted keys
(`packages/browser/src/extensions/replay/session-recording.ts:487-499`). posthog-js does not yet
meet the exception after a mid-session stop or remote-off (tracked in compliance n36). The minimal envelope is rebuilt from an explicit allowlist by `minimizeFlagCalledEventProperties`
(`packages/core/src/featureFlagUtils.ts:263`, applied at `posthog-core.ts:1909-1911`).
Mobile SDKs port the required-key split from this requirement; posthog-js is its only reference.
Two behaviors it keeps are already in posthog-ios `origin/main` `88f4b6b56`: `$snapshot` is built with
`appendSharedProps: !isSnapshotEvent` (`PostHog/PostHogSDK.swift:1552`), so it never reaches the
debug-key block (`:666`, `:695-714`), and the minimal envelope is filtered to its allowlist
(`:1561-1562`, applied at `:2612-2617`).

Covering test: posthog-js `packages/browser/src/__tests__/posthog-core-also.test.ts:102` (the
eight required keys on `custom_event`, `$feature_flag_called`, `$$heatmap`, and on in-window
`$exception`, `$identify`, `$set`, `$pageview`, `$autocapture`; `$snapshot` carries none) and
`:806` ("returns calculated properties" — a custom event carries `$recording_status: 'disabled'`; at `16e3f63b9` the test is `:835-850` and also shows no other replay key while the recorder is not started);
`packages/browser/src/__tests__/__snapshots__/featureflags.test.ts.snap:72` (minimal envelope,
no debug keys) and `:103` (full envelope, `$recording_status: "disabled"` at `:145`).
posthog-ios `PostHogTests/PostHogSDKTest.swift:407` ("excludes $recording_status and $sdk_debug_*
properties from $snapshot events"), `:695` ("sends minimal feature flag event when gated and flag
has no experiment": no debug key, `:732-733`) and `:783` ("sends full feature flag event when gated
but flag has an experiment": `$recording_status` present, `:800`) at `88f4b6b56`. Planned (mobile): a
custom event and an in-window eligible event from an installed replay integration carry exactly
the four required keys.

#### Scenario: Custom event carries debug properties
- **GIVEN** the SDK is initialized
- **WHEN** a custom event is captured
- **THEN** the captured event's properties include `$recording_status`

#### Scenario: Required keys come from an installed replay integration (mobile)
- **GIVEN** a mobile SDK with its replay integration installed, replay not intentionally off, and
  buffering one snapshot
- **WHEN** a custom event is captured
- **THEN** the event's properties include `$recording_status`,
  `$sdk_debug_replay_event_trigger_status`, `$sdk_debug_replay_linked_flag_trigger_status`, and
  `$sdk_debug_replay_internal_buffer_length`

#### Scenario: Snapshot event carries none of the debug properties when nothing was dropped
- **GIVEN** the SDK is initialized with session replay active
- **AND** no replay drop counter is above zero (always the case on mobile)
- **WHEN** a `$snapshot` event is captured
- **THEN** the captured event's properties include neither `$recording_status` nor any
  `$sdk_debug_*` key

#### Scenario: Minimal feature-flag-called event strips debug properties
- **GIVEN** the SDK is initialized
- **AND** minimal `$feature_flag_called` events are configured with no keep list
- **WHEN** a gated feature flag call with no experiment is captured
- **THEN** the captured event's properties include neither `$recording_status` nor any
  `$sdk_debug_*` key

#### Scenario: Minimal feature-flag-called event keeps a listed debug property
- **GIVEN** the SDK is initialized
- **AND** the SDK attaches `$recording_status` to the events it captures
- **AND** minimal `$feature_flag_called` events are configured with the keep list `["$recording_status"]`
- **WHEN** a gated feature flag call with no experiment is captured
- **THEN** the captured event's properties include `$recording_status`
- **AND** they include no `$sdk_debug_*` key

#### Scenario: Full feature-flag-called event carries debug properties
- **GIVEN** the SDK is initialized
- **AND** minimal `$feature_flag_called` events are not configured
- **WHEN** a feature flag call is captured
- **THEN** the captured event's properties include `$recording_status`

#### Scenario: Required keys other than the status are withheld while replay is intentionally off
- **GIVEN** replay is intentionally off
- **WHEN** a custom event is captured
- **THEN** the captured event's properties include `$recording_status: disabled`
- **AND** they include none of the trigger status keys and no
  `$sdk_debug_replay_internal_buffer_length`

### Requirement: The queue-depth key is attached only while the send queue is backed up

`$sdk_debug_retry_queue_size` (posthog-js) / `$sdk_debug_pending_queue_size` (mobile) SHALL be
attached only while it shows that delivery is behind. The key reports a backlog; a value that says
the queue is healthy adds bytes to every event and tells nobody anything.

The SDK SHALL NOT attach the queue-depth key when the queue's depth is `0`. On the browser the
retry queue only holds requests that failed and are backing off, so any depth above `0` is a
backlog, and posthog-js SHALL attach `$sdk_debug_retry_queue_size` whenever the retry queue is not
empty. On mobile the single pending queue also holds events waiting for an ordinary flush, so a
depth below the SDK's flush threshold is normal batching. The *flush threshold* is the queue depth
at which the SDK starts a flush: the configured `flushAt`, or the lower value an SDK that reduces
`flushAt` after a `413` response is currently using. A mobile SDK SHOULD attach
`$sdk_debug_pending_queue_size` when the depth is at or above its current flush threshold (a flush
is due and has not happened: offline, failing, backing off, or suspended), and MAY omit it below
that threshold. Every first-party mobile SDK, including wrappers that build their own events (React
Native, Flutter desktop), omits it below its current flush threshold.

When the key is attached, it SHALL be attached the same way on every captured event except
`$snapshot` and a minimal `$feature_flag_called` envelope whose keep list does not name the key,
whether or not the event is eligible,
whether or not a window is open, and whether or not session replay is configured or
intentionally off. The depth is read when the event's properties are built. It is a
point-in-time value and SHALL be stripped from the mobile crash-context snapshot like the other
point-in-time keys. The key-name divergence (retry-only backlog on the browser vs. combined pending
depth on mobile) is unchanged and specified in the keys requirement.

The queue-depth key is SDK-owned. While the queue is not backed up, the SDK SHALL remove a
registered or caller-supplied value of the same name instead of sending it, so a value the app set
cannot make a healthy queue look backed up. While the queue is backed up, the SDK-computed depth
replaces such a value, as every SDK does today. This is an exception to the caller-wins rule in
"Session, queue, hold-reason, trigger, and mode keys" for this one key.

A missing key therefore means the queue was not backed up when the event was built (or, for an
event from an SDK version that predates this rule, that the value was not reported). Consumers use
`$lib` and `$lib_version` to tell the two apart.

Reference: posthog-js `origin/main` `928990ded` sets `$sdk_debug_retry_queue_size` outside the
`this.sessionRecording` block (`packages/browser/src/posthog-core.ts:2176`), from the retry queue's
length; the retry queue holds only requests that failed and are retrying
(`packages/browser/src/retry-queue.ts`). The minimal envelope is rebuilt from an allowlist
(`:1909-1911`, `packages/core/src/featureFlagUtils.ts:263`). posthog-ios `origin/main` `88f4b6b56`
sets `$sdk_debug_pending_queue_size` from the queue's depth (`PostHog/PostHogSDK.swift:638-640`) in
the shared-properties build (`:714`) and lists it in `pointInTimeDebugKeys` (`:3251-3255`), which
`notifyContextDidChange` strips (`:3277-3279`). At those commits every SDK attaches the key on
every non-`$snapshot` event, including at depth `0`; this requirement replaces that rule.

Covering test: posthog-js `packages/browser/src/__tests__/__snapshots__/featureflags.test.ts.snap:103`
(the full `$feature_flag_called` envelope) and posthog-ios `PostHogTests/PostHogSDKTest.swift:695`
(the minimal envelope carries no `$sdk_debug_*` key) and
`PostHogTests/PostHogSessionReplayRemoteConfigBufferTest.swift:580` ("crash context re-snapshots on
recording transitions and omits point-in-time counters") at `88f4b6b56`. The existing tests that
expect the key at depth `0` (posthog-js `posthog-core-also.test.ts:806`, posthog-ios
`PostHogSDKTest.swift:474`) encode the replaced rule. Planned (every SDK): an empty queue attaches no
key; a backed-up queue attaches it on a custom event and on an eligible event inside the window.

#### Scenario: An empty queue attaches no queue-depth key
- **GIVEN** the SDK is initialized
- **AND** its queue is empty (posthog-js: no request waiting to be retried; mobile: no pending event)
- **WHEN** a custom event is captured
- **THEN** the event's properties include neither `$sdk_debug_retry_queue_size` nor
  `$sdk_debug_pending_queue_size`

#### Scenario: A non-empty retry queue attaches the key (browser)
- **GIVEN** posthog-js has at least one request waiting in its retry queue
- **WHEN** a custom event is captured
- **THEN** the event's properties include `$sdk_debug_retry_queue_size` with the retry queue's length

#### Scenario: A queue at or above `flushAt` attaches the key (mobile)
- **GIVEN** a mobile SDK whose pending queue holds at least `flushAt` events, because a flush is
  failing, backing off, or has not run
- **WHEN** a custom event is captured
- **THEN** the event's properties SHOULD include `$sdk_debug_pending_queue_size` with the queue's depth
- **AND** they do not include `$sdk_debug_retry_queue_size`

#### Scenario: A registered or caller value does not reach a healthy event
- **GIVEN** the app registered `$sdk_debug_pending_queue_size` (or `$sdk_debug_retry_queue_size` on
  the browser) as a super property
- **AND** the queue is not backed up
- **WHEN** a custom event is captured with the same key as a caller-supplied property
- **THEN** the event's properties do not include that key

#### Scenario: A backed-up queue attaches the key on an eligible event inside the window
- **GIVEN** the queue is backed up, so the SDK attaches the queue-depth key
- **AND** an eligible SDK event carrying the optional bundle was accepted less than 30 seconds
  ago
- **WHEN** another eligible SDK event is captured
- **THEN** the event's properties include the queue-depth key
- **AND** they do not include `$sdk_debug_session_start`

### Requirement: `$recording_status` value set, with a mobile subset

`$recording_status` SHALL take one of the browser value set's members —
`disabled`, `sampled`, `active`, `buffering`, `paused`, `lazy_loading`, `awaiting_config`,
`missing_config`, `rrweb_error` — and every platform's emitted values SHALL be a subset of that
set. Audited mobile SDKs (`posthog-ios`, `posthog-android`) emit only three:

- `disabled` — no replay integration/handler is installed, or replay is not enabled on it.
- `buffering` — the integration is installed and enabled but is holding: awaiting its first
  remote config, or below the configured minimum session duration. Both holds report
  `buffering`; they are disambiguated only by `$sdk_debug_replay_flush_hold_reason` (see the
  keys requirement), not by a distinct status value.
- `active` — otherwise.

`sampled` folds into `disabled` on mobile (mobile has no independent sample-rate gate
distinct from remote-config enablement); `paused`, `lazy_loading`, `awaiting_config`,
`missing_config`, and `rrweb_error` have no mobile analog and MUST NOT be emitted by mobile
SDKs.

`$recording_status` is a required key, so the value is observable on every non-`$snapshot` event
except a minimal `$feature_flag_called` envelope whose keep list does not name the key, and, on
mobile, on the crash-context snapshot.

Reference: the full value set is `sessionRecordingStatuses`
(`packages/browser/src/extensions/replay/external/triggerMatching.ts:85-96` at posthog-js
`origin/main` `928990ded`); the mobile three-value mapping is
`PostHog/Replay/PostHogReplayIntegration.swift:1918-1920` at posthog-ios `origin/main` `88f4b6b56`.

Covering test: no covering test in posthog-js for the mobile subset (mobile has no browser
analog to test). posthog-ios `PostHogTests/PostHogSessionReplayRemoteConfigBufferTest.swift:486` ("holding for
remote config or minimum duration reports buffering with a hold reason, then active once
resolved") at `88f4b6b56`; Android's equivalent (`PostHogReplayIntegrationTest.kt` "buffering to
active") is not yet in the repo.

#### Scenario: Replay not configured reports disabled
- **GIVEN** a mobile SDK is initialized without session replay configured
- **WHEN** any event other than `$snapshot` is captured
- **THEN** the event's `$recording_status` is `disabled`

#### Scenario: Holding for remote config or minimum duration reports buffering
- **GIVEN** the replay integration is installed and enabled
- **AND** it is awaiting its first remote config, or the session has not yet passed the
  minimum duration
- **WHEN** any event other than `$snapshot` is captured
- **THEN** the event's `$recording_status` is `buffering`

#### Scenario: Neither holding nor disabled reports active
- **GIVEN** the replay integration is installed, enabled, has received remote config, and the
  session has passed the minimum duration
- **WHEN** any event other than `$snapshot` is captured
- **THEN** the event's `$recording_status` is `active`

### Requirement: Attach the disabled shape when replay is not configured

A mobile SDK SHALL attach `$recording_status: disabled` to every captured event except
`$snapshot` and a minimal `$feature_flag_called` envelope whose keep list does not name the key,
even when session replay is not configured at all (no replay integration installed, or the platform module that provides it is
absent) — an event captured under these conditions is exactly the case the OOM investigation
that motivated this spec needed to distinguish from an active or buffering replay. In that state
`$recording_status` is the only replay key the SDK attaches: the trigger statuses and
`$sdk_debug_replay_internal_buffer_length` come from the integration and are absent, and so are
`$sdk_debug_replay_capture_mode` and `$sdk_debug_session_start`. There is no fallback optional
bundle. An eligible SDK event carries the same single replay key as a custom event, plus the
queue-depth key while the queue is backed up. This is the not-configured case of "Attach only the
disabled shape while replay is intentionally off".

This is a deliberate mobile divergence from posthog-js. The browser attaches no replay debug key
when the session-recording extension is not instantiated — `calculateEventProperties` requires
`this.sessionRecording` before merging, so a browser build without session recording (or in
cookieless mode, where the extension is never created) carries no `$recording_status` at all.
When the extension exists but the lazy recorder has not loaded, the browser attaches
`{ $recording_status: <extension status> }` plus the session-persisted replay debug keys, each
tier filtered as usual, except while replay is intentionally off, when it attaches only
`$recording_status: disabled`.

Reference: posthog-js `origin/main` `16e3f63b9` — `if (this.sessionRecording)` guards the merge
(`packages/browser/src/posthog-core.ts:2304-2313`); the pre-load fallback is
`SessionRecording.sdkDebugProperties`
(`packages/browser/src/extensions/replay/session-recording.ts:487-499`, the
`{ $recording_status: this.status }` arm at `:497`, the session-persisted keys read first at
`:489-496`); the extension is created only when `ext.sessionRecording && !startInCookielessMode`
(`posthog-core.ts:1180` at `928990ded`; not re-read at `16e3f63b9`). posthog-ios `origin/main`
`88f4b6b56` — the no-integration fallback sets `$recording_status: disabled` and
`$sdk_debug_replay_capture_mode` on iOS and only `$recording_status: disabled` on other Apple
platforms (`PostHog/PostHogSDK.swift:703-713`); `$sdk_debug_session_start` comes from the session
manager (`:633-635`, merged at `:714`). This change removes both extra keys from that fallback.
The contract mobile SDKs port is the single-key fallback.

Covering test: posthog-js `packages/browser/src/__tests__/posthog-core-also.test.ts:835-850`
("returns calculated properties" — the extension is present but not started, so a custom event
carries `$recording_status: 'disabled'` and no other replay key); no posthog-js test asserts the
no-extension case. posthog-ios `PostHogTests/PostHogSDKTest.swift:474` ("reports disabled
recording status with no replay keys on non-iOS platforms") at `88f4b6b56`. Planned (mobile): with
no integration installed, a custom event and an eligible event the window allows both carry
`$recording_status: disabled` and no other replay key. Android's `PostHogTest.kt` "with no
handler" is not yet in the repo.

#### Scenario: No replay integration installed still reports disabled
- **GIVEN** a mobile SDK is initialized with no session replay integration installed
- **WHEN** a custom event is captured
- **THEN** the event's `$recording_status` is `disabled`
- **AND** the event's properties include neither `$sdk_debug_replay_capture_mode` nor
  `$sdk_debug_session_start`

#### Scenario: No replay integration installed adds nothing to an eligible event (mobile)
- **GIVEN** a mobile SDK is initialized with no session replay integration installed
- **AND** no accepted event in the last 30 seconds carried the optional bundle
- **WHEN** a `$screen` event is captured
- **THEN** the event's `$recording_status` is `disabled`
- **AND** the event's properties include neither `$sdk_debug_session_start` nor
  `$sdk_debug_replay_capture_mode`

#### Scenario: No session-recording extension attaches nothing (browser)
- **GIVEN** posthog-js is initialized without the session-recording extension (not bundled, or
  cookieless mode)
- **WHEN** a `$pageview` event is captured
- **THEN** the event's properties include neither `$recording_status` nor any
  `$sdk_debug_replay_*` key
