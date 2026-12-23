## Why

"External flag definition cache providers" says SDKs "SHALL bound or otherwise contain asynchronous waits so a misbehaving provider cannot hang the SDK indefinitely". It names no bound, says nothing about synchronous or blocking provider surfaces, and says nothing about what happens while a call the SDK gave up on is still running.

A cross-SDK audit against that requirement landed the same concrete contract in four SDKs, each with a 10-second per-call constant:

- posthog-go [#540](https://github.com/PostHog/posthog-go/pull/540) — `defaultCacheProviderTimeout = 10 * time.Second`, one goroutine per call, panics recovered, late results ignored, one call at a time, deferred `Shutdown`
- posthog-python [#1392](https://github.com/PostHog/posthog-python/pull/1392) — `_FLAG_DEFINITION_CACHE_PROVIDER_TIMEOUT_SECONDS = 10.0`, one worker thread, late results ignored, one call at a time, shutdown ordering
- posthog-ruby [#445](https://github.com/PostHog/posthog-ruby/pull/445) — `CACHE_PROVIDER_CALL_TIMEOUT_SECONDS = 10`, one thread per call, non-`StandardError` contained, shutdown within one shared timeout
- posthog-android [#1078](https://github.com/PostHog/posthog-android/pull/1078) (`posthog-server`) — the pre-existing `FLAG_DEFINITION_CACHE_PROVIDER_TIMEOUT_MS` extended to `PostHogBlockingFlagDefinitionCacheProvider`, timed-out calls interrupted, later calls failing fast, warnings raised to `logWarning`

All four PRs name the shared spec as the reason for the change, and the Go and Ruby PRs state that the 10 seconds matches the JVM SDK. The behavior is now cross-SDK contract, so it belongs in the spec rather than in four implementations.

## What Changes

Adds one requirement to `flag-definition-loader`, refining "External flag definition cache providers":

- Every provider call — fetch-decision, read, store, shutdown — is time-limited at 10 seconds, whether the surface is asynchronous, synchronous, or blocking. A blocking method does not run on the thread the SDK waits on. The limit is an internal constant, not a public option.
- A timed-out call is treated exactly like a failure of the same operation, using the fallbacks the existing requirement already defines, and is recorded as a cache warning.
- A result or error that arrives after the SDK stopped waiting is discarded.
- At most one provider call runs at a time; while a call the SDK gave up on is still running, later calls fail immediately rather than overlapping it or waiting a second full limit.
- Shutdown starts no new provider call or definitions fetch, waits only within the running call's own limit, defers provider shutdown to run at most once after that call returns, and never blocks event flushing or process exit.
- Failures outside the language's ordinary error type — panics, placeholder "not implemented" errors, interrupts — are contained at the call boundary and never raised into another thread.

## Capabilities

### Modified Capabilities

- `flag-definition-loader`: names the provider call time limit and the serialization, late-result, shutdown, and containment rules that go with it.

## Impact

Server SDKs with an external flag definition cache provider. posthog-go, posthog-python, posthog-ruby and `posthog-server` already match. posthog-node, posthog-php and posthog-elixir are listed in those PRs as still to come. No public API or configuration option changes; the limit is internal.

## Non-goals

Does not change the provider operations themselves, the shared cache payload shape, the keyless-consumer rules, polling intervals, or request timeouts for the flag-definition API. Does not specify how cached payloads are validated — see the open question below.

## Open questions

posthog-python and `posthog-server` also converged on field-level validation of cached payloads (`flags` must be a list of objects with a non-blank string key and object-or-null `filters`; `group_type_mapping` and `cohorts` must be objects when present; definitions applied in one step). The existing requirement only says malformed data must not erase loaded definitions. That is two SDKs rather than four, so it is left out of this change and flagged for human review.
