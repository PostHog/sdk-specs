## Why

An AI event over the per-event size cap is dropped today, so a single large prompt or tool list
loses the whole generation: its model, latency, token counts and cost. The heavy content properties
are what make it large, and the rest of the event is small and still useful.

## What Changes

- An AI event over the per-event cap has its content properties removed (`$ai_input`, `$ai_output`,
  `$ai_output_choices`, `$ai_input_state`, `$ai_output_state`, `$ai_tools`, only those present) and
  is sent with `$ai_content_removal_reason` set to `"event_too_large"` and
  `$ai_event_bytes_before_removal` set to the size measured before removal.
- An event still over the cap after removal, or with none of the six properties, is dropped as before.
- A stripped event is delivered, so it is logged as one warning with the event name and sizes, never
  content, and is not reported as a loss.
- Capture applies the same removal on every v1 route for `$ai_*` events against the project's own cap, and ingestion
  raises an `ai_content_removed` ingestion warning for an `$ai_*` event whose reason is `event_too_large`.
  Capture-side stripping is pending the ingestion team's decision.
- The analytics lane never removes content.

This is a contract update, not a deployment claim: the PostHog ingestion warning ships in
PostHog/posthog#145678, and capture-side stripping is proposed in PostHog/posthog#145680, pending the
ingestion team's decision.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `capture-ai`: new **Oversized AI events are sent without their content** requirement. **Canonical
  capture_ai behavior**, **AI lane configuration is scoped to the AI lane** and **AI event size and
  batching on capture v1** change where they promised a drop.

## Impact

posthog-python and posthog-node implement this next. Other SDKs pick it up through the compliance
audit. Until then an SDK that still drops an over-cap AI event loses the event where a conforming SDK
would deliver it without content.
