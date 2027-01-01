## Why

`session-replay-privacy` bounds the mobile pending post-copy queue at 32 records and 16,000,000
copied body bytes, counted while a record runs post-copy steps or `maskCapturedNetworkRequest`. The
native SDKs now hold that budget longer and split the record cap in two:

- [posthog-android#1120](https://github.com/PostHog/posthog-android/pull/1120) keeps a record's
  copied body bytes reserved until the replay queue has written the event to disk, discarded it or
  refused it, and counts records without a body against a separate 1,024 cap
  (`MAX_PENDING_NETWORK_CAPTURE_RECORDS`, `MAX_PENDING_TIMING_NETWORK_CAPTURE_RECORDS`,
  `MAX_PENDING_NETWORK_CAPTURE_BODY_BYTES`). Releasing the bytes when masking finished was not
  enough: the replay queue writes and uploads on one thread, so a slow upload left every new body
  in memory.
- `posthog-ios` has the same three bounds
  (`maxPendingRecords`, `maxPendingTimingRecords = 1024`, `maxPendingBodyBytes`) and releases a
  record's reservation only when the replay handler reports the record done, which is after it
  writes the record.
- [posthog-kmp#162](https://github.com/PostHog/posthog-kmp/pull/162) picks the Android behavior up
  through `posthog-android` `4.7.1`; React Native rides on the same native budget.

The spec's narrower release point and single record cap no longer describe what two native SDKs do,
and the spec is what the remaining SDKs implement against.

## What Changes

- `session-replay-privacy`, requirement "Mobile replay network masking callback":
  - the pending bounds are 32 records that carry copied body bytes, 1,024 records that carry none,
    and 16,000,000 copied body bytes; the SDK's own size-limit and denied-host placeholder markers
    are not copied bodies and count as 0 bytes, so the byte cap alone never drops a record without
    a body;
  - a record's reserved bytes stay reserved until the record has left memory (written to disk by
    the replay queue, or discarded or refused before that), not merely until post-copy and
    `maskCapturedNetworkRequest` finish; a record a `beforeSend` hook drops frees its bytes right
    away; the record slot itself may be released earlier (`posthog-android`) or together with the
    bytes (`posthog-ios`);
  - an overflowing record is dropped whole, timing included, and is never downgraded to a
    timing-only record, because a masking callback or `beforeSend` hook that decides by body
    content would otherwise have nothing to inspect; masking that grows a body is re-checked
    against the byte cap under the same rule;
  - a note records that `posthog-flutter` still applies one 32-record cap to every pending record
    and has no separate timing-only cap, and that the two native caps are the contract.
- Two new scenarios (bytes held until the disk write; records with no copied body use the
  timing-only cap) and one extra `AND` on the existing byte-cap scenario (overflow is dropped
  whole).
- The "Concurrency & ordering guarantees" summary bullet now states the same bounds and release
  point.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-privacy`: the pending post-copy queue bounds and the point at which copied body
  bytes are released.

## Impact

Not a breaking change and no wire-format change; the bounds only govern what an SDK holds in
memory. `posthog-flutter` gains the separate timing-only record cap and the later byte release as
follow-up work in that repository. The exact release point inside a wrapper's custom queue, and
records a `beforeSend` hook copies to another thread or instance, stay outside the budget as
`posthog-android#1120` documents.
