## Why

`workload-identity` models definition loads at poll refreshes and manual refreshes. Some server SDKs also load from a flag read: the read that retries a failed initial load with polling off (see "Automatic definition polling can be disabled" in `flag-definition-loader`), and, in posthog-python, the read that finds no definitions loaded. In posthog-python those loads run on the caller's thread; posthog-go hands its retry to a background worker.

Read literally, the spec makes such a read wait for any exchange in flight ("One exchange at a time") and run the refresh, retry and post-`401` exchanges itself ("Unauthorized definitions responses", steps 2 and 5). Each wait is bounded only by the exchange timeout, so with posthog-python's 10-second timeout a flag read could block for up to 10 seconds per exchange. The spec already keeps remote `/flags` evaluation from waiting on an exchange ("Capture and remote flag evaluation keep the project token"); local evaluation had no such rule.

posthog-go already keeps reads from waiting: a read waits for the initial load, and later read-triggered retries run on the poller goroutine, where waiting for an exchange or sending a request again holds no read up. posthog-python (PostHog/posthog-python#1397) loads on the read's thread and skips the waits instead. This change allows both.

## What Changes

- **New requirement "Flag reads do not wait for exchanges after the first".** A load that runs on the thread of the flag read that started it waits for an exchange only until the client's first exchange has completed, successfully or not. After that:
  - A due exchange starts in the background, never before a failed exchange's retry time, and an exchange in flight is not waited for.
  - The request goes out with the cached token while it is valid, and is skipped otherwise.
  - On a `401`, steps 2 and 5 of "Unauthorized definitions responses" don't wait and don't send the request again. Step 5 still drops the rejected token, starts the 5-minute window and starts its exchange, in the background.
  - A background exchange is reported like any exchange, is the one exchange at a time, and a poll or manual refresh waits for it.
  - A load that a read hands to a background worker follows the poll refresh rules instead, and the read does not wait for it.
- **"One exchange at a time"**: the "SHALL wait" rule now names the new requirement as its exception.
- **"Unauthorized definitions responses"**: steps 2 and 5 name the new requirement as their exception for loads on a flag read's thread.

Poll refreshes and manual refreshes are unchanged.

## Reference mapping

- posthog-go `origin/main` `099e8dece1`: `featureflags.go:2154` waits on `firstFeatureFlagRequestFinished` before a read, and `retryFailedLoad` (called from the read) only signals `poller.loadRetry`, which the poller goroutine serves (`:1057`). That goroutine waits for the exchange and sends the request again after a `401`, as a poll does. A read waits only for the initial load. posthog-go conforms as an SDK that loads on a background worker, and the two scenarios don't apply to it.
- posthog-python PostHog/posthog-python#1397, `posthog/workload_identity.py`: `send(request, wait=False)` for loads on the read's thread, and `_access_token` starts the exchange on its own thread once `_exchanged` is set. Tests: `test_a_read_with_polling_off_does_not_wait_for_an_exchange_retry`, `test_a_401_on_a_read_with_polling_off_is_not_sent_again`, `test_a_poll_still_waits_for_an_exchange_retry`.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `workload-identity`: adds "Flag reads do not wait for exchanges after the first"; modifies "One exchange at a time" and "Unauthorized definitions responses".

## Impact

- posthog-go: no change.
- posthog-python: PostHog/posthog-python#1397 conforms; it drops this item from its divergences.
- Other server SDKs that add workload identity and load from flag reads (posthog-node, posthog-ruby, posthog-php, posthog-dotnet, posthog-java) follow the new requirement.
- Acceptance: two scenarios added to `acceptance/private/workload-identity.feature`. Three of their steps are not bound by an adapter yet.
