## Overview

One rule added to the flushing block of "Observer-only instrumentation", stated as an outcome a host
can observe rather than as a call the SDK has to make.

## Key Decisions

- **Shutdown, not only flush.** The existing bullet already puts `flush()` on "the analytics object
  the host passes in where it returns none". Teardown is the case a host hits without planning for
  it: a short-lived process ends, and the host calls the one teardown method it has. A flush rule the
  host never reaches does not save the events.
- **The outcome, not the mechanism.** posthog-js registers each capture with the client's
  pending-work queue (`addPendingPromise`), which is a posthog-js name for a posthog-node facility.
  The requirement says the shutdown waits and offers the queue as one way, so an SDK whose client
  tracks outstanding work differently — a wait group, a counter, a context — still conforms.
- **Observer-only still holds.** Instrumentation may not change what the server returns, and it may
  not make the host's client fail either. Registering with a queue the client does not have is a
  no-op, and posthog-js's optional call reads that way: a client build without the queue captures
  exactly as before. That compatibility clause is in the requirement because an SDK could otherwise
  satisfy the wait by demanding a newer client.
- **"The same way" carries the existing qualifiers.** The wait is for captures started before the
  call, so steady traffic cannot hold a shutdown open; it is bounded by the platform's deadline where
  there is one; and a failed client flush is logged rather than raised. Repeating those here would
  invite them to drift from the bullets above.
- **A before-send hook in the scenario.** A synchronous SDK has nothing pending and would pass a bare
  "shutdown after a call" scenario without implementing anything. The hook that is still running when
  the result reaches the client is what makes the scenario discriminate, and it is the shape the
  posthog-js report came from.

## Alternatives Considered

- **A new requirement for client teardown.** The rule is one sentence about flushing semantics that
  the surrounding block already defines; a sibling requirement would restate the bullet it depends on.
- **Requiring the pending-work queue by name.** It would make a posthog-js/posthog-node API the
  cross-SDK contract, and the languages here (Go, Ruby, Rust, Python) do not share that shape.
- **Adding acceptance coverage now.** `acceptance/public/mcp-analytics.feature` has no step that
  shuts down the client the adapter passed to instrumentation, and no before-send hook that is still
  running when the result arrives. Both are harness work, listed as a follow-up instead.
