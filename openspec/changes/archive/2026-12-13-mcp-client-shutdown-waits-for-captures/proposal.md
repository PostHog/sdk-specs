## Why

The flushing rules of "Observer-only instrumentation" give a host two ways to be sure a call's events
left the process: the `flush()` that automatic instrumentation exposes, and — where the SDK's PostHog
client is itself the MCP wrapper — that client's flush and shutdown.

A host whose instrumentation call returns no handle has neither. It wraps the server with one call,
passes in an ordinary PostHog client, and the only teardown it can reach is that client's shutdown.
The spec says nothing about it waiting, so a host that shuts down right after a call could lose every
event whose sanitizing or before-send hook had not finished — which is what an asynchronous
before-send hook makes the common case, not the rare one.

posthog-js fixed exactly that in
[PostHog/posthog-js#6173](https://github.com/PostHog/posthog-js/pull/6173) (merged 2026-12-11): the MCP
sink now registers each capture with the client's pending-work queue, so `posthog.shutdown()` waits
for captures still inside an async `beforeSend` and an `instrumentFastMCP` host no longer loses
`$mcp_initialize` and `$mcp_tool_call`.

## What Changes

- Extend the flushing rules of **Observer-only instrumentation**: where automatic instrumentation
  returns no handle, the shutdown of the PostHog client the host passed in SHALL first wait for the
  instrumentation's pending captures, the same way its flush does.
- Allow the mechanism (handing each capture to the client's pending-work queue) without requiring it,
  and keep instrumentation observer-only about it: a client build without such a queue captures
  exactly as it does today.
- Add one scenario: a host that shuts the passed-in client down right after a call, with a before-send
  hook that is still running, still sends that call's `$mcp_tool_call`.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: the **Observer-only instrumentation** requirement gains one flushing rule and one
  scenario.

## Impact

No event, property or signature changes. The rule closes a gap for one shape of host — automatic
instrumentation that returns no handle — and names an outcome the other two shapes already had. SDKs
whose capture is synchronous already satisfy it, since they have nothing pending when shutdown starts.

Follow-ups in the SDK repositories (not this change):

- posthog-python, posthog-go, posthog-ruby, posthog-rs: check that the client's shutdown/close waits
  for instrumentation's pending captures where instrumentation returns no handle, as posthog-js now
  does.
- posthog-sdk-test-harness: a step that shuts down the PostHog client passed to instrumentation, and a
  before-send hook that is still running when the tool result arrives, so the new scenario can run as
  an acceptance test.
