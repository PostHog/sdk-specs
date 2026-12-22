@private @canonical_behavior @acceptance @flag_definition_loader @server
Feature: Flag Definition Loader
  Acceptance tests for the canonical flag definition loader behavior across PostHog SDKs.

  Background:
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset

  Scenario: Loader fetches and caches local evaluation definitions
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And the mock server will return flag definitions:
      | key     | active | rollout |
      | beta-ui | true   | 100     |
    When the flag definition loader refreshes
    Then local feature flag definitions should include flag "beta-ui"
    And the definition cache should be marked fresh

  Scenario: Loader keeps stale definitions when refresh fails
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And local feature flag definitions include flag "beta-ui"
    And the mock server will fail the next flag definition request with status 503
    When the flag definition loader refreshes
    Then local feature flag definitions should still include flag "beta-ui"
    And the SDK should record a flag definition refresh warning

  Scenario: Loader refreshes after polling interval
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And the flag definition polling interval is "30 seconds"
    When the SDK clock advances by "30 seconds"
    Then the flag definition loader should request fresh definitions

  Scenario: Omitted polling interval polls every 30 seconds
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And no flag definition polling interval is configured
    And the SDK has finished its initial flag definition load
    When the SDK clock advances by "29 seconds"
    Then the flag definition loader should not request fresh definitions
    When the SDK clock advances by "1 second"
    Then the flag definition loader should request fresh definitions

  Scenario: An interval below the minimum is raised to 5 seconds with a warning
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And the flag definition polling interval is "1 second"
    And the SDK has finished its initial flag definition load
    Then the SDK should log a warning that the flag definition polling interval was raised to 5 seconds
    When the SDK clock advances by "4 seconds"
    Then the flag definition loader should not request fresh definitions
    When the SDK clock advances by "1 second"
    Then the flag definition loader should request fresh definitions

  Scenario: A negative interval is raised to 5 seconds with a warning
    Given the SDK's polling-interval option can hold a negative value
    And the SDK is initialized with token "test-token" and local evaluation enabled
    And the flag definition polling interval is "-1 second"
    And the SDK has finished its initial flag definition load
    Then the SDK should log a warning that the flag definition polling interval was raised to 5 seconds
    When the SDK clock advances by "4 seconds"
    Then the flag definition loader should not request fresh definitions
    When the SDK clock advances by "1 second"
    Then the flag definition loader should request fresh definitions

  Scenario: An interval at or above the minimum is used as given
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And the flag definition polling interval is "10 seconds"
    And the SDK has finished its initial flag definition load
    When the SDK clock advances by "9 seconds"
    Then the flag definition loader should not request fresh definitions
    When the SDK clock advances by "1 second"
    Then the flag definition loader should request fresh definitions
    And the SDK should not log a flag definition polling interval warning

  Scenario: A per-poll delay below the minimum is raised to 5 seconds
    Given the SDK lets the caller compute each next poll delay
    And the SDK is initialized with token "test-token", local evaluation enabled, and a delay callback that returns "1 second"
    And the SDK has finished its initial flag definition load
    Then the SDK should log a warning that the flag definition polling delay was raised to 5 seconds
    When the SDK clock advances by "4 seconds"
    Then the flag definition loader should not request fresh definitions
    When the SDK clock advances by "1 second"
    Then the flag definition loader should request fresh definitions
    When the SDK clock advances by "5 seconds"
    Then the flag definition loader should request fresh definitions
    And the SDK should have logged the polling delay warning only once

  Scenario: The disabled setting takes precedence over a per-poll delay callback
    Given the SDK lets the caller compute each next poll delay
    And the SDK is initialized with token "test-token", local evaluation enabled, a delay callback that returns "10 seconds", and flag definition polling explicitly disabled
    And the SDK has finished its initial flag definition load
    When the SDK clock advances by "30 minutes"
    Then the flag definition loader should not request fresh definitions
    And the delay callback should not have been called

  Scenario: Zero disables polling, where zero is the disabled setting
    Given the SDK uses `0` as its disabled setting
    And the SDK is initialized with token "test-token" and local evaluation enabled
    And the flag definition polling interval is "0 seconds"
    And the SDK has finished its initial flag definition load
    When the SDK clock advances by "30 minutes"
    Then the flag definition loader should not request fresh definitions
    And no flag definition refresh timer should be pending

  Scenario: Disabled polling schedules no recurring refresh
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And flag definition polling is explicitly disabled
    And the SDK has finished its initial flag definition load
    When the SDK clock advances by "30 minutes"
    Then the flag definition loader should not request fresh definitions
    And no flag definition refresh timer should be pending

  Scenario: Disabled polling still loads definitions once
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And flag definition polling is explicitly disabled
    And the mock server will return flag definitions:
    | key     | active | rollout |
    | beta-ui | true   | 100     |
    When the SDK finishes its initial flag definition load
    Then local feature flag definitions should include flag "beta-ui"
    And the flag "beta-ui" should evaluate locally without a remote feature flag evaluation request

  Scenario: Manual refresh updates definitions while polling is disabled
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And flag definition polling is explicitly disabled
    And local feature flag definitions include flag "beta-ui"
    And the mock server will return flag definitions:
    | key      | active | rollout |
    | beta-ui  | true   | 100     |
    | new-flag | true   | 100     |
    When the flag definition loader refreshes
    Then local feature flag definitions should include flag "new-flag"

  Scenario: A failed manual refresh preserves definitions without starting a timer
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And flag definition polling is explicitly disabled
    And local feature flag definitions include flag "beta-ui"
    And the mock server will fail the next flag definition request with status 503
    When the flag definition loader refreshes
    Then local feature flag definitions should still include flag "beta-ui"
    And no flag definition refresh timer should be pending

  Scenario: Disabled polling logs that definitions refresh only manually
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And flag definition polling is explicitly disabled
    Then the SDK should log that automatic flag definition polling is disabled

  Scenario: A failed initial load is retried on reads with a backoff while polling is disabled
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And flag definition polling is explicitly disabled
    And the mock server fails every flag definition request with status 503
    And the initial flag definition load has failed
    When a flag is read 20 times within "1 second"
    Then the flag definition loader should not request fresh definitions
    When the SDK clock advances by "5 seconds" and a flag is read
    Then the flag definition loader should request fresh definitions once
    When the SDK clock advances by "5 seconds" and a flag is read
    Then the flag definition loader should not request fresh definitions
    When the SDK clock advances by "5 seconds" and a flag is read
    Then the flag definition loader should request fresh definitions once

  Scenario: A successful retry stops read-triggered loads
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And flag definition polling is explicitly disabled
    And the initial flag definition load has failed
    And the mock server will return flag definitions:
    | key     | active | rollout |
    | beta-ui | true   | 100     |
    When the SDK clock advances by "5 seconds" and flag "beta-ui" is read
    Then the flag definition loader should request fresh definitions once
    When the retry has finished and flag "beta-ui" is read
    Then the flag "beta-ui" should evaluate locally
    When the SDK clock advances by "30 minutes" and flag "beta-ui" is read
    Then the flag definition loader should not request fresh definitions

  Scenario: Sync provider results are used where supported
    Given the SDK is initialized with token "test-token", local evaluation enabled, and a synchronous external flag definition cache provider
    And the synchronous cache provider fetch-decision operation returns false
    And the synchronous cache provider returns cached flag definitions:
      | key     | active | rollout |
      | beta-ui | true   | 100     |
    When the flag definition loader refreshes
    Then local feature flag definitions should include flag "beta-ui"
    And no direct flag definition API request should be sent

  Scenario: Loader stores definitions after this instance fetches
    Given the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
    And the cache provider fetch-decision operation returns true
    And the mock server will return flag definitions:
      | key     | active | rollout |
      | beta-ui | true   | 100     |
    When the flag definition loader refreshes
    Then local feature flag definitions should include flag "beta-ui"
    And the cache provider should receive flag definition cache data containing flags, group type mapping, cohorts, and the snapshot matching version (legacy when omitted)

  Scenario: Async provider results are awaited where supported
    Given the SDK is initialized with token "test-token", local evaluation enabled, and an async external flag definition cache provider
    And the async cache provider fetch-decision operation resolves false
    And the async cache provider resolves cached flag definitions:
      | key     | active | rollout |
      | beta-ui | true   | 100     |
    When the flag definition loader refreshes
    Then the loader should wait for the async provider results before completing the refresh
    And local feature flag definitions should include flag "beta-ui"
    And no direct flag definition API request should be sent

  Scenario: Provider read failures preserve previously loaded definitions
    Given the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
    And local feature flag definitions include flag "beta-ui"
    And the cache provider fetch-decision operation returns false
    And the cache provider read operation fails
    When the flag definition loader refreshes
    Then local feature flag definitions should still include flag "beta-ui"
    And the SDK should record a flag definition cache warning
    And the refresh should not throw

  Scenario: Provider fetch-decision failures fail safe to direct fetch
    Given the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
    And the cache provider fetch-decision operation fails
    And the mock server will return flag definitions:
      | key     | active | rollout |
      | beta-ui | true   | 100     |
    When the flag definition loader refreshes
    Then a direct flag definition API request should be sent
    And local feature flag definitions should include flag "beta-ui"
    And the SDK should record a flag definition cache warning

  Scenario: Provider shutdown is invoked and isolated from SDK shutdown
    Given the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
    And the cache provider shutdown operation fails
    When shutdown is called
    Then the cache provider shutdown operation should have been called
    And shutdown should not throw because of the cache provider failure
    And the SDK should record a flag definition cache warning

  Scenario: Keyless consumer reads the shared cache without a decision or a fetch
    Given the SDK is initialized with token "test-token", local evaluation enabled, an external flag definition cache provider, and no privileged local evaluation auth
    And the cache provider returns cached flag definitions:
      | key     | active | rollout |
      | beta-ui | true   | 100     |
    When the flag definition loader refreshes
    Then local feature flag definitions should include flag "beta-ui"
    And the cache provider fetch-decision operation should not have been called
    And the cache provider should not receive flag definition cache data
    And no direct flag definition API request should be sent

  Scenario: Keyless cache miss is not reported as an auth failure
    Given the SDK is initialized with token "test-token", local evaluation enabled, an external flag definition cache provider, and no privileged local evaluation auth
    And local feature flag definitions include flag "beta-ui"
    And the cache provider read operation returns no cached data
    When the flag definition loader refreshes
    Then local feature flag definitions should still include flag "beta-ui"
    And no direct flag definition API request should be sent
    And the SDK should not record a flag definition authorization error
    And the refresh should not throw

  # In version columns, omitted removes the top-level field from the response.
  Scenario Outline: Loader reads the matching selector from the definitions envelope
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And the mock server will return this flag definitions response:
      """json
      {
        "flags": [{
          "id": 1,
          "key": "versioned",
          "name": "Versioned",
          "active": true,
          "version": 2,
          "filters": {"groups": [{
            "properties": [{"key": "plan", "type": "person", "operator": "exact", "value": false}],
            "rollout_percentage": 100
          }]}
        }],
        "group_type_mapping": {"0": "company"},
        "cohorts": {},
        "property_matching_version": 2
      }
      """
    And that response has top-level "property_matching_version" <version>
    When the flag definition loader refreshes
    Then the loaded snapshot should retain flags group type mapping cohorts and matching semantics selected by <version>
    When local feature flag "versioned" is evaluated with person property "plan" equal to "banana"
    Then the local evaluation result should be <matches>
    And no remote feature flag evaluation request should have been sent
    And individual flag version 2 should not override the top-level matching selector

    Examples:
      | version | matches |
      | omitted | true    |
      | 1       | true    |
      | 2       | false   |

  Scenario Outline: Version-only reloads replace evaluated results in both directions
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And the SDK supports definition refresh through <source>
    And loaded definitions with top-level "property_matching_version" 1 include flag "versioned" matching person property "plan" with operator "exact" and value false
    And local feature flag "versioned" has already evaluated to true for person property "plan" equal to "banana"
    When otherwise identical definitions with top-level "property_matching_version" 2 are loaded through <source>
    And local feature flag "versioned" is evaluated again for the same identity and property context
    Then the local evaluation result should be false
    When otherwise identical definitions with top-level "property_matching_version" 1 are loaded through <source>
    And local feature flag "versioned" is evaluated again for the same identity and property context
    Then the local evaluation result should be true
    And every flag definition and individual flag version should have remained unchanged during both reloads
    And no remote feature flag evaluation request should have been sent

    Examples:
      | source                       |
      | a direct API response        |
      | synchronous cache hydration  |
      | asynchronous cache hydration |

  Scenario Outline: A fresh snapshot without a matching version resets previous v2
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And the SDK supports definition refresh through <source>
    And loaded definitions with top-level "property_matching_version" 2 include flag "versioned" matching person property "plan" with operator "exact" and value false
    And local feature flag "versioned" has already evaluated to false for person property "plan" equal to "banana"
    When otherwise identical definitions omitting top-level "property_matching_version" are loaded through <source>
    And local feature flag "versioned" is evaluated again for the same identity and property context
    Then the local evaluation result should be true
    And the loaded snapshot should use legacy matching
    And loading should not throw
    And no remote feature flag evaluation request should have been sent

    Examples:
      | source                       |
      | a direct API response        |
      | synchronous cache hydration  |
      | asynchronous cache hydration |

  Scenario Outline: Failed and non-modified refreshes preserve definitions with their matching version
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And loaded definitions with top-level "property_matching_version" <version> and ETag "current" include flag "versioned" matching person property "plan" with operator "exact" and value false
    And the mock server will respond to the next flag definition request with status <status> and no definition body
    When the flag definition loader refreshes
    Then the prior flags group mapping cohorts and matching selector should remain unchanged
    When local feature flag "versioned" is evaluated with person property "plan" equal to "banana"
    Then the local evaluation result should be <matches>
    And no remote feature flag evaluation request should have been sent

    Examples:
      | version | status | matches |
      | 1       | 503    | true    |
      | 2       | 503    | false   |
      | 1       | 304    | true    |
      | 2       | 304    | false   |

  Scenario: A 304 may update the ETag without resetting the matching version
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And the SDK supports conditional flag definition requests
    And loaded definitions with top-level "property_matching_version" 2 and ETag "current" include flag "versioned" matching person property "plan" with operator "exact" and value false
    And the mock server will return status 304 with ETag "next" and no definition body
    When the flag definition loader refreshes
    Then the definition request should include If-None-Match "current"
    And the loader may retain ETag "current" or update it to "next"
    And the loaded matching selector should remain 2
    When local feature flag "versioned" is evaluated with person property "plan" equal to "banana"
    Then the local evaluation result should be false
    And no remote feature flag evaluation request should have been sent

  Scenario Outline: Unavailable provider data preserves the existing matching snapshot
    Given the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
    And loaded definitions with top-level "property_matching_version" 2 include flag "versioned" matching person property "plan" with operator "exact" and value false
    And the cache provider fetch-decision operation returns false
    And the provider read <outcome>
    When the flag definition loader refreshes
    Then the prior flags group mapping cohorts and matching selector should remain unchanged
    When local feature flag "versioned" is evaluated with person property "plan" equal to "banana"
    Then the local evaluation result should be false
    And the refresh should not throw
    And no remote feature flag evaluation request should have been sent

    Examples:
      | outcome                |
      | returns no cached data |
      | fails                  |
      | returns malformed data |
      | times out              |

  Scenario Outline: Supported definition stores round trip the complete versioned snapshot
    Given the SDK supports <store> for flag definition snapshots
    And the SDK is initialized with token "test-token" and local evaluation enabled
    And a fetched snapshot has top-level "property_matching_version" <version>
    And the snapshot contains a person flag a company group flag and a cohort flag requiring membership in dynamic cohort "42"
    And its group type mapping maps index 0 to "company"
    And cohort "42" is an AND group referencing cohort "43" whose OR group contains one person property leaf
    And all three flags have one effective property condition comparing "plan" with false using operator "exact" at 100 percent rollout
    When the fetched snapshot is serialized into <store>
    And another SDK instance hydrates that snapshot from <store> without a direct definition API request
    Then flags group type mapping cohorts and matching semantics selected by <version> should survive together
    When the second instance evaluates those flags for person property "plan" equal to "banana" and company "acme" with group property "plan" equal to "banana"
    Then each local evaluation result should be <matches>
    And no remote feature flag evaluation request should have been sent

    Examples:
      | store                          | version | matches |
      | a synchronous cache provider   | omitted | true    |
      | a synchronous cache provider   | 1       | true    |
      | a synchronous cache provider   | 2       | false   |
      | an asynchronous cache provider | omitted | true    |
      | an asynchronous cache provider | 1       | true    |
      | an asynchronous cache provider | 2       | false   |
      | an on-disk definition cache    | omitted | true    |
      | an on-disk definition cache    | 1       | true    |
      | an on-disk definition cache    | 2       | false   |
      | a database definition store    | omitted | true    |
      | a database definition store    | 1       | true    |
      | a database definition store    | 2       | false   |

  Scenario: Provider store failure leaves the fresh matching snapshot usable
    Given the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
    And loaded definitions with top-level "property_matching_version" 1 include flag "versioned" matching person property "plan" with operator "exact" and value false
    And the cache provider fetch-decision operation returns true
    And the mock server will return otherwise identical definitions with top-level "property_matching_version" 2
    And the provider store operation fails
    When the flag definition loader refreshes
    And local feature flag "versioned" is evaluated with person property "plan" equal to "banana"
    Then the local evaluation result should be false
    And the loaded matching selector should be 2
    And no remote feature flag evaluation request should have been sent
    And the SDK should record a flag definition cache warning
    And the refresh should not throw

  Scenario: Explicit clearing cannot leak v2 into a later older snapshot
    Given the SDK is initialized with token "test-token" and local evaluation enabled
    And loaded definitions with top-level "property_matching_version" 2 include flag "versioned" matching person property "plan" with operator "exact" and value false
    When the flag definition loader is explicitly cleared
    Then local feature flag definitions and their associated matching state should be cleared
    When the loader loads otherwise identical definitions omitting top-level "property_matching_version"
    And local feature flag "versioned" is evaluated with person property "plan" equal to "banana"
    Then the local evaluation result should be true
    And no remote feature flag evaluation request should have been sent

  # Config version 2 entries in shared caches (flag-rules-v2-local-evaluation)
  # "legacy-banner", "layout-preview" and "future-config-version" are the entries of the
  # contract's mixed feed in flag-rules-v2-local-evaluation.feature. Both "legacy-banner"
  # and "layout-preview" are true for person property "plan" equal to "pro".

  @requires:feature_flags_local_evaluation_v2
  Scenario: The shared cache keeps config version 2 entries out of flags
    Given the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
    And the cache provider fetch-decision operation returns true
    And the mock server will return v=2 flag definitions with config version 1 flag "legacy-banner", config version 2 flag "layout-preview" and config version 3 flag "future-config-version"
    When the flag definition loader refreshes
    Then the cache provider should receive flag definition cache data whose "flags" field holds only "legacy-banner"
    And the cache data's "flags_v2" field should hold "layout-preview" and then "future-config-version"
    And the cache data should hold group type mapping, cohorts, minimal flag-called events and the matching version as before

  # For every SDK release that does not request v=2, including one that already has the
  # config version 2 evaluator: it reads only flags.
  @excludes:feature_flags_local_evaluation_v2
  Scenario: An SDK that does not request the version 2 feed reads only flags from the shared cache
    Given the SDK is initialized with token "test-token", local evaluation enabled, and a synchronous external flag definition cache provider
    And the synchronous cache provider fetch-decision operation returns false
    And the synchronous cache provider returns cached data with config version 1 flag "legacy-banner" in "flags" and config version 2 flag "layout-preview" in "flags_v2"
    When the flag definition loader refreshes
    Then local feature flag definitions should include flag "legacy-banner"
    And local feature flag definitions should not include flag "layout-preview"
    And no direct flag definition API request should be sent

  @requires:feature_flags_local_evaluation_v2
  Scenario: An SDK that requests the version 2 feed reads both fields from the shared cache
    Given the SDK is initialized with token "test-token", local evaluation enabled, and a synchronous external flag definition cache provider
    And the synchronous cache provider fetch-decision operation returns false
    And the synchronous cache provider returns cached data with config version 1 flag "legacy-banner" in "flags" and config version 2 flag "layout-preview" in "flags_v2"
    When the flag definition loader refreshes
    Then local feature flag definitions should include flag "legacy-banner"
    And local feature flag definitions should include flag "layout-preview"
    When local feature flag "legacy-banner" is evaluated with person property "plan" equal to "pro"
    Then the local evaluation result should be true
    When local feature flag "layout-preview" is evaluated with person property "plan" equal to "pro"
    Then the local evaluation result should be true
    And no direct flag definition API request should be sent
    And no remote feature flag evaluation request should have been sent

  Scenario: Workload identity loads definitions without a personal API key, where supported
    Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
    And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
    And the mock server will return flag definitions:
      | key     | active | rollout |
      | beta-ui | true   | 100     |
    When the flag definition loader refreshes
    Then local feature flag definitions should include flag "beta-ui"
    And the flag definitions request header "Authorization" should equal "Bearer workload-token-1"

  Scenario: A failed exchange keeps the loaded definitions, where supported
    Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
    And local feature flag definitions include flag "beta-ui"
    And the mock token endpoint will refuse every exchange with status 400 and error code "workload_no_matching_policy"
    When the SDK clock advances by "2 hours"
    And the flag definition loader refreshes
    Then local feature flag definitions should still include flag "beta-ui"
    And the SDK should not record a flag definition authorization error
    And the refresh should not throw

  Scenario: Workload identity fetches and stores only when this instance fetches, where supported
    Given the SDK is initialized with token "test-token", local evaluation enabled, an external flag definition cache provider, and workload identity for project "12345" with a file token source
    And the cache provider fetch-decision operation returns true
    And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
    And the mock server will return flag definitions:
      | key     | active | rollout |
      | beta-ui | true   | 100     |
    When the flag definition loader refreshes
    Then the flag definitions request header "Authorization" should equal "Bearer workload-token-1"
    And local feature flag definitions should include flag "beta-ui"
    And the cache provider should receive flag definition cache data containing flags, group type mapping, cohorts, and the snapshot matching version (legacy when omitted)

  Scenario: Workload identity reading the shared cache makes no exchange, where supported
    Given the SDK is initialized with token "test-token", local evaluation enabled, an external flag definition cache provider, and workload identity for project "12345" with a file token source
    And the cache provider fetch-decision operation returns false
    And the cache provider returns cached flag definitions:
      | key     | active | rollout |
      | beta-ui | true   | 100     |
    When the flag definition loader refreshes
    Then local feature flag definitions should include flag "beta-ui"
    And no direct flag definition API request should be sent
    And the mock server should receive no token exchange requests
