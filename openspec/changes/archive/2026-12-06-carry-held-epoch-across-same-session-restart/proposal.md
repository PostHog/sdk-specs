## Why

"Interaction hold for unconfirmed-activity recording epochs" in `session-replay-ingestion-controls`
says what a held epoch does while recording continues, but nothing about an explicit
`stopSessionRecording()` while the hold is on. A hold suppresses the final flush of a stop, so an
SDK that clears the buffer there loses everything captured before the stop, and the next
`startSessionRecording()` holds again from an empty buffer. An app that stops and restarts
recording inside one session (an auth refetch, a feature flag flip) then ships a recording that
begins at the last restart, or ships none at all.

posthog-js now keeps the held data across such a restart, under conditions the spec does not
state. Source: posthog-js
[#6049](https://github.com/PostHog/posthog-js/pull/6049) (`41c7a37c0`),
`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts`
(`_clearOrCarryHeldBuffer`, `_adoptHeldBufferCarriedAcrossStop`, `_canReuseHeldData`,
`discardHeldDataOnStop`) and `packages/browser/src/extensions/replay/session-recording.ts`.

## What Changes

- `session-replay-ingestion-controls`: add a requirement stating that an explicit stop keeps a held
  epoch's buffered data, the conditions under which the next start adopts it, the hold state that
  carries with it, and the cases that still discard it.
- `stop-session-recording`: record in the lifecycle narrative that a stop does not discard a held
  epoch's data, pointing at the new requirement. No requirement changes in that spec.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-ingestion-controls`: one added requirement.
- `stop-session-recording`: narrative alignment only.

## Impact

Not a breaking change for ingestion: adopted data stays held and ships only when the hold releases,
so no recording without confirmed activity, an independent trigger, or an explicit override becomes
billable that would not have before. The other emission gates (sampling, group eligibility, the
effective minimum duration, the URL blocklist) still apply to the restarted epoch.

- **posthog-js (web)**: conforms as of `41c7a37c0`.
- Mobile client SDKs stay stopped before activation rather than buffering, so they hold no epoch
  across a stop and the requirement is vacuous for them. The interaction hold already scopes itself
  to SDKs whose sessions can start or rotate without a confirmed-interaction signal.
