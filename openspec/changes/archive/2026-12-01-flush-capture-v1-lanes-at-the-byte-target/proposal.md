## Why

`event-batcher` makes the capture v1 byte target a *batch boundary*, but the only flush
*triggers* it names are the `flushAt` count and the `flushInterval` timer. The shipped client
SDKs also treat the target as a trigger: once a lane holds a full request's worth of bytes it
flushes, without waiting for the count.

- posthog-ios: `PostHogQueue.flushIfOverThreshold()` runs on every `add` and flushes when
  `fileQueue.depth >= flushAt` **or** `byteCount >= endpoint.maxBatchBytes`.
- posthog-android: `isAboveThreshold()` is `deque.size >= flushAt || isAboveByteThreshold()`,
  against `CAPTURE_V1_MAX_BATCH_BYTES` (5 MiB).
- posthog-react-native 5.0 adopted the same trigger in PostHog/posthog-js#5924, which notes that
  sdk-specs does not cover it.

Without the trigger a byte-capped lane can sit on a full request until the interval elapses, and
where the durable queue is byte-capped too the oldest records can be evicted unsent.

## What Changes

- **Added: "Capture v1 client lanes flush when queued bytes reach the byte target".**
  - A client SDK on capture v1 SHALL flush a lane once its queued bytes reach the lane's byte
    target, without waiting for `flushAt` or `flushInterval`.
  - The check uses the per-event sizes the batcher already tracks, and MAY be deferred to the end
    of the current `capture()` call so sizing is not paid inline.
  - The trigger does not change how a flush is split into requests: the existing byte-aware batch
    boundary still applies, so a queue holding more than one target's worth goes out as several
    requests.
  - Server SDKs are not required to add the trigger; their lanes are in memory and bounded by
    count, and posthog-node keeps the count-only trigger.
- The behavior list gains the byte trigger alongside the count and timer triggers.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `event-batcher`: one added requirement naming the byte-size flush trigger that the capture v1
  client lanes already implement, plus a behavior-list line for it.

## Impact

- **posthog-ios, posthog-android, posthog-react-native 5.0:** match the shipped behavior.
  iOS and Android size the serialized events they already store on disk. React Native 5.0 keeps
  event objects in its queue, so it sizes each one once after `capture()` returns and serializes it
  again at flush, as the MAY allows.
- **posthog-flutter:** delegates batching to the native SDKs, so it inherits the trigger.
- **posthog-node and other server SDKs:** unchanged; the trigger stays optional for them.
- No new public API and no new configuration option — the target is the one `event-batcher`
  already defines.
