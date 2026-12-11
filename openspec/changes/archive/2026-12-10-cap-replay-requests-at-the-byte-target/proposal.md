## Why

`event-batcher` gives the capture v1 analytics lane an explicit byte target (5 MiB) but says
nothing about the size of a **replay** request. Its replay requirement only mentions "any other
replay request boundaries and size limits" in passing, so the replay upload size is undefined
in the contract while every shipped replay client now bounds it at the same value.

Replay snapshots are large (mobile screenshots, full DOM snapshots), so a count-only batch limit
lets one request exceed what capture accepts. That comes back as a `413`, a retry with a smaller
batch, and — where a single snapshot is the one over the limit — a dropped snapshot.

All four shipped replay clients now cap a replay request at 0.9 MiB of uncompressed snapshot
bytes:

- posthog-ios: `snapshotMaxBatchBytes = Int(0.9 * 1024 * 1024)` on the `/snapshot` queue endpoint
  (PostHog/posthog-ios#1190).
- posthog-android: `SNAPSHOT_MAX_BATCH_BYTES = 1024L * 1024 * 9 / 10` on the snapshot endpoint
  spec (PostHog/posthog-android#1049).
- posthog-js: `RECORDING_MAX_EVENT_SIZE = ONE_KB * ONE_KB * 0.9`, the buffer flush boundary the
  mobile SDKs were matched to.
- `@posthog/browser`: `MAX_SNAPSHOT_BYTES = 1024 * 1024 * 0.9`.

Both mobile PRs record the reason for the number: PostHog Cloud accepts far more per replay
request, but a self-hosted deployment defaults to about 1 MB, and much larger requests fail worse
on mobile networks. Capture measures the request after decompression, so the target is measured
on uncompressed bytes.

## What Changes

- **Added: "Replay requests are byte-bounded at the replay byte target".**
  - A replay-capable client SDK SHALL keep each replay upload request at or under a replay byte
    target of at most 0.9 MiB of uncompressed snapshot bytes, checked before appending a snapshot.
  - A snapshot larger than the target on its own is still sent, alone: the SDK SHALL NOT drop a
    snapshot locally for exceeding the target.
  - The target is a flush trigger as well as a request boundary, as the capture v1 lane target is.
  - The session and identity boundaries of **Replay batches preserve session and identity
    attribution** still apply, and splitting at the target discards nothing.
- The behavior list's request-size line names the replay target alongside the analytics one.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `event-batcher`: one added requirement naming the replay request byte target that the shipped
  replay clients already implement, plus a behavior-list line for it.

## Impact

- **posthog-ios, posthog-android:** match the shipped behavior (both set the cap on their snapshot
  endpoint, send an oversized snapshot alone, and set no per-record drop limit).
- **posthog-js and `@posthog/browser`:** match the shipped behavior; both flush the replay buffer
  when the next snapshot would take it past 0.9 MiB.
- **posthog-flutter, posthog-react-native:** delegate replay upload to the native SDKs and inherit
  the target.
- No new public API and no new configuration option. The target is internal, not caller-visible.
