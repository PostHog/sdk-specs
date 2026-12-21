## ADDED Requirements

### Requirement: Definition polling interval default and minimum

A server SDK that polls for local-evaluation flag definitions SHALL poll every 30 seconds when the caller omits the polling-interval option.

The minimum polling interval SHALL be 5 seconds. When the caller configures an interval below 5 seconds that is not the disabled setting from "Automatic definition polling can be disabled", the SDK SHALL poll every 5 seconds instead and SHALL log a warning that names the configured value and the 5-second minimum. The warning SHALL be logged once, when the option is applied, not on every poll, and SHALL be visible without debug logging. A negative interval is below the minimum, apart from the platform "infinite" duration allowed in "Automatic definition polling can be disabled". A configured interval of 5 seconds or more SHALL be used as given, except that an SDK whose timer cannot hold the configured delay MAY lower it to the longest delay the timer supports, logging a warning that names the configured value and the delay used. For example, JavaScript's `setTimeout` runs a delay above 2147483647 ms almost at once, so posthog-node lowers such an interval to 2147483647 ms.

An SDK that lets the caller compute each next poll delay (for example Go's `NextFeatureFlagsPollingTick`) SHALL apply the same 5-second minimum to each computed delay. It SHALL log the warning the first time it raises a computed delay, and not again for later delays. The disabled setting from "Automatic definition polling can be disabled" SHALL take precedence over the callback: while polling is disabled, the SDK SHALL NOT call it or schedule a poll from it.

The minimum applies to the recurring poll schedule. It SHALL NOT throttle an explicit manual refresh, and it does not change existing quota, auth or error backoff, which MAY wait longer than the configured interval.

Why: PostHog tracks definition polling per key and source, and polling more often than every few seconds adds load without making flags noticeably fresher. A floor that clamps with a warning, instead of rejecting the value, keeps a misconfigured SDK starting and evaluating flags.

#### Scenario: Omitted polling interval polls every 30 seconds
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** no flag definition polling interval is configured
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "29 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions

#### Scenario: An interval below the minimum is raised to 5 seconds with a warning
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the flag definition polling interval is "1 second"
- **AND** the SDK has finished its initial flag definition load
- **THEN** the SDK should log a warning that the flag definition polling interval was raised to 5 seconds
- **WHEN** the SDK clock advances by "4 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions

#### Scenario: A negative interval is raised to 5 seconds with a warning
- **GIVEN** the SDK's polling-interval option can hold a negative value
- **AND** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the flag definition polling interval is "-1 second"
- **AND** the SDK has finished its initial flag definition load
- **THEN** the SDK should log a warning that the flag definition polling interval was raised to 5 seconds
- **WHEN** the SDK clock advances by "4 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions

#### Scenario: A per-poll delay below the minimum is raised to 5 seconds
- **GIVEN** the SDK lets the caller compute each next poll delay
- **AND** the SDK is initialized with token "test-token", local evaluation enabled, and a delay callback that returns "1 second"
- **AND** the SDK has finished its initial flag definition load
- **THEN** the SDK should log a warning that the flag definition polling delay was raised to 5 seconds
- **WHEN** the SDK clock advances by "4 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions
- **WHEN** the SDK clock advances by "5 seconds"
- **THEN** the flag definition loader should request fresh definitions
- **AND** the SDK should have logged the polling delay warning only once

#### Scenario: The disabled setting takes precedence over a per-poll delay callback
- **GIVEN** the SDK lets the caller compute each next poll delay
- **AND** the SDK is initialized with token "test-token", local evaluation enabled, a delay callback that returns "10 seconds", and flag definition polling explicitly disabled
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "30 minutes"
- **THEN** the flag definition loader should not request fresh definitions
- **AND** the delay callback should not have been called

#### Scenario: An interval at or above the minimum is used as given
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the flag definition polling interval is "10 seconds"
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "9 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions
- **AND** the SDK should not log a flag definition polling interval warning

## MODIFIED Requirements

### Requirement: Automatic definition polling can be disabled

A server SDK that polls for local-evaluation flag definitions SHALL let the caller turn the recurring refresh off while keeping local evaluation. The SDK SHALL express it as an explicit disabled setting on the polling-interval configuration option, distinct from omitting the option: the value `0` disables polling, and where the option is nullable an explicit `null`, `nil` or `None` also disables it. Where the language cannot tell a zero value from an omitted option and the SDK already treats zero as "use the default" (for example a Go `time.Duration` field), the SDK SHALL keep zero as the default and SHALL instead offer a separate boolean option that disables polling. A negative value SHALL NOT be the disabled setting, except where the platform already has a standard negative "infinite" duration that the option accepted before as "never refresh", such as .NET's `Timeout.InfiniteTimeSpan`. That value SHALL keep disabling polling. Omitting the option SHALL keep the default interval, and an explicit positive interval SHALL follow "Definition polling interval default and minimum".

When polling is disabled, the loader SHALL still perform its initial definition load, SHALL still evaluate flags locally from the loaded definitions, and SHALL NOT schedule a recurring refresh timer or task. Disabling polling SHALL NOT disable local evaluation, clear loaded definitions, or force remote evaluation for flags the definitions can resolve.

The loaded definitions SHALL remain unchanged until the caller refreshes them through the SDK's manual refresh surface (for example `reloadFeatureFlags()`), which SHALL fetch fresh definitions as it does when polling is enabled. Keeping the definitions current is the caller's responsibility while polling is disabled. Once definitions have loaded, the SDK SHALL NOT compensate by refreshing on evaluation. The only refresh a flag read may start is the retry of a failed initial load described below.

When polling is disabled, the SDK SHALL log one line when the setting is applied, at a level that is visible without debug logging, saying that automatic polling is off and that definitions refresh only through the manual refresh surface. Definitions that never refresh are easy to miss otherwise, for example when an unset environment variable turns into the disabled value.

If no definitions have loaded successfully yet while polling is disabled, because the initial load failed, a flag read that needs local definitions SHALL retry the load, with a backoff. The SDK SHALL NOT start a retry while another load is in flight, or sooner than the backoff after the previous failed attempt. The backoff SHALL start at 5 seconds after the first failed attempt, double after each further failed attempt, and stop growing at 60 seconds. A read during the backoff SHALL NOT start a request and SHALL behave as it does when definitions are not loaded. The read that starts a retry MAY wait for it and evaluate with the definitions it loads, or MAY start it in the background and behave as it does when definitions are not loaded. An SDK that keeps definitions fetches off the flag read path, so a read never waits on a definitions request, SHOULD start retries in the background. Reads after a successful retry SHALL use its definitions. Once a load succeeds, flag reads SHALL NOT trigger loads again. A manual refresh is not limited by this backoff, and its success also ends the retries. Every failed attempt counts toward the backoff, including unauthorized, forbidden and quota-limited responses: the SDK SHALL keep retrying on reads at most once per backoff period rather than stop, so local evaluation recovers once the key or quota is fixed. This is still less traffic than an SDK with polling enabled, which keeps polling at its interval after those responses.

Why: the SDKs differed after a failed first load with polling off. Waiting gives the triggering read a local answer as soon as PostHog recovers, but blocks reads for up to the request timeout while it is down. Retrying in the background keeps reads fast during an outage, at the cost of one read that is not answered locally during recovery. Some retried on every flag read, which sent one blocking, billed definitions request per read during an outage. Others never retried until a manual refresh, which could leave local evaluation empty until a restart.

A failed refresh SHALL preserve the loader's existing failure behavior without scheduling a recurring timer that the disabled setting suppressed. Existing rules for preserving prior definitions on failure, conditional requests, quota or auth errors, and backoff apply unchanged to the refresh paths where the SDK already applies them. An explicit manual refresh surface that force-reloads definitions MAY bypass existing backoff.

This setting SHALL affect only definition polling. Other SDK timers, such as event-flush and request-timeout timers, SHALL be unaffected.

#### Scenario: Zero disables polling, where zero is the disabled setting
- **GIVEN** the SDK uses `0` as its disabled setting
- **AND** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the flag definition polling interval is "0 seconds"
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "30 minutes"
- **THEN** the flag definition loader should not request fresh definitions
- **AND** no flag definition refresh timer should be pending

#### Scenario: Disabled polling logs that definitions refresh only manually
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **THEN** the SDK should log that automatic flag definition polling is disabled

#### Scenario: A failed initial load is retried on reads with a backoff while polling is disabled
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** the mock server fails every flag definition request with status 503
- **AND** the initial flag definition load has failed
- **WHEN** a flag is read 20 times within "1 second"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "5 seconds" and a flag is read
- **THEN** the flag definition loader should request fresh definitions once
- **WHEN** the SDK clock advances by "5 seconds" and a flag is read
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "5 seconds" and a flag is read
- **THEN** the flag definition loader should request fresh definitions once

#### Scenario: A successful retry stops read-triggered loads
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** the initial flag definition load has failed
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the SDK clock advances by "5 seconds" and flag "beta-ui" is read
- **THEN** the flag definition loader should request fresh definitions once
- **WHEN** the retry has finished and flag "beta-ui" is read
- **THEN** the flag "beta-ui" should evaluate locally
- **WHEN** the SDK clock advances by "30 minutes" and flag "beta-ui" is read
- **THEN** the flag definition loader should not request fresh definitions

#### Scenario: Disabled polling still loads definitions once
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the SDK finishes its initial flag definition load
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** the flag "beta-ui" should evaluate locally without a remote feature flag evaluation request

#### Scenario: Disabled polling schedules no recurring refresh
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "30 minutes"
- **THEN** the flag definition loader should not request fresh definitions
- **AND** no flag definition refresh timer should be pending

#### Scenario: Manual refresh updates definitions while polling is disabled
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock server will return flag definitions:
  | key      | active | rollout |
  | beta-ui  | true   | 100     |
  | new-flag | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "new-flag"

#### Scenario: A failed manual refresh preserves definitions without starting a timer
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock server will fail the next flag definition request with status 503
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should still include flag "beta-ui"
- **AND** no flag definition refresh timer should be pending
