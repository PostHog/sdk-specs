# Proposal

## Why

Today `openspec/specs/opt-in/spec.md` states that events accepted while opted in stay deliverable after `optOut()`, including queued batches and pending retries. Customers testing strict GDPR/ePrivacy consent withdrawal report that failed analytics requests continue retrying after `opt_out_capturing()` / `optOut()`, with no way to stop new transmissions once consent is revoked. Meanwhile, shipped SDKs have already diverged: `posthog-js` cancels session replay retries (`clearReplayRetries()`), passive console logs, heatmaps, dead clicks, and exception buffers on opt-out while leaving analytics batches and retries running, and `posthog-unity` already clears its event and replay queues on `OptOut()`.

Establishing a single canonical contract where `optOut()` discards pending queues and cancels pending/future retries aligns all client SDKs on consistent consent-withdrawal semantics without expanding public API signatures.

## What Changes

- **BREAKING** (`opt-in`): `optOut()` / `opt_out_capturing()` on client SDKs SHALL discard pending queued events and cancel pending retries (including durable disk-backed queues on mobile/desktop SDKs) by default, rather than continuing to deliver them after opt-out.
- **In-flight boundary** (`opt-in`): Already in-flight transport requests are accepted as unrecallable, but their late failure callbacks SHALL NOT enqueue retries or retain the batch for later delivery, including when the user opts back in before the failure arrives. Multi-batch drain loops SHALL stop before dispatching subsequent batches once opted out.
- **Deduplication hygiene** (`opt-in`, `feature-flag-called-tracker`, `experiment-exposure`): Whenever opt-out takes effect (excluding browser cookieless no-ops or already-cookieless calls), client SDKs SHALL reset optimistic client-side deduplication markers whose corresponding events may be unsent or unacknowledged (such as `$feature_flag_called` and `$experiment_exposure` trackers, cached person-property hashes, and initial `$set_once` sent markers) so a subsequent `optIn()` does not silently suppress future events.
- **Browser `cookieless_mode: 'on_reject'`** (`opt-in`): Preserved. Transitioning from opted-in (non-cookieless) to rejected discards pending non-cookieless queues before switching to cookieless capture; calling `opt_out_capturing()` while already cookieless preserves queued cookieless events; `cookieless_mode: 'always'` remains a no-op.
- **Deferred OS crash reports** (`opt-in`): Unchanged — OS-recorded fatal crash reports reconstructed on a later launch remain governed by `"Deferred crash reports honour consent at crash time"` (they already send no network requests while opted out).
- **Spec reconciliation** (`session-replay-network-timing`, `flush`, `retry-queue`, `consent-gating`, `logs`, `traces`, `set-person-properties`): Reconcile delivery rules, interaction notes, and durable-queue removal rules across `session-replay-network-timing/spec.md`, `flush/spec.md`, `retry-queue/spec.md`, `consent-gating/spec.md`, `logs/spec.md`, `traces/spec.md`, and `set-person-properties/spec.md` with the updated `opt-in` contract, and update/add matching acceptance scenarios in `acceptance/public/opt-in.feature`, `acceptance/private/session-replay-network-timing.feature`, `acceptance/private/feature-flag-called-tracker.feature`, and `acceptance/private/experiment-exposure.feature`.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `opt-in`: Change `optOut` behavior to discard pending queues and cancel retries by default, add the normative requirements for queue/retry discard, in-flight failure suppression, optimistic deduplication reset, and browser `cookieless_mode: 'on_reject'`, and keep deferred OS crash reports separate.
- `retry-queue`: Reconcile `optOut()` as an explicit documented lifecycle operation that clears durable queues and cancels pending retries.
- `feature-flag-called-tracker`: Add requirement and lifecycle reset boundary for clearing the tracker whenever opt-out takes effect on client SDKs.
- `experiment-exposure`: Add opt-out (`opt-in`) to the exposure dedupe namespace clear boundaries alongside identity reset and shutdown, with an opt-out dedupe-clear scenario.
- `session-replay-network-timing`: Reconcile `Delivery and session` so `optOut()` discards already-captured queued `$snapshot` events (while `reset()` and `close()` continue delivering already-captured snapshots).

*(Narrative interaction notes in `flush`, `consent-gating`, `logs`, `traces`, and `set-person-properties` are also reconciled alongside these normative deltas; see `design.md`.)*

## Impact

- **Canonical specification correction:** Reverses the earlier non-discarding note in `openspec/specs/opt-in/spec.md` (`Behavior -> optOut` step 5). Callers that want a final pre-opt-out event delivered must flush (or use `{ send_instantly: true }` in `posthog-js`) before calling `optOut()`.
- **Client SDKs requiring follow-up implementation:**
  - `posthog-js` (`packages/browser` & `packages/browser-common`): add `RequestQueue.discard()`, generalize `RetryQueue` discard/generation guard, stop flushing buffered replay snapshots during `opt_out_capturing()`, clear explicit `PostHogLogs` queue on opt-out, reset `_cachedPersonProperties`, `_personProcessingSetOncePropertiesSent`, and `$flag_call_reported`, guard cross-tab flush/unload, and preserve `cookieless_mode: 'on_reject'`.
  - `posthog-flutter` (desktop pure-Dart core, e.g. `#821`): align with queue/retry discard, add generation guard + worker race fixes, and reset `_cachedPersonProperties` / `_flagCallReported`.
  - `posthog-ios`, `posthog-android`, `posthog-js` (`packages/core` / `packages/react-native`), `posthog-kmp`, `posthog-godot`, `posthog-unreal`, `posthog-roblox`: clear durable/in-memory queues and retry state on `optOut()`, prevent late in-flight requeue, and clear optimistic dedupe state (`posthog-unity` already clears `_eventQueue` and replay on `OptOut()`).
- **Documentation (`posthog.com`):** Update `contents/docs/privacy/data-collection.mdx` once SDK changes roll out.
- **Acceptance tests:** Adds legacy-tagged (`@client`) acceptance scenarios to `acceptance/public/opt-in.feature` (not opted into `@sdk:client` until harness bindings and real SDK adapters are verified end to end).
