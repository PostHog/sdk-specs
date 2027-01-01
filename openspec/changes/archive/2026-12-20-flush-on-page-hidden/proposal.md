## Why

The `flush` spec says what a server SDK does with queued events when its process ends on its
own, but nothing covers the browser equivalent. A mobile browser hides a page when the user
switches apps or locks the screen, freezes it soon after, and may discard it without ever
firing `pagehide`, so events captured just before the switch are lost. `capture` only notes
that browser flushes are "opportunistic and aligned with network availability / page lifecycle
(e.g. `sendBeacon` on `pagehide`)".

Both browser SDKs now send on the hidden transition:

| SDK | Change | What it does |
|---|---|---|
| posthog-js (web) | [PostHog/posthog-js#6168](https://github.com/PostHog/posthog-js/pull/6168) | Sends the event queue through the normal request path when the page becomes hidden, events before recordings, small requests as `keepalive` fetches, compressed synchronously; nothing is torn down and `pagehide` is unchanged |
| posthog-js-lite (web lite) | [PostHog/posthog-js#6281](https://github.com/PostHog/posthog-js/pull/6281) | Sends one uncompressed `/batch/` request with `keepalive` inside the same 80% of 64 KiB budget before the handler returns, puts failed events back at the front of the queue, resets the flush timer, and removes the listener on `shutdown()` |

Both landed on the same observable contract, with a platform-level difference in compression
and in which queues share the budget.

## What Changes

- A new `flush` requirement, **Browser SDKs send queued events when the page is hidden**: the
  send starts inside the visibility handler without awaiting asynchronous work, goes out on a
  transport the browser finishes without the page and within its byte budget, leaves the page
  intact (no `$pageleave`, no teardown, flush timer reset), returns failed events to the queue
  in order while sending nothing twice, covers an app's own `flush()` while hidden, and is
  removed on `shutdown`.
- Five scenarios: a hidden page sends its queue; becoming visible sends nothing; a failed send
  stays queued; hidden followed by `pagehide` sends once; the page keeps working once shown.
- A per-SDK page-hidden list under the `flush` spec's lifecycle section.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `flush`: adds the **Browser SDKs send queued events when the page is hidden** requirement and
  a page-hidden list under lifecycle behavior.

## Impact

Descriptive for posthog-js and posthog-js-lite as of the two PRs above. Wrappers that mount the
browser SDK (Flutter Web, the React packages) inherit it. Native and server SDKs are out of
scope: native clients deliver the equivalent on background transitions through
`application-lifecycle`.

Uncertain, left out: posthog-js still sends logs on their own interval and on `pagehide` rather
than on the hidden transition (noted in #6168), so the requirement speaks only of the event
queue and leaves other queues to a SHOULD on budget priority.

- **Acceptance adapters**: no scenarios were added to `acceptance/`. Driving a page's
  visibility state and asserting on `keepalive` transport have no harness binding yet, so the
  scenarios are spec-level only.
