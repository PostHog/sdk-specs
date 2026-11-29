## Why

`exception-event-metadata` already says an SDK derives `$trace_id` and `$span_id` from an active
ambient span "whether or not the span is sampled for export, because the IDs still identify the
work that failed". That leaves a reader of the event unable to tell an unsampled trace, which no
exporter will ever store, from a trace it simply has not found yet: error tracking's trace tab
shows an empty tab either way.

posthog-python closed that gap in
[posthog-python#1271](https://github.com/PostHog/posthog-python/pull/1271): the ambient-span helper
now adds `$trace_sampled`, a boolean read from the span's trace flags, next to the two IDs. The
same helper feeds `capture` and `capture_ai` when `capture_trace_context` is on, so the property
rides with the IDs on every event that carries them.

The precedence rule needed a matching refinement. Suppression keys off the IDs alone: a layer that
set `$trace_id` or `$span_id` keeps out all three properties, because a trace ID from one span and
a span ID from another point at no real span. A layer that set only `$trace_sampled` keeps its own
value and does not keep the IDs out.

## What Changes

- `exception-event-metadata`: **Active trace context on exception events** requires
  `$trace_sampled` alongside the derived IDs, allows an SDK whose tracing API exposes no sampled
  flag to omit it rather than guess, and states that suppression keys off the IDs alone.
- `exception-event-metadata`: three scenarios — a sampled span, an unsampled span (the existing
  scenario, extended), and a caller-supplied `$trace_id` that keeps the property out.
- `exception-event-metadata`: **Absent or unreadable trace context on exception events** names
  `$trace_sampled` in the list of properties not derived without a valid ambient span.
- `capture`: the step-3 fill list in **Server SDKs build every event in one layer order** names
  `$trace_sampled` with the pair and states that only the two ID keys block the fill.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `exception-event-metadata`: derived ambient trace context carries a sampled flag.
- `capture`: the SDK-derived trace properties fill as a group of three keyed off the two IDs.

## Impact

- **posthog-python**: already matches, as of #1271.
- **Other server SDKs that derive ambient trace context** (posthog-node, posthog-go, posthog-dotnet
  and others as they adopt it): `$trace_sampled` is new work for them. It is additive — no event
  loses a property and no signature changes.
- Client SDKs: unaffected; they do not derive ambient trace context.
- Ingestion and error tracking: the property is additive and optional for readers.
