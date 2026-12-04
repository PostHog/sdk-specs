## Why

The capture-ai contract described PostHog capture removing the content properties of an over-cap
`$ai_*` event on every v1 route, pending the ingestion team's decision on PostHog/posthog#145680.
That decision is made: capture will not strip, and #145680 is closed. Capture keeps today's
behaviour and drops an `$ai_*` event over its per-event cap.

## What Changes

- Capture drops an `$ai_*` event over its per-event cap with `details: ai_event_too_big` and a
  `message_size_too_large` ingestion warning. It does not remove content on any v1 route.
- The sentences that described capture-side stripping, and its pending status, are removed.
- SDK behaviour is unchanged: an SDK still removes the content properties of an over-cap event and
  sends it with `$ai_content_removal_reason` and `$ai_event_bytes_before_removal`.
- The `ai_content_removed` ingestion warning for an event whose reason is `event_too_large` is
  unchanged and ships in PostHog/posthog#145678.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `capture-ai`: **AI event size and batching on capture v1** and **Oversized AI events are sent
  without their content** no longer describe capture removing content. The Transport note is
  aligned at archive.

## Impact

Documentation only. No SDK changes.
