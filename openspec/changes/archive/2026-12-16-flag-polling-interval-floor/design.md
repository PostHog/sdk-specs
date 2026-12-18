## Context

`flag-definition-loader` left the interval, its minimum, and the opt-out to each SDK. That produced a 5-minute default in Go, a 100 ms floor in Node, and an opt-out only in Node. The server already tracks polling rates per key and per source, so a shared floor and default make that data comparable and cap the worst case.

## Decisions

- **30 seconds by default.** This is what most SDKs already ship.
- **5-second floor, clamped and warned rather than rejected.** A misconfigured interval should not stop the SDK from starting or evaluating flags. The warning makes the change in behavior visible.
- **Negative values clamp to the floor** in every SDK whose option can hold one. A negative interval is a configuration mistake, and raising it keeps polling on rather than silently turning it off. The exception is a platform's standard negative "infinite" duration that the option already accepted as "never refresh", such as .NET's `Timeout.InfiniteTimeSpan`, which keeps disabling polling.
- **Read retries keep backing off after auth or quota errors** rather than stopping, so local evaluation recovers once the key or quota is fixed. At most one request per 60 seconds is less than an enabled poller sends after the same errors.
- **`0` disables.** `0` is the value every language can express. Nullable options also accept `null`/`nil`, which keeps `posthog-node`'s existing `null` opt-out working.
- **Go exception.** In a Go config struct, a zero `time.Duration` cannot be told apart from an omitted field, and the SDK already treats it as "use the default". Reusing `0` for "disabled" would silently turn off polling for every caller who never set the field. Go therefore adds a boolean option, `DisableFeatureFlagsPolling`. A negative sentinel was considered and rejected, so negative values behave the same in every SDK.
- **Opt-out becomes `SHALL`.** It was `MAY` while only Node implemented it. All server SDKs with a background poller now ship it.

- **Log when polling is off.** Definitions that never refresh are invisible otherwise, which matters when a flag acts as a kill switch.
- **Retry a failed first load on reads, with a backoff.** The SDKs disagreed: some retried on every read and sent one billed request per read during an outage, others waited for a manual refresh. A backoff from 5 to 60 seconds lets local evaluation recover on its own without flooding the definitions endpoint.

- **The read that starts a retry may wait for it or not.** Waiting answers that read locally as soon as PostHog recovers, but blocks reads for up to the request timeout during an outage. Retrying in the background keeps the read path free of definitions requests, at the cost of one read during recovery that is not answered locally. SDKs that never put a definitions fetch on the read path (Go, the async Rust client, Elixir) retry in the background; the others wait.
- **Per-poll delay callbacks** warn once when a delay is raised, and the disabled setting wins over the callback.

## Risks / Trade-offs

- Callers who relied on intervals under 5 seconds now poll less often. This is intended.
- Go callers who relied on the 5-minute default now poll every 30 seconds. They can restore the old behavior by setting the interval explicitly.
- In SDKs where `null` or `nil` used to mean "use the default", an explicit `null` now disables polling. In posthog-ruby, an explicit `nil` used to mean 30 seconds, so a value read from an unset environment variable (for example `ENV["X"]&.to_i`, which gives `nil`) now stops automatic refreshes. Every SDK logs a warning at startup when polling is disabled, so this is visible, and the changesets list it as a breaking change.

## Validation

`openspec validate --specs --strict`.
