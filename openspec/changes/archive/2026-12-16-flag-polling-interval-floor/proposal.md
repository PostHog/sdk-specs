## Why

PostHog sees local-evaluation definition polling that is too frequent, or that comes from many sources per key. Today every server SDK picks its own default and floor: `posthog-go` polls every 5 minutes, the other SDKs every 30 seconds, and `posthog-node` accepts an interval as small as 100 ms while the others accept any positive value. Only `posthog-node` lets the caller turn polling off.

The Feature Flags and Client Libraries teams agreed that every server SDK with local evaluation should behave the same way:

- 30 seconds by default
- a hard 5-second minimum, where a smaller value is raised to 5 seconds and a warning is logged
- `0` (and `null`/`nil` where the option is nullable) disables automatic polling

## What Changes

- Add a requirement for the default interval and the 5-second minimum, including the warning.
- Make the polling opt-out mandatory and name its value: `0`, plus `null`/`nil` for nullable options. A language whose zero value already means "omitted" (Go) uses a separate boolean option instead.
- Require one startup log line, visible without debug logging, when polling is disabled.
- With polling disabled, retry a failed initial load on flag reads with a backoff from 5 to 60 seconds.

## Capabilities

### Modified Capabilities

- `flag-definition-loader`: one default interval, a 5-second floor, and a required, named opt-out.

## Impact

SDK behavior changes where the SDK diverged: `posthog-go`'s default drops from 5 minutes to 30 seconds, and `posthog-node`'s minimum rises from 100 ms to 5 seconds. Some values that used to poll now disable polling: `0` in posthog-node (it polled every 100 ms) and posthog-python (it polled continuously), and an explicit `nil` in posthog-ruby (it meant the 30-second default). Every server SDK that implements local evaluation gains the opt-out. `posthog-php` has no background poller and is unaffected.

## Non-goals

Does not change event-flush or request-timeout timers, quota or auth backoff, or manual refresh. Does not unify the option names or units across SDKs.
