## ADDED Requirements

### Requirement: Replay requests are byte-bounded at the replay byte target

A replay-capable client SDK SHALL keep each replay upload request at or under a replay byte
target of at most 0.9 MiB (943,718 bytes) of snapshot bytes. The target SHALL be measured on the
uncompressed serialized snapshot data the request carries, because PostHog capture checks a
replay request's size after decompression; an SDK that stores snapshots encrypted or otherwise
encoded on disk MAY measure the stored bytes it already tracks. The check SHALL run before
appending: when the request is non-empty and the next snapshot would take it over the target, the
request is sent first and the snapshot starts the next one, so order is kept.

A snapshot larger than the target on its own SHALL still be sent, alone. A client SDK SHALL NOT
drop a snapshot locally for exceeding the replay byte target — the target is a request boundary,
not a per-snapshot size cap — and a `413` for a request holding one snapshot is terminal, as
`retry-queue` describes.

The target is a flush trigger as well as a request boundary, in the same way that **Capture v1
client lanes flush when queued bytes reach the byte target** makes the analytics lane target one:
when the queued snapshot bytes reach the target, the SDK flushes without waiting for `flushAt` or
`flushInterval`. Splitting a flush at the target SHALL NOT by itself discard snapshots from either
side of the boundary; snapshots the SDK does not send in the current flush stay queued in order.

The session and identity boundaries of **Replay batches preserve session and identity
attribution** still apply and are evaluated alongside the byte target, so a request never mixes
sessions or identities regardless of its size. The replay target is separate from, and lower than,
the 5 MiB analytics target of **Capture v1 batches are byte-aware and server SDKs never shrink
them after a 413**: PostHog Cloud accepts much more per replay request, but a self-hosted
deployment defaults to about 1 MB, and larger requests also fail more often on mobile networks, so
0.9 MiB is the size that is safe on every deployment.

Reference: posthog-ios `origin/main` `3a48a94a69213066f1040ef1984cdaf208398817`
(`PostHog/QueueEndpoint+Factories.swift:33` for `snapshotMaxBatchBytes`, `:118-119` for the
snapshot endpoint setting `maxBatchBytes` and deliberately setting no `maxRecordBytes`;
`PostHog/PostHogQueue.swift:476` for the byte flush trigger and `:646-647` for the
check-before-append boundary), from PostHog/posthog-ios#1190 (merge `83de3621`); and
posthog-android `origin/main` `d1974712baf390183d11716b7a5adc5d2e53abc5`
(`posthog/src/main/java/com/posthog/internal/EndpointSpec.kt:144` and `:209-212`), from
PostHog/posthog-android#1049 (merge `e1115b79`). Both PRs record the deployment limits above as
the reason for the value. posthog-js `origin/main` `5f95ec231f52f00587f9f75c6eb08e532ef24b0a`
flushes its replay buffer when the next snapshot would take it over the same value
(`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:178` for
`RECORDING_MAX_EVENT_SIZE`, `:2947` for the check before the snapshot is appended), and
`@posthog/browser` does the same with `MAX_SNAPSHOT_BYTES`
(`packages/browser-next/src/products/session-recording/recorder.ts:74`, `:1122`). Covering tests:
posthog-ios `PostHogTests/PostHogReplayBatchBoundaryTest.swift` (snapshots split at session
boundaries and at the byte limit in one window; a snapshot over the limit is sent alone) and
posthog-android `posthog/src/test/java/com/posthog/internal/PostHogReplayQueueTest.kt`
("snapshots split into requests at the byte cap without crossing session boundaries", "a snapshot
over the byte cap is still sent alone").

#### Scenario: Replay upload splits at the byte target
- **GIVEN** replay has captured snapshots "A", "B" and "C" with the same session ID and distinct ID
- **AND** each snapshot is about 0.4 MiB of snapshot bytes
- **WHEN** all three snapshots are uploaded successfully
- **THEN** the receiver observes "A" and "B" in one replay request and "C" in another
- **AND** no replay request exceeds the replay byte target plus envelope overhead
- **AND** all three snapshots are received, in capture order

#### Scenario: A snapshot over the replay byte target is sent alone
- **GIVEN** replay has captured snapshot "A" of about 0.1 MiB, then snapshot "B" of about 1.5 MiB, then snapshot "C" of about 0.1 MiB, all with the same session ID and distinct ID
- **WHEN** all three snapshots are uploaded successfully
- **THEN** the receiver observes three separate replay requests
- **AND** snapshot "B" is sent on its own rather than dropped

#### Scenario: Queued snapshot bytes reaching the target flush before flushAt
- **GIVEN** a replay-capable client SDK with a replay flush threshold of 50 snapshots and a flush interval of "10 minutes"
- **AND** replay has captured snapshots totalling more than the replay byte target
- **WHEN** no further public SDK call is made and the flush interval has not elapsed
- **THEN** the receiver observes at least one replay request
- **AND** no replay request exceeds the replay byte target plus envelope overhead
