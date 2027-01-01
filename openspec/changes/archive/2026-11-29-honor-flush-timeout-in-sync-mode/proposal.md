## Why

`flush`'s only statement about a flush timeout lives in the Ruby "Surface variants" bullet, and it
says the opposite of what the SDK now does: "sync-mode clients always return `true` and ignore the
timeout".

posthog-ruby changed that in
[posthog-ruby#399](https://github.com/PostHog/posthog-ruby/pull/399). In `sync_mode`,
`flush(timeout:)` and `shutdown(timeout:)` now honor the timeout: when a request is in flight the
call returns `false` once the budget is gone instead of waiting out the transport's read timeout
and its retries, and a timed call made from an `on_error` callback returns `false` immediately
instead of raising `ThreadError` on recursive locking. Calls without a timeout are unchanged.

The driver is cross-SDK, not Ruby-specific: `mcp-analytics` says flushing "SHOULD be bounded by a
deadline where the language makes that natural (a timeout argument, ...)", which only holds if a
timeout a caller passes actually bounds the call. A synchronous delivery mode is exactly where a
caller cannot bound it any other way.

`shutdown` already states the general rule ("Where `shutdown` takes or defaults to a timeout, that
timeout SHALL bound the whole teardown drain"), so its spec text stays correct; only the Ruby
sync-mode carve-out in `flush` is stale.

## What Changes

- `flush`: add the timeout rule to **Canonical flush behavior** — a timeout a caller supplies
  bounds the call in every delivery mode, including a synchronous send mode, and a timed call made
  from the SDK's own error callback returns rather than deadlocking.
- `flush`: replace the stale Ruby "Surface variants" carve-out with what the SDK does today.

No scenario changes: the acceptance scenarios pin untimed flush behavior, which is unchanged.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `flush`: **Canonical flush behavior** states that a supplied timeout bounds the call in a
  synchronous delivery mode too.

## Impact

- **posthog-ruby**: already matches, as of #399.
- **posthog-python** (`sync_mode`) and **posthog-js core** (`sendImmediate`): their `flush` takes no
  timeout argument, so the rule is vacuous for them until one is added.
- Other SDKs: unaffected. No signature changes; this records behavior one SDK already ships and
  states the rule the others would follow if they add a timeout to a synchronous mode.
