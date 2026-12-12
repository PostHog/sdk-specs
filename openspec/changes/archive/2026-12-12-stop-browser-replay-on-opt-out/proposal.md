## Why

The `opt-in` spec records what a consent change does to session replay for the mobile client SDKs
only, and says twice that the browser is excluded: "Browser consent APIs ... The replay restart
requirements below do not apply to it." Nothing says what the browser does. Until now the answer was
"nothing much": `opt_out_capturing()` left the recorder running and buffering, and consent was
checked only when snapshots were sent, so snapshots recorded while opted out shipped after a later
opt-in.

[PostHog/posthog-js#6105](https://github.com/PostHog/posthog-js/pull/6105) changed that. The browser
SDK now stops replay at opt-out, drops recorder events before they are buffered or compressed while
opted out, keeps pre-opt-out data deliverable, and starts a fresh recording with its own full
snapshot on opt-in. It also stores the time of the last opt-out next to the consent value, under the
same key with `_out_at` appended, so a recorder sees an opt-out that another tab already reversed.

The behavior is contractual — it decides which frames can ever reach PostHog after a visitor
withdraws consent — and the spec currently documents the opposite of it by omission.

## What Changes

- A new `opt-in` requirement, **Browser opt-out stops session replay and opt-in records afresh**:
  - Hand the recorder's already-sendable data to capture and stop it *before* the consent value
    changes; a failure there is logged and does not block the opt-out.
  - Keep data held for the first interaction with the stopped recorder, for a later recording in the
    same session to adopt; do not park it for the next page, where masking could differ. Data that
    any stop discards (trigger hold, minimum duration) is still discarded.
  - Drop recorder events while opted out before the buffer and the compression queue, and do not
    queue recorder work for retry; hold a buffer filled before the opt-out rather than hand it to
    capture, which would drop it.
  - Re-run the normal start checks when consent returns (`opt_in_capturing()`, or a
    `clear_opt_in_out_capturing()` / `reset()` that allows capture) and resume only from a full
    snapshot. An explicit `stopSessionRecording()` still wins.
  - Treat a consent change made in another browsing context as an interruption, including an
    opt-out already reversed by an opt-in; the browser does it by comparing the stored opt-out time
    for change, never for ordering.
- Five scenarios: opt-out stops and keeps what was sendable; nothing recorded while opted out is
  sent; opt-in resumes from a full snapshot; an explicit stop survives the cycle; clearing consent
  restarts recording when capture is allowed.
- The browser stays out of the two mobile restart requirements: it does not rotate the session on
  opt-in, and cookieless `on_reject` keeps its own behavior.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `opt-in`: adds the **Browser opt-out stops session replay and opt-in records afresh** requirement
  and narrows the "Browser consent APIs" interaction note that said the replay requirements do not
  apply to the browser at all.

## Impact

Descriptive for posthog-js with #6105, and for Flutter on web, which leaves replay to posthog-js. No
mobile SDK is affected: the two existing restart requirements stay mobile-only, and the browser still
does not rotate the session on opt-in. Replay volume moves only for visitors who opt out and back in:
recordings no longer carry the opted-out period, and each consent cycle starts a new recording.

Known gaps, carried from the implementation rather than specified away: when another tab runs an SDK
version that does not store the opt-out time, or the system clock is set back to before the current
recording started, an opt-out and opt-in between two reads can go unnoticed.

- **Acceptance adapters**: no scenarios were added to `acceptance/`. The steps these need (observe
  that a snapshot is a full snapshot, drive a page change while opted out, release an interaction
  hold) have no harness binding yet, so the scenarios are spec-level only.
