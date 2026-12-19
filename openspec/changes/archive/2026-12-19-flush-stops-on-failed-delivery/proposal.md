## Why

The `flush` spec says a drain runs "until the queue is drained or a failure stops progress"
(Behavior step 3), but it never says what stops progress. That leaves the case where the thing
refilling the queue is the flush itself: an app passes an error callback that captures an event
(`on_error` in Ruby, `error_handler` in PHP), every delivery fails, each failure captures another
event, and the drain never reaches an empty queue.

Two server SDKs hit this and fixed it in the same week, independently:

| SDK | PR | Symptom | Fix |
|---|---|---|---|
| posthog-php | [#364](https://github.com/PostHog/posthog-php/pull/364) (closes [#351](https://github.com/PostHog/posthog-php/issues/351)) | A callback calling `capture()`/`flush()` during a failing send started a nested flush that resent the same batch until PHP ran out of memory | `flush()` returns `false` when a flush is already running; a flush sends only the events queued when it started; captures during a flush enqueue without triggering one |
| posthog-php | [#365](https://github.com/PostHog/posthog-php/pull/365) | A flush suspended in a Fiber kept looping after another flush had drained the queue, sending empty batches | The loop stops once the queue is empty |
| posthog-ruby | [#450](https://github.com/PostHog/posthog-ruby/pull/450) (fixes [#430](https://github.com/PostHog/posthog-ruby/issues/430)) | `flush(timeout: nil)` drained callback events indefinitely when uploads kept failing | Stop with `false` after two consecutive failed uploads with no progress, clear the forced-flush request, and return `false` from `flush`/`shutdown` when any upload failed |

Both landed on the same contract — a flush is bounded by the work it started with, and a failing
delivery is reported — so it belongs in the shared spec rather than in two SDK changelogs. The
Ruby change also makes `flush` and `shutdown` return `false` for a failed upload, not only for an
elapsed timeout, which the current surface-variant text contradicts.

## What Changes

- A new `flush` requirement, **A failing flush stops instead of draining events its own error
  handling captures**: bounded by the work the flush started with, no nested drain of the same
  queue, no empty batches, delivery failure reported where flush returns a status, serialization
  errors excluded, `shutdown` still draining the remaining batches, and undelivered events
  staying queued.
- Three scenarios: a failing flush with a capturing error callback stops and leaves the events
  queued; a re-entrant flush from the error callback does not start a second drain; a later flush
  delivers the held events once delivery recovers.
- Updated `flush` surface variants: Ruby returns `false` when an upload failed during the flush,
  and PHP's `flush(): bool` returns `false` when a flush is already running on the consumer.
- Updated `shutdown` surface variant for Ruby: `false` also when an upload failed.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `flush`: adds the **A failing flush stops instead of draining events its own error handling
  captures** requirement, and corrects the Ruby and PHP surface variants.
- `shutdown`: corrects the Ruby surface variant's return value.

## Impact

Descriptive for posthog-php (with #364 and #365) and posthog-ruby (with #450). The bound on
consecutive failed deliveries is SDK-defined — PHP stops after the first failed pass, Ruby after
two consecutive failures without progress — so neither has to change again.

The requirement is scoped to server SDKs, where `flush` blocks on a queue the caller can refill
from a callback. It does not narrow the existing statement that events enqueued during a flush
may or may not join the current drain (Concurrency & ordering); it only says that such events
SHALL NOT keep a failing drain running.

Not yet checked against the other server SDKs: posthog-python, posthog-node, posthog-go,
posthog-java, posthog-dotnet, posthog-elixir and posthog-rs may already satisfy this or may have
the same unbounded drain. **Low confidence / needs human review** on whether any of them needs an
issue filed; this change only records the contract.

- **Acceptance adapters**: no scenarios were added to `acceptance/`. The steps these need (an
  error callback that captures from inside a failing flush, a re-entrant flush call) have no
  harness binding yet, so the scenarios are spec-level only.
