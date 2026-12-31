# Design

## Context

See `proposal.md` for motivation and impacted SDKs. Currently, `openspec/specs/opt-in/spec.md` allows events accepted while opted in to remain deliverable after `optOut()`, while `flush/spec.md` and `retry-queue/spec.md` contain looser notes and `posthog-js` already discards session replay retries (`_replayGeneration` / `clearReplayRetries()`), passive console logs, heatmaps, dead clicks, and exception buffers on opt-out. `posthog-unity` already clears `_eventQueue` and replay on `OptOut()`.

## Goals / Non-Goals

**Goals:**
- Define a single canonical client-SDK contract where `optOut()` / `opt_out_capturing()` discards unsent queued events and cancels pending retries by default.
- Specify an unambiguous boundary for in-flight transport requests and late failure callbacks across `optOut()` and `optOut()` → `optIn()` transitions.
- Require optimistic client-side deduplication markers to be reset whenever opt-out takes effect so post-`optIn()` events are not silently suppressed.
- Preserve browser `cookieless_mode: 'on_reject'` and `cookieless_mode: 'always'` semantics, as well as the existing crash-time consent contract for OS-held deferred crash reports.
- Reconcile cross-references across `session-replay-network-timing`, `flush`, `retry-queue`, `consent-gating`, `feature-flag-called-tracker`, `experiment-exposure`, `logs`, `traces`, and `set-person-properties`.

**Non-Goals:**
- Aborting already-dispatched OS/browser HTTP requests in flight (transport recall is unreliable across platforms and `sendBeacon` / native `URLSession`).
- Changing `/flags` evaluation or `identify()` local state behavior while opted out.
- Changing server-side SDKs (which do not expose a persistent per-user opt-out toggle).
- Modifying the crash-time consent contract for OS-held deferred crash reports (`opt-in/spec.md`, "Deferred crash reports honour consent at crash time").

## Decisions

### 1. Default discard on `optOut()` rather than an opt-in parameter
- **Decision:** Discard pending queues and cancel retries by default on `optOut()` / `opt_out_capturing()`.
- **Rationale:** Matches user and GDPR/ePrivacy consent-withdrawal expectations, eliminates browser replay-vs-analytics and cross-SDK (`posthog-unity` vs. mobile/browser) divergence, and avoids adding new method overloads or config options across 11 client SDKs.
- **Alternative considered:** Adding an opt-in flag such as `opt_out_capturing({ discard_pending: true })`. Rejected because it keeps the privacy footgun as the default and expands public API surfaces across Swift/Objective-C, Kotlin, Dart, TypeScript, C#, C++, GDScript, and Luau.

### 2. Monotonic discard/consent generation guard for in-flight requests
- **Decision:** In-flight requests may finish, but failure callbacks MUST check a monotonic generation counter (captured at dispatch and incremented on opt-out discard) rather than only checking the current boolean `isOptedOut()` state.
- **Rationale:** Checking only `isOptedOut()` fails when the caller executes `optOut()` followed by `optIn()` while a pre-opt-out request is still in flight; when the late HTTP 500 arrives, `isOptedOut()` is `false` again and the dropped pre-withdrawal event would be resurrected into the retry queue. This generalizes the `_replayGeneration` pattern already shipped in `posthog-js`.

### 3. Optimistic deduplication state hygiene
- **Decision:** Require clearing client-side deduplication markers written optimistically before confirmed delivery (`$feature_flag_called`, `$experiment_exposure`, cached person-property hashes, initial `$set_once` sent markers) whenever `optOut()` or `opt_out_capturing()` takes effect (excluding browser cookieless no-ops or already-cookieless calls). Delivery-confirmed markers (only persisted after HTTP 2xx) need not be cleared.
- **Rationale:** Prevents silent event loss after `optOut()` → `optIn()` when the original event carrying `$set`, `$set_once`, `$feature_flag_called`, or `$experiment_exposure` was discarded from a queue or abandoned as an in-flight failure before delivery.

### 4. Browser `cookieless_mode: 'on_reject'` boundary
- **Decision:** When transitioning from opted-in (non-cookieless) to rejected under `cookieless_mode: 'on_reject'`, discard pending *non-cookieless* queues and retries before switching to the cookieless sentinel identity, then continue cookieless capture. When `opt_out_capturing()` is called while already in cookieless mode, preserve already-queued cookieless events.
- **Rationale:** Prevents pre-withdrawal non-cookieless events (both identified and opted-in anonymous) from leaking after consent withdrawal without breaking ongoing cookieless measurement.

### 5. Deferred OS crash reports remain separate
- **Decision:** Keep `"Deferred crash reports honour consent at crash time"` unchanged.
- **Rationale:** OS-recorded fatal crashes are never sent while opted out (zero network requests leave the device while consent is denied), and forcibly acknowledging/erasing OS crash stores on `optOut()` is platform-constrained and irreversible.

## Risks / Trade-offs

- **Callers emitting a final event right before `optOut()`** → Callers that previously wrote `capture('opted_out'); optOut()` with batching enabled will now drop that event. Mitigation: downstream SDK releases should document the default behavior change prominently in release notes (with migration guidance per each SDK's release policy and the PostHog SDK guidelines) and in docs (`data-collection.mdx`), advising callers to call `flush()` or pass `{ send_instantly: true }` before `optOut()`.
- **Async worker races on durable disk queues** → Mobile/desktop SDKs with background flush or file-encoding workers must ensure a queued write or encode started before `optOut()` cannot land on disk or re-arm flush timers after `optOut()` clears storage. Mitigation: SDK implementations pair storage clear with generation guards and worker serialization.
- **Cross-tab browser opt-out** → Tab A opting out while Tab B holds queued batches/retries requires Tab B to check shared consent state (`is_capturing()` / `optedOutAt()`) on flush and unload so beacons/retries do not fire after another tab withdrew consent.

## Narrative Alignment

Alongside syncing the normative delta requirements above, apply these non-normative narrative reconciliations to canonical specs:

- **`openspec/specs/opt-in/spec.md`:**
  - Update **Behavior -> `optOut` step 5** to require discarding pending unsent items from in-memory and durable disk-backed queues (such as analytics, AI, replay, log, and trace queues), cancelling flush/retry timers without transmitting, stopping multi-batch drains before another batch, preventing late in-flight failure callbacks from re-enqueueing retries, and clearing optimistic dedupe markers whenever opt-out takes effect, while retaining existing session replay, network-timing, and deferred OS crash report guidance.
  - Update **State & lifecycle -> Lifecycle behavior**, **Concurrency & ordering guarantees**, and **Interactions** (`Queues, retries, and deduplication`, `Deferred crash reports`, and `Browser consent APIs`).
- **`openspec/specs/session-replay-network-timing/spec.md`:**
  - Update **Interactions -> `opt-in`** alongside the normative `Delivery and session` delta so already-captured queued `$snapshot` events are discarded on `optOut()`.
- **`openspec/specs/flush/spec.md`:**
  - Reconcile **Interactions -> `opt-out / consent gating`** so it reflects `opt-in`'s default queue discard instead of leaving it to per-SDK policy.
- **`openspec/specs/retry-queue/spec.md`:**
  - Reconcile **Interactions -> `consent gating / opt-out`** with `opt-in` (discards queued/retrying records, stops timers, prevents late in-flight requeue, preserves browser `cookieless_mode: 'on_reject'`).
- **`openspec/specs/consent-gating/spec.md`:**
  - Align **Behavior** item 6, **Lifecycle behavior**, and **Interactions -> `opt-in` / `opt-out`** with queue/retry cancellation and optimistic dedupe reset on opt-out.
- **`openspec/specs/feature-flag-called-tracker/spec.md`:**
  - Include opt-out (`opt-in`) in **Behavior** items 5 and 7, **State & lifecycle -> Lifecycle behavior**, and **Interactions** (including `experiment-exposure`).
- **`openspec/specs/logs/spec.md`:**
  - Add a **Purpose** note cross-referencing `opt-in` for client-SDK `optOut()` discarding pending and retrying log batches.
- **`openspec/specs/traces/spec.md`:**
  - Add a **Purpose** note cross-referencing `opt-in` for client-SDK `optOut()` discarding pending and retrying span batches.
- **`openspec/specs/set-person-properties/spec.md`:**
  - Note in **State & lifecycle -> Lifecycle behavior** that client-SDK `optOut()` / `opt_out_capturing()` also clears the duplicate-detection cache per `opt-in` so an unsent or unacknowledged `$set` event is not silently suppressed after `optIn()`.

