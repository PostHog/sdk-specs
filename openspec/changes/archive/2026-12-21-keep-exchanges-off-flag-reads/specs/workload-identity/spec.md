## ADDED Requirements

### Requirement: Flag reads do not wait for exchanges after the first

A definitions load that runs on the thread of the flag read that started it SHALL NOT wait for a token exchange once the client's first exchange has completed.

Some server SDKs load definitions from a flag read: the read that retries a failed initial load while polling is disabled (see "Automatic definition polling can be disabled" in `flag-definition-loader`), or a read that finds no definitions loaded. Such a load runs either on the thread of the flag read that started it, or on a background worker while the read returns.

For a load that runs on the thread of the flag read that started it, the SDK SHALL wait for an exchange only until the client's first exchange has completed, successfully or not. Before then, the load waits for the exchange in flight or runs the first one, as "One exchange at a time" requires, as it would wait for a first definitions load with a key. After the client's first exchange has completed, the load SHALL NOT wait for an exchange:

- When there is no valid cached token or the cached token is past its refresh point, the SDK SHALL start an exchange in the background, unless an exchange is in flight or it is before a failed exchange's retry time (see "Exchange retry timing").
- When an exchange is in flight, the load SHALL NOT wait for it.
- The SDK SHALL send the request with the cached token while it is valid, and otherwise SHALL skip the request as "Definitions requests carry the workload token" requires.
- On a `401`, the SDK SHALL take the steps of "Unauthorized definitions responses", except that in steps 2 and 5 it SHALL NOT wait for the exchange and SHALL NOT send the request again. Step 2 still drops the rejected token. Step 5 still drops the rejected token, starts the 5-minute window, and starts its exchange, in the background. The next load uses the new token.

An exchange started in the background SHALL be reported as any exchange is (see "A failed exchange never stops flag evaluation" and "Exchange callback"), and SHALL be the one exchange in flight: a poll refresh or manual refresh that needs a token SHALL wait for it.

A load that a flag read hands to a background worker follows the rules for poll refreshes: it MAY wait for exchanges, and after a `401` it sends the request again as "Unauthorized definitions responses" requires. The read SHALL NOT wait for that load once the client's initial definition load has finished. Poll refreshes and manual refreshes keep the rules of the other requirements. This requirement does not change when a flag read waits for a load it did not start, such as the initial load.

Why: under the other requirements alone, a load on the flag read's thread would make the read wait for each refresh and retry exchange, and for the exchange after a `401`, each bounded only by the exchange timeout. "Capture and remote flag evaluation keep the project token" keeps remote evaluation from waiting on an exchange for the same reason. The first exchange is the exception: before it, the client has no token, and a load could only skip its request. The cost: after a `401`, a load on the read's thread does not load until the next load uses the new token. A background worker holds no read up, so it has no reason to skip the request or leave it unsent.

Reference: posthog-go `origin/main` `099e8dece1` loads on a background worker (`featureflags.go`: a read waits for the initial load at `:2154`, and `retryFailedLoad` only signals the poller goroutine, which waits for the exchange, sends the request, and sends it again after a `401`). posthog-python PostHog/posthog-python#1397 loads on the read's thread (`posthog/workload_identity.py`, `send(request, wait=False)`). Covering tests there: `test_a_read_with_polling_off_does_not_wait_for_an_exchange_retry`, `test_a_401_on_a_read_with_polling_off_is_not_sent_again` and `test_a_poll_still_waits_for_an_exchange_retry`.

#### Scenario: A flag read does not wait for an exchange retry
- **GIVEN** the SDK runs a load that a flag read starts on that read's thread
- **AND** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** flag definition polling is explicitly disabled
- **AND** the mock token endpoint will answer the next exchange with status 429, no error code, and header "Retry-After" set to "1"
- **AND** the initial flag definition load has failed
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds after a delay of "2 seconds"
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the SDK clock advances by "5 seconds" and flag "beta-ui" is read
- **THEN** the flag read should return before the token exchange completes
- **AND** the flag definition loader should not request fresh definitions
- **WHEN** the token exchange has finished
- **THEN** the mock server should receive 2 token exchange requests
- **AND** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "60 seconds" and flag "beta-ui" is read
- **THEN** the flag definition loader should request fresh definitions once
- **AND** the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
- **WHEN** the retry has finished and flag "beta-ui" is read
- **THEN** the flag "beta-ui" should evaluate locally

#### Scenario: A 401 on a load that a flag read starts is not sent again
- **GIVEN** the SDK runs a load that a flag read starts on that read's thread
- **AND** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** flag definition polling is explicitly disabled
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the mock server will fail the next flag definition request with status 403
- **AND** the initial flag definition load has failed
- **AND** the mock token endpoint will issue workload token "workload-token-2" expiring in 3600 seconds after a delay of "2 seconds"
- **AND** the mock server will fail the next flag definition request with status 401
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the SDK clock advances by "5 seconds" and flag "beta-ui" is read
- **THEN** the flag read should return before the token exchange completes
- **AND** the flag definition loader should request fresh definitions once
- **AND** the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
- **WHEN** the token exchange has finished
- **THEN** the mock server should receive 2 token exchange requests
- **AND** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "60 seconds" and flag "beta-ui" is read
- **THEN** the flag definition loader should request fresh definitions once
- **AND** the last flag definitions request header "Authorization" should equal "Bearer workload-token-2"
- **WHEN** the retry has finished and flag "beta-ui" is read
- **THEN** the flag "beta-ui" should evaluate locally

## MODIFIED Requirements

### Requirement: One exchange at a time

The SDK SHALL run at most one exchange at a time per client. A caller that needs a token while an exchange is in flight SHALL wait for that exchange and use its result, success or failure, rather than start another. This holds for poll refreshes, manual refreshes, and the exchange after a `401`. A load that runs on the thread of the flag read that started it, after the client's first exchange has completed, SHALL NOT wait (see "Flag reads do not wait for exchanges after the first"); an exchange it starts is still the one exchange at a time.

Because every waiter shares the exchange, each exchange attempt, including the call to the token source and the token request, SHALL be bounded by a timeout the SDK chooses. A source that times out fails with `subject_token_unavailable`. A token request that times out fails with `network_error`.

#### Scenario: Concurrent refreshes share one exchange
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds after a delay of "2 seconds"
- **WHEN** two flag definition loader refreshes start at the same time
- **THEN** the mock server should receive 1 token exchange request
- **AND** every flag definitions request header "Authorization" should equal "Bearer workload-token-1"

### Requirement: Unauthorized definitions responses

When a definitions request sent with a workload token gets a `401`, the SDK SHALL take the first of these steps that applies. "The rejected token" is the token that request carried. For a load that runs on the thread of the flag read that started it, steps 2 and 5 change as "Flag reads do not wait for exchanges after the first" requires.

1. The cached token is valid and is not the rejected token. The SDK SHALL send the request once more with the cached token, and SHALL NOT exchange because of this `401`.
2. An exchange is in flight. The SDK SHALL drop the rejected token if it is still the cached token, wait for that exchange (see "One exchange at a time"), and, if it succeeds, send the request once more with the new token.
3. The SDK started an exchange because of a `401` less than 5 minutes ago. The SDK SHALL NOT exchange and SHALL NOT send the request again. It SHALL keep the cached token, the rejected token included, and SHALL keep sending it on definitions requests while it is valid.
4. It is before the retry time of a failed exchange (see "Exchange retry timing"). The SDK SHALL drop the rejected token, and SHALL NOT exchange or send the request again.
5. Otherwise, the SDK SHALL drop the rejected token, record the current time as the start of the 5-minute window, exchange once, and, if the exchange succeeds, send the request once more with the new token.

Only step 5 starts the 5-minute window. The window starts when that exchange starts, whether it succeeds or fails. Steps 1 to 4 SHALL NOT start or extend it. An exchange the SDK starts for any other reason, such as the refresh point, SHALL NOT start it and is not limited by it.

The SDK SHALL drop a cached token because of a `401` only in steps 2, 4 and 5. Only step 5 starts an exchange because of a `401`, so a `401` causes at most one exchange every 5 minutes. A flags service that rejects every token costs one exchange every 5 minutes, plus the exchanges the SDK makes anyway at the refresh point and at retry times. Steps 2 and 4 add no exchange: in step 2 one is already running, and in step 4 the cached token is past its refresh point, so the exchange at the retry time is already due.

If the exchange in step 2 or 5 fails, the SDK SHALL NOT send the request again, and the failed exchange follows "A failed exchange never stops flag evaluation". If the request the SDK sent again gets a `401` too, the SDK SHALL keep the cached token, SHALL NOT exchange, and SHALL NOT apply these steps again for that refresh. After step 5 that token was issued inside the window, so a later `401` on it falls under step 3 until the window ends. In steps 3 and 4, and after a second `401`, the SDK SHALL report the failure as `flag-definition-loader` reports an authorization failure. When the exchange in step 2 or 5 fails, the SDK SHALL report that exchange error instead, as "A failed exchange never stops flag evaluation" requires, and SHALL NOT report the `401` as an authorization failure.

A `401` on a request sent with a workload token SHALL NOT by itself clear loaded definitions, stop background polling, or change the polling schedule. The SDK has no token timer, so a later poll is the only way it exchanges again once the 5-minute window has ended or a retry time is reached.

#### Scenario: A rejected token is replaced and the request retried once
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the flag definition loader has refreshed once
- **AND** the mock server will fail the next flag definition request with status 401
- **AND** the mock token endpoint will issue workload token "workload-token-2" expiring in 3600 seconds
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** the mock server should receive 2 token exchange requests
- **AND** the last two flag definitions requests should carry "Bearer workload-token-1" and then "Bearer workload-token-2"
- **AND** local feature flag definitions should include flag "beta-ui"

#### Scenario: A flags service that rejects every token costs one exchange every 5 minutes
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **AND** the flag definition loader has refreshed once
- **AND** the mock token endpoint will issue workload token "workload-token-2" expiring in 3600 seconds
- **AND** the mock server will fail every flag definition request with status 401
- **WHEN** the flag definition loader refreshes
- **THEN** this refresh should send exactly 2 flag definitions requests
- **AND** the last two flag definitions requests should carry "Bearer workload-token-1" and then "Bearer workload-token-2"
- **AND** the mock server should receive 2 token exchange requests
- **AND** local feature flag definitions should still include flag "beta-ui"
- **AND** the refresh should not throw
- **WHEN** the SDK clock advances by "1 minute"
- **AND** the flag definition loader refreshes
- **THEN** this refresh should send exactly 1 flag definitions requests
- **AND** the last flag definitions request header "Authorization" should equal "Bearer workload-token-2"
- **AND** the mock server should receive 2 token exchange requests
- **WHEN** the SDK clock advances by "1 minute"
- **AND** the flag definition loader refreshes
- **THEN** this refresh should send exactly 1 flag definitions requests
- **AND** the mock server should receive 2 token exchange requests
- **GIVEN** the mock token endpoint will issue workload token "workload-token-3" expiring in 3600 seconds
- **WHEN** the SDK clock advances by "3 minutes"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 3 token exchange requests
- **AND** the last two flag definitions requests should carry "Bearer workload-token-2" and then "Bearer workload-token-3"

#### Scenario: A 401 while an exchange retry is pending does not start the 5-minute window
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the flag definition loader has refreshed once
- **AND** the mock token endpoint will answer the next exchange with status 429, no error code, and header "Retry-After" set to "30"
- **AND** the mock server will fail the next flag definition request with status 401
- **WHEN** the SDK clock advances by "50 minutes"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 2 token exchange requests
- **AND** this refresh should send exactly 1 flag definitions requests
- **AND** the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
- **WHEN** the SDK clock advances by "10 seconds"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 2 token exchange requests
- **AND** this refresh should send exactly 0 flag definitions requests
- **GIVEN** the mock token endpoint will issue workload tokens "workload-token-2" and then "workload-token-3" expiring in 3600 seconds
- **AND** the mock server will fail the next flag definition request with status 401
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the SDK clock advances by "20 seconds"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 4 token exchange requests
- **AND** the last two flag definitions requests should carry "Bearer workload-token-2" and then "Bearer workload-token-3"
- **AND** local feature flag definitions should include flag "beta-ui"
