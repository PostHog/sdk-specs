@private @canonical_behavior @acceptance @workload_identity @server
Feature: Workload identity
  Acceptance tests for loading local-evaluation flag definitions with a PostHog workload token
  that the SDK gets by exchanging the platform's OIDC token. The mock token endpoint answers
  the RFC 8693 token exchange; the file token source reads a token file the harness controls.
  "The flag definition loader refreshes" is the poll-cycle refresh, and "the refresh should not
  throw" means it raised no unhandled exception. The awaited manual refresh uses the
  "manual definition refresh" steps, which report its outcome. "Flag ... is read" and "the retry
  has finished" are the polling-off read steps of the flag definition loader feature. No adapter
  binds "the flag read should return before the token exchange completes", "the token exchange
  has finished" or "the SDK runs a load that a flag read starts on that read's thread" yet. That
  last step selects the SDKs a scenario applies to: an SDK that hands the load to a background
  worker, such as posthog-go, skips the scenario.

  Background:
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset

  Rule: Workload identity configuration

    Scenario: Workload identity enables local evaluation without a stored key
      Given the token file contains "subject-token-1"
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the mock server will return flag definitions:
        | key     | active | rollout |
        | beta-ui | true   | 100     |
      And the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      When the flag definition loader refreshes
      Then local feature flag definitions should include flag "beta-ui"
      And the flag "beta-ui" should evaluate locally without a remote feature flag evaluation request

  Rule: Workload identity configuration errors

    Scenario: A personal API key and workload identity together are rejected
      When the SDK is initialized with token "test-token", personal API key "phx_test_personal_key", and workload identity for project "12345" with a file token source
      Then the SDK should report a configuration error naming the personal API key and workload identity
      And the mock server should receive no requests

    Scenario: A project secret key and workload identity together are rejected
      When the SDK is initialized with token "test-token", project secret key "phs_test_secret_key", and workload identity for project "12345" with a file token source
      Then the SDK should report a configuration error naming the project secret key and workload identity
      And the mock server should receive no requests

    Scenario: A custom host without an exchange host is rejected
      When the SDK is initialized with token "test-token", host "https://proxy.example.com", and workload identity for project "12345" with a file token source, no exchange host and no app host
      Then the SDK should report a configuration error naming the exchange host
      And the mock server should receive no requests

  Rule: Exchange host and audience

    Scenario: An ingestion host maps to its region's app host
      Given the SDK is initialized with token "test-token", host "https://eu.i.posthog.com", and workload identity for project "12345" with a caller-supplied token source and no exchange host
      When the flag definition loader refreshes
      Then the token source should have been called with audience "https://eu.posthog.com"
      And the token exchange request should go to "https://eu.posthog.com/oauth/token"
      And the token exchange request form field "resource" should equal "https://eu.posthog.com/api/projects/12345"
      And the flag definitions request should go to the host "https://eu.i.posthog.com"

    Scenario: The app host setting serves as the exchange host, where supported
      Given the SDK is initialized with token "test-token", host "https://proxy.example.com", app host "https://posthog.example.com", and workload identity for project "12345" with a caller-supplied token source and no exchange host
      When the flag definition loader refreshes
      Then the token source should have been called with audience "https://posthog.example.com"
      And the token exchange request should go to "https://posthog.example.com/oauth/token"
      And no token exchange request should go to "https://proxy.example.com"

    Scenario: An exchange host with credentials is rejected before PostHog Cloud mapping
      When the SDK is initialized with token "test-token", workload identity for project "12345" with a file token source, and exchange host "https://user:pass@us.i.posthog.com?x=1#y"
      Then the SDK should report a configuration error naming the exchange host
      And the configuration error message should not contain "user:pass"
      And the mock server should receive no requests

    Scenario: An app host with credentials is rejected before PostHog Cloud mapping, where supported
      When the SDK is initialized with token "test-token", app host "https://user:pass@us.posthog.com", and workload identity for project "12345" with a file token source and no exchange host
      Then the SDK should report a configuration error naming the app host
      And the configuration error message should not contain "user:pass"
      And the mock server should receive no requests

    Scenario: An http exchange host without the opt-in is rejected
      When the SDK is initialized with token "test-token", workload identity for project "12345" with a file token source, and exchange host "http://posthog.example.com"
      Then the SDK should report a configuration error naming the exchange host
      And the mock server should receive no requests

  Rule: Token sources

    Scenario: The SDK asks the source for a fresh token on every exchange
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a caller-supplied token source
      And the token source will return "subject-token-1" and then "subject-token-2"
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 600 seconds
      And the flag definition loader has refreshed once
      And the mock token endpoint will issue workload token "workload-token-2" expiring in 600 seconds
      When the SDK clock advances by "10 minutes"
      And the flag definition loader refreshes
      Then the token source should have been called 2 times
      And the mock server should receive 2 token exchange requests
      And the last token exchange request form field "subject_token" should equal "subject-token-2"

  Rule: File token source

    Scenario: The file is read on every exchange
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the token file contains "subject-token-1"
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 600 seconds
      And the flag definition loader has refreshed once
      And the token file contains "subject-token-2"
      And the mock token endpoint will issue workload token "workload-token-2" expiring in 600 seconds
      When the SDK clock advances by "10 minutes"
      And the flag definition loader refreshes
      Then the first token exchange request form field "subject_token" should equal "subject-token-1"
      And the last token exchange request form field "subject_token" should equal "subject-token-2"

    Scenario: A missing file names the likely cause
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the token file does not exist
      When the flag definition loader refreshes
      Then the SDK should report a workload identity error with code "subject_token_unavailable" and terminal false
      And the SDK should record one error log naming the token file path and an unmounted volume
      And the mock server should receive no token exchange requests
      And the refresh should not throw

  Rule: Google Cloud metadata token source

    Scenario: The metadata request names the audience
      Given the SDK is initialized with token "test-token", host "https://us.i.posthog.com", and workload identity for project "12345" with a Google Cloud token source
      When the flag definition loader refreshes
      Then the metadata server should receive a request to "/computeMetadata/v1/instance/service-accounts/default/identity?audience=https%3A%2F%2Fus.posthog.com"
      And the request header "Metadata-Flavor" should equal "Google"

    Scenario: The metadata request does not follow a redirect
      Given the SDK is initialized with token "test-token", host "https://us.i.posthog.com", and workload identity for project "12345" with a Google Cloud token source
      And the metadata server will answer the next request with a redirect to "https://elsewhere.example.com/identity"
      When the flag definition loader refreshes
      Then the SDK should report a workload identity error with code "subject_token_unavailable" and terminal false
      And no request should be sent to "https://elsewhere.example.com"
      And the refresh should not throw

  Rule: Caller-supplied token source

    Scenario: The function receives the audience
      Given the SDK is initialized with token "test-token", host "https://us.i.posthog.com", and workload identity for project "12345" with a caller-supplied token source
      When the flag definition loader refreshes
      Then the token source should have been called with audience "https://us.posthog.com"

    Scenario: A failing function is contained
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a caller-supplied token source
      And the token source will fail
      When the flag definition loader refreshes
      Then the SDK should report a workload identity error with code "subject_token_unavailable" and terminal false
      And the refresh should not throw

  Rule: Token exchange request

    Scenario: The exchange request has the token exchange form
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the token file contains "subject-token-1"
      When the flag definition loader refreshes
      Then the mock server should receive 1 token exchange request
      And the token exchange request header "Content-Type" should have media type "application/x-www-form-urlencoded"
      And the token exchange request form field "grant_type" should equal "urn:ietf:params:oauth:grant-type:token-exchange"
      And the token exchange request form field "subject_token" should equal "subject-token-1"
      And the token exchange request form field "subject_token_type" should equal "urn:ietf:params:oauth:token-type:jwt"
      And the token exchange request form field "resource" should equal the exchange host followed by "/api/projects/12345"
      And the token exchange request should not include header "Authorization"

    Scenario: A redirect from the token endpoint is not followed
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will answer the next exchange with a redirect to "https://elsewhere.example.com/oauth/token"
      When the flag definition loader refreshes
      Then no request should be sent to "https://elsewhere.example.com"
      And the refresh should not throw

  Rule: Token exchange response

    Scenario: The expiry comes from expires_in
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 900 seconds
      When the flag definition loader refreshes
      Then the exchange callback should receive an exchanged result with expiry "2025-01-01T00:15:00Z"

    Scenario: A success response without expires_in is a failed exchange
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will answer the next exchange with status 200 and body {"access_token":"workload-token-1","token_type":"Bearer"}
      When the flag definition loader refreshes
      Then the SDK should report a workload identity error with code "server_error" and terminal false
      And no flag definitions request should carry header "Authorization" with value "Bearer workload-token-1"

  Rule: Definitions requests carry the workload token

    Scenario: The definitions request follows the exchange
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      When the flag definition loader refreshes
      Then the mock server should receive 1 token exchange request
      And the token exchange request should come before the flag definitions request
      And the flag definitions request header "Authorization" should equal "Bearer workload-token-1"
      And the flag definitions request query parameter "token" should equal "test-token"

    Scenario: A cached token is reused while it is fresh
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the flag definition loader has refreshed once
      When the SDK clock advances by "30 seconds"
      And the flag definition loader refreshes
      Then the mock server should receive 1 token exchange request
      And every flag definitions request header "Authorization" should equal "Bearer workload-token-1"

  Rule: Token refresh point

    Scenario: The token is refreshed once 20 percent of its life is left
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the flag definition loader has refreshed once
      And the mock token endpoint will issue workload token "workload-token-2" expiring in 3600 seconds
      When the SDK clock advances by "41 minutes"
      And the flag definition loader refreshes
      Then the mock server should receive 1 token exchange request
      And the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
      When the SDK clock advances by "7 minutes"
      And the flag definition loader refreshes
      Then the mock server should receive 2 token exchange requests
      And the last flag definitions request header "Authorization" should equal "Bearer workload-token-2"

    Scenario: A short-lived token keeps a 60-second margin
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 120 seconds
      And the flag definition loader has refreshed once
      When the SDK clock advances by "60 seconds"
      And the flag definition loader refreshes
      Then the mock server should receive 2 token exchange requests

  Rule: One exchange at a time

    Scenario: Concurrent refreshes share one exchange
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds after a delay of "2 seconds"
      When two flag definition loader refreshes start at the same time
      Then the mock server should receive 1 token exchange request
      And every flag definitions request header "Authorization" should equal "Bearer workload-token-1"

  Rule: Flag reads do not wait for exchanges after the first

    Scenario: A flag read does not wait for an exchange retry
      Given the SDK runs a load that a flag read starts on that read's thread
      And the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And flag definition polling is explicitly disabled
      And the mock token endpoint will answer the next exchange with status 429, no error code, and header "Retry-After" set to "1"
      And the initial flag definition load has failed
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds after a delay of "2 seconds"
      And the mock server will return flag definitions:
        | key     | active | rollout |
        | beta-ui | true   | 100     |
      When the SDK clock advances by "5 seconds" and flag "beta-ui" is read
      Then the flag read should return before the token exchange completes
      And the flag definition loader should not request fresh definitions
      When the token exchange has finished
      Then the mock server should receive 2 token exchange requests
      And the flag definition loader should not request fresh definitions
      When the SDK clock advances by "60 seconds" and flag "beta-ui" is read
      Then the flag definition loader should request fresh definitions once
      And the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
      When the retry has finished and flag "beta-ui" is read
      Then the flag "beta-ui" should evaluate locally

    Scenario: A 401 on a load that a flag read starts is not sent again
      Given the SDK runs a load that a flag read starts on that read's thread
      And the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And flag definition polling is explicitly disabled
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the mock server will fail the next flag definition request with status 403
      And the initial flag definition load has failed
      And the mock token endpoint will issue workload token "workload-token-2" expiring in 3600 seconds after a delay of "2 seconds"
      And the mock server will fail the next flag definition request with status 401
      And the mock server will return flag definitions:
        | key     | active | rollout |
        | beta-ui | true   | 100     |
      When the SDK clock advances by "5 seconds" and flag "beta-ui" is read
      Then the flag read should return before the token exchange completes
      And the flag definition loader should request fresh definitions once
      And the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
      When the token exchange has finished
      Then the mock server should receive 2 token exchange requests
      And the flag definition loader should not request fresh definitions
      When the SDK clock advances by "60 seconds" and flag "beta-ui" is read
      Then the flag definition loader should request fresh definitions once
      And the last flag definitions request header "Authorization" should equal "Bearer workload-token-2"
      When the retry has finished and flag "beta-ui" is read
      Then the flag "beta-ui" should evaluate locally

  Rule: Unauthorized definitions responses

    Scenario: A rejected token is replaced and the request retried once
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the flag definition loader has refreshed once
      And the mock server will fail the next flag definition request with status 401
      And the mock token endpoint will issue workload token "workload-token-2" expiring in 3600 seconds
      And the mock server will return flag definitions:
        | key     | active | rollout |
        | beta-ui | true   | 100     |
      When the flag definition loader refreshes
      Then the mock server should receive 2 token exchange requests
      And the last two flag definitions requests should carry "Bearer workload-token-1" and then "Bearer workload-token-2"
      And local feature flag definitions should include flag "beta-ui"

    Scenario: A flags service that rejects every token costs one exchange every 5 minutes
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the mock server will return flag definitions:
        | key     | active | rollout |
        | beta-ui | true   | 100     |
      And the flag definition loader has refreshed once
      And the mock token endpoint will issue workload token "workload-token-2" expiring in 3600 seconds
      And the mock server will fail every flag definition request with status 401
      When the flag definition loader refreshes
      Then this refresh should send exactly 2 flag definitions requests
      And the last two flag definitions requests should carry "Bearer workload-token-1" and then "Bearer workload-token-2"
      And the mock server should receive 2 token exchange requests
      And local feature flag definitions should still include flag "beta-ui"
      And the refresh should not throw
      When the SDK clock advances by "1 minute"
      And the flag definition loader refreshes
      Then this refresh should send exactly 1 flag definitions requests
      And the last flag definitions request header "Authorization" should equal "Bearer workload-token-2"
      And the mock server should receive 2 token exchange requests
      When the SDK clock advances by "1 minute"
      And the flag definition loader refreshes
      Then this refresh should send exactly 1 flag definitions requests
      And the mock server should receive 2 token exchange requests
      Given the mock token endpoint will issue workload token "workload-token-3" expiring in 3600 seconds
      When the SDK clock advances by "3 minutes"
      And the flag definition loader refreshes
      Then the mock server should receive 3 token exchange requests
      And the last two flag definitions requests should carry "Bearer workload-token-2" and then "Bearer workload-token-3"

    Scenario: A 401 while an exchange retry is pending does not start the 5-minute window
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the flag definition loader has refreshed once
      And the mock token endpoint will answer the next exchange with status 429, no error code, and header "Retry-After" set to "30"
      And the mock server will fail the next flag definition request with status 401
      When the SDK clock advances by "50 minutes"
      And the flag definition loader refreshes
      Then the mock server should receive 2 token exchange requests
      And this refresh should send exactly 1 flag definitions requests
      And the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
      When the SDK clock advances by "10 seconds"
      And the flag definition loader refreshes
      Then the mock server should receive 2 token exchange requests
      And this refresh should send exactly 0 flag definitions requests
      Given the mock token endpoint will issue workload tokens "workload-token-2" and then "workload-token-3" expiring in 3600 seconds
      And the mock server will fail the next flag definition request with status 401
      And the mock server will return flag definitions:
        | key     | active | rollout |
        | beta-ui | true   | 100     |
      When the SDK clock advances by "20 seconds"
      And the flag definition loader refreshes
      Then the mock server should receive 4 token exchange requests
      And the last two flag definitions requests should carry "Bearer workload-token-2" and then "Bearer workload-token-3"
      And local feature flag definitions should include flag "beta-ui"

  Rule: A failed exchange never stops flag evaluation

    Scenario: A failed refresh keeps the definitions and the current token
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the flag definition loader has refreshed once
      And local feature flag definitions include flag "beta-ui"
      And the mock token endpoint will fail every exchange with status 503 and no error code
      When the SDK clock advances by "50 minutes"
      And the flag definition loader refreshes
      Then the mock server should receive more than 1 token exchange request
      And the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
      And local feature flag definitions should still include flag "beta-ui"
      And the refresh should not throw

    Scenario: An expired token stops definitions requests but not evaluation
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the flag definition loader has refreshed once
      And local feature flag definitions include flag "beta-ui"
      And the mock token endpoint will fail every exchange with status 503 and no error code
      When the SDK clock advances by "61 minutes"
      And the flag definition loader refreshes
      Then no flag definitions request should be sent after the token expired
      And the flag "beta-ui" should evaluate locally without a remote feature flag evaluation request

    Scenario: An awaited manual refresh reports a failed exchange when no token is valid
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the SDK exposes a manual definition refresh with an observable completion
      And the mock token endpoint will refuse every exchange with status 400 and error code "workload_no_matching_policy"
      When the manual definition refresh completes
      Then the refresh should report a failure
      And the SDK should report a workload identity error with code "workload_no_matching_policy" and terminal true
      And no direct flag definition API request should be sent

    Scenario: An awaited manual refresh succeeds on the cached token when the exchange fails
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the SDK exposes a manual definition refresh with an observable completion
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the flag definition loader has refreshed once
      And the mock token endpoint will fail every exchange with status 503 and no error code
      When the SDK clock advances by "50 minutes"
      And the manual definition refresh completes
      Then the refresh should not report a failure
      And the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"

  Rule: Exchange errors

    Scenario: A policy refusal is terminal and carries the server's details
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will refuse the next exchange with status 400 and error code "workload_policy_request_pending" and approval URL "https://us.posthog.com/approve/example"
      When the flag definition loader refreshes
      Then the SDK should report a workload identity error with code "workload_policy_request_pending" and terminal true
      And the error details should include "https://us.posthog.com/approve/example"

    Scenario: A wrong audience names the expected audience
      Given the SDK is initialized with token "test-token", host "https://us.i.posthog.com", and workload identity for project "12345" with a file token source
      And the mock token endpoint will refuse the next exchange with status 400 and error code "workload_audience_mismatch" and a description naming audience "https://us.posthog.com"
      When the flag definition loader refreshes
      Then the SDK should report a workload identity error with code "workload_audience_mismatch" and terminal true
      And the error message should contain "https://us.posthog.com"

    Scenario: Tokens never reach the logs
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the token file contains "subject-token-secret"
      And the mock token endpoint will issue workload token "workload-token-secret" expiring in 3600 seconds
      And the mock server will fail every flag definition request with status 401
      When the flag definition loader refreshes
      Then no SDK log line should contain "subject-token-secret"
      And no SDK log line should contain "workload-token-secret"

  Rule: Exchange retry timing

    Scenario: A terminal error retries every 5 minutes and logs once
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will refuse every exchange with status 400 and error code "workload_no_matching_policy"
      And the flag definition loader has refreshed once
      When the SDK clock advances by "4 minutes"
      And the flag definition loader refreshes
      Then the mock server should receive 1 token exchange request
      When the SDK clock advances by "1 minute"
      And the flag definition loader refreshes
      Then the mock server should receive 2 token exchange requests
      And the SDK should record one error log about the missing trust policy

    Scenario: Transient failures back off up to 5 minutes
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
      And the mock token endpoint will fail every exchange with status 503 and no error code
      When the flag definition loader refreshes every "10 seconds" for "30 minutes" of SDK clock time
      Then every failed exchange result should have code "server_error" and terminal false
      And every failed exchange result should have a retry time no more than 5 minutes after its failure
      And no token exchange request should be sent before the retry time of the failure before it

    Scenario: A 429 honours Retry-After
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
      And the mock token endpoint will answer the next exchange with status 429, no error code, and header "Retry-After" set to "120"
      And the flag definition loader has refreshed once
      When the SDK clock advances by "90 seconds"
      And the flag definition loader refreshes
      Then the mock server should receive 1 token exchange request
      And the exchange callback should receive a failed result with code "rate_limited" and retry time "2025-01-01T00:02:00Z"
      When the SDK clock advances by "30 seconds"
      And the flag definition loader refreshes
      Then the mock server should receive 2 token exchange requests

    Scenario: A 5xx ignores Retry-After
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
      And the mock token endpoint will answer the next exchange with status 503, no error code, and header "Retry-After" set to "3600"
      When the flag definition loader refreshes
      Then the exchange callback should receive a failed result with code "server_error" and a retry time no more than 5 minutes after the failure

  Rule: Exchange callback

    Scenario: The callback reports success and failure
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
      And the mock token endpoint will refuse the next exchange with status 400 and error code "workload_no_matching_policy"
      And the flag definition loader has refreshed once
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      When the SDK clock advances by "5 minutes"
      And the flag definition loader refreshes
      Then the exchange callback should receive a failed result with code "workload_no_matching_policy" and retry time "2025-01-01T00:05:00Z"
      And the exchange callback should then receive an exchanged result with expiry "2025-01-01T01:05:00Z"
      And no exchange callback result should contain "workload-token-1"

    Scenario: A throwing callback does not stop the refresh
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback that throws
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the mock server will return flag definitions:
        | key     | active | rollout |
        | beta-ui | true   | 100     |
      When the flag definition loader refreshes
      Then local feature flag definitions should include flag "beta-ui"
      And the refresh should not throw

  Rule: Capture and remote flag evaluation keep the project token

    Scenario: Capture and remote flags do not use the workload token
      Given the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
      And the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
      And the flag definition loader has refreshed once
      When capture is called with event "Save" and distinct ID "user-123"
      And the remote feature flag "remote-only" is evaluated for distinct ID "user-123"
      And flush is called
      Then the ingestion request should include token "test-token"
      And the remote feature flag evaluation request should include token "test-token"
      And no request other than a flag definitions request should carry header "Authorization" with value "Bearer workload-token-1"
      And the mock server should receive 1 token exchange request
