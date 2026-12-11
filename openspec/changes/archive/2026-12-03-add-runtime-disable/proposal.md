## Why

`capture` describes the disabled state in two places — the **Disabled/opt-out short-circuit** step
("If the SDK has been disabled (`disabled=true`) … the call returns immediately with no event") and
**The client fails open on a missing or personal API key** ("A server SDK SHALL offer an explicit
way to build a disabled client for tests") — but it only ever treats it as a constructor decision.
Server SDKs now ship it as a runtime switch, with semantics the SDKs agreed across repositories,
and none of that is in the spec.

- posthog-python has had the mutable `disabled` setting, checked at every call site, for a while.
- [posthog-php#346](https://github.com/PostHog/posthog-php/pull/346) added a `disabled` client
  option plus `setDisabled()` / `isDisabled()` on the client, the static class and the Laravel
  package. It explicitly replaced [posthog-php#335](https://github.com/PostHog/posthog-php/pull/335),
  which proposed separate `optOutCapturing()` / `optInCapturing()` methods, "because those would
  have given PHP a second idea next to 'disabled' that Python doesn't have".
- [posthog-go#500](https://github.com/PostHog/posthog-go/pull/500) added `Disable()` / `Enable()`
  on a new `Disabler` interface, likewise replacing an opt-out API
  ([posthog-go#484](https://github.com/PostHog/posthog-go/pull/484)), and says it "follows the rule
  agreed for posthog-php#346, which matches posthog-python".

The two PRs describe the same behavior in detail: which paths stop, that queued events still
flush, that a disabled flag read neither sends nor remembers `$feature_flag_called`, that a client
built disabled with a usable token loads its flag definitions on first enable, and that a client
without a usable project token stays disabled. posthog-go's PR also flags one divergence from the
spec text it followed. Without a requirement, the next SDK to add this has nothing to follow, and
posthog-node's `disable()` / `enable()` — aliases for `optOut()` / `optIn()`, so capture-only —
looks equivalent when it is not.

## What Changes

- **New requirement in `capture`: A server client can be disabled and enabled while it runs.** It
  states that the disabled state is read per call, lists what stops while disabled (every capture
  entry point before validation and before collecting exception data, every flag read and
  definition/remote-config load, and email with `client_disabled`), keeps the queue and flush
  behavior intact, and defines what enabling resumes — including the single first-enable load of
  flag definitions and the rule that an unusable project token stays disabled.
- A disabled flag read neither sends `$feature_flag_called` nor records the read as reported, so
  the first read after enabling still sends it.
- The return value stays each SDK's existing "produced no event" value, and SHALL match what a
  client built disabled returns; posthog-go's `ErrSDKDisabled` is named as such a value.
- Allowed variation is recorded rather than legislated away: an SDK may keep disabled and opt-out
  as one concept or two, and posthog-node's capture-only `disable()` / `enable()` aliases are
  marked as today's variation, not the winner.
- Per-request framework integrations scope a runtime change to the request, job or command and
  restore the caller's state, as posthog-php's Laravel package does.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `capture`: new requirement **A server client can be disabled and enabled while it runs**.

## Impact

Server SDKs that can only be disabled at construction (and client SDKs, which are out of scope
here) gain a named contract to implement. The requirement does not rename anything: it leaves each
SDK's existing method names in place and only fixes the semantics behind them.

Two points are **low confidence and want a human read**:

1. **Naming.** python, php and go converged on "disabled", while posthog-node spells it as an alias
   for opt-out. The requirement records that divergence instead of declaring a winner, because
   picking one would ask posthog-node to change a public API.
2. **Go's return value.** posthog-go returns `ErrSDKDisabled` where the spec's short-circuit step
   says the call "returns immediately with no event". The requirement allows an SDK error that
   names the disabled client as long as it matches what a client built disabled already returns.
   If the intent is that a disabled call is never an error, this clause should be dropped and
   posthog-go changed instead.
