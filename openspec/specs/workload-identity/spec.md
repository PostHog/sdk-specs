# Workload Identity Specification

## Purpose

`workload-identity` is how a server SDK authenticates its local-evaluation flag definition requests without a stored personal API key or project secret key. The SDK exchanges a short-lived OIDC token that the platform issues to the workload for a short-lived PostHog workload token, and sends that token on definitions requests.

It covers:

- the optional `workloadIdentity` configuration and its configuration errors
- token sources: a file, the Google Cloud metadata server, and a caller-supplied function
- the RFC 8693 token exchange on the app host, and how the SDK reads its responses
- how definitions requests carry the workload token
- when the SDK refreshes the token, and what it does when an exchange or a definitions request fails
- the error codes and the exchange callback

It serves servers on platforms that issue workload OIDC tokens, such as Kubernetes, AWS, Google Cloud, Vercel, Render and Fly.io, and servers whose operator runs an issuer, such as SPIRE or Vault. `flag-definition-loader` keeps the definitions themselves, and counts workload identity as privileged local-evaluation auth.

## Applicability

`server`: server SDKs that load flag definitions for local evaluation. Event capture and remote `/flags` evaluation keep using the public project token. An SDK configured with a personal API key or a project secret key behaves as it did before this capability.

## Requirements

### Requirement: Workload identity configuration

A server SDK that loads local-evaluation flag definitions MAY offer an optional workload identity configuration. An SDK that offers it SHALL accept these settings. Names, casing and types MAY follow platform idioms, as `flag-definition-loader` allows for its other settings.

| Setting | Required | Meaning |
|---|---|---|
| `workloadIdentity.projectId` | yes | The PostHog project ID that the exchange names in `resource`. |
| `workloadIdentity.subjectToken` | yes | A token source that returns a fresh platform OIDC token (see "Token sources"). |
| `workloadIdentity.exchangeHost` | no | The host of the token endpoint. The default is the SDK's app host setting, or comes from the SDK's host (see "Exchange host and audience"). |
| `workloadIdentity.onExchange` | no | A callback the SDK calls after each exchange (see "Exchange callback"). |

With workload identity configured, the SDK SHALL authenticate its local-evaluation flag definition requests with a PostHog workload token that it gets by exchanging the platform's OIDC token, and SHALL enable local evaluation as it does when a personal API key is configured. The SDK SHALL NOT need a personal API key or a project secret key for local evaluation.

The workload token SHALL authenticate only flag definition requests. The SDK SHALL NOT send it to any other endpoint, and it SHALL NOT stand in for a personal API key or a project secret key. Workload identity replaces those keys: "Workload identity configuration errors" forbids configuring either of them alongside it. A feature that needs one, such as reading a remote config payload or sending an email, is unavailable while workload identity is configured, and SHALL fail as it does when no such key is configured.

#### Scenario: Workload identity enables local evaluation without a stored key
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** the mock PostHog server is reset
- **AND** the token file contains "subject-token-1"
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** the flag "beta-ui" should evaluate locally without a remote feature flag evaluation request

### Requirement: Workload identity configuration errors

The SDK SHALL reject a configuration at construction, through the channel it uses for other configuration errors (a returned error, a thrown configuration exception, or an equivalent), when:

- workload identity is set together with a personal API key or a project secret key, in any setting of the SDK, including a key the SDK uses only for another feature, such as sending email.
- workload identity is set without `projectId`, or with a `projectId` that is not a positive integer. An SDK MAY accept the ID as a string of decimal digits.
- workload identity is set without `subjectToken`.
- workload identity is set without `exchangeHost`, the SDK has no caller-set app host, and the SDK's host is not exactly a PostHog Cloud origin (see "Exchange host and audience").
- workload identity is set and the value that supplies the exchange host, `exchangeHost` or else the caller-set app host, uses `http` while the SDK's opt-in that allows `http` is not set (see "Exchange host and audience").
- workload identity is set and that value has credentials, a path, a query or a fragment, checked on the value as configured, after trimming trailing slashes and before PostHog Cloud mapping.

These rules SHALL NOT check an app host that a set `exchangeHost` overrides. A rejected configuration SHALL NOT send any request. The error message SHALL name the conflicting or missing setting.

#### Scenario: A personal API key and workload identity together are rejected
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **WHEN** the SDK is initialized with token "test-token", personal API key "phx_test_personal_key", and workload identity for project "12345" with a file token source
- **THEN** the SDK should report a configuration error naming the personal API key and workload identity
- **AND** the mock server should receive no requests

#### Scenario: A project secret key and workload identity together are rejected
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **WHEN** the SDK is initialized with token "test-token", project secret key "phs_test_secret_key", and workload identity for project "12345" with a file token source
- **THEN** the SDK should report a configuration error naming the project secret key and workload identity
- **AND** the mock server should receive no requests

#### Scenario: A custom host without an exchange host is rejected
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **WHEN** the SDK is initialized with token "test-token", host "https://proxy.example.com", and workload identity for project "12345" with a file token source, no exchange host and no app host
- **THEN** the SDK should report a configuration error naming the exchange host
- **AND** the mock server should receive no requests

### Requirement: Exchange host and audience

The SDK SHALL send the token exchange to the PostHog app host, not the ingestion host. The exchange host SHALL be the first of these that is set:

1. the caller-set `exchangeHost`
2. the SDK's caller-set app host, in an SDK that has that setting (`appHost` in `emails`)
3. the app host of the SDK's host, when that host is PostHog Cloud

`us.i.posthog.com`, `us.posthog.com` and `app.posthog.com` SHALL map to `https://us.posthog.com`, and `eu.i.posthog.com` and `eu.posthog.com` SHALL map to `https://eu.posthog.com`.

When none of the three gives a host, the configuration is an error, as "Workload identity configuration errors" requires. The SDK SHALL NOT take the exchange host from any other setting and SHALL NOT guess it from a host that is not PostHog Cloud. A custom host is often an ingestion proxy, and the subject token is a credential that a proxy must not receive. The app host setting is different: the caller sets it explicitly as the PostHog app host, and the SDK already sends its secret key there.

A caller-set `exchangeHost` or app host (sources 1 and 2) becomes the exchange host in three ordered steps:

1. The SDK SHALL trim trailing slashes from the configured value.
2. The SDK SHALL validate the trimmed value. It SHALL be an `http` or `https` URL with a host and with no credentials, no path, no query and no fragment; a `?` or `#` with nothing after it counts as a query or a fragment. It SHALL use `https`, unless the SDK offers an explicit opt-in that allows `http` for local development and that opt-in is set. A value that fails is a configuration error that names the setting the value came from: `exchangeHost`, or the app host setting when `exchangeHost` is not set. The SDK SHALL NOT strip the offending part and SHALL NOT map the value first, because either would silently change the audience. For example, `https://user:pass@us.i.posthog.com?x=1#y` is a configuration error, not `https://us.posthog.com`. The error message SHALL NOT contain the credentials.
3. The SDK SHALL map a PostHog Cloud host to its region's app host, and SHALL use any other value as it is.

The SDK's host (source 3) is not validated by this requirement. The SDK SHALL judge the origin it sends requests to: a host set without a scheme, such as a bare `us.i.posthog.com`, takes its scheme from the SDK's TLS setting, which defaults to `https`. That origin counts as PostHog Cloud only when it is exactly a PostHog Cloud origin: an `https` origin whose hostname is one of the five above, with no credentials, no port other than 443, no path other than a trailing slash, no query and no fragment. The exchange host is then the mapped app host. Any other SDK host is not PostHog Cloud here, so source 3 gives no host and the configuration error is the missing exchange host, which names `exchangeHost`. This requirement SHALL NOT reject or change the SDK's host for its other uses.

Hostnames are compared without regard to case, and port 443 counts as no port. Only `https` values map; `http://us.posthog.com` is used as it is when the `http` opt-in is set.

The audience is the exchange host, for example `https://us.posthog.com`. The SDK SHALL pass it to the token source, and SHALL build `resource` from it. PostHog accepts a subject token only when its `aud` claim equals PostHog's site URL, which for PostHog Cloud is the region's app host.

#### Scenario: An ingestion host maps to its region's app host
- **GIVEN** the SDK is initialized with token "test-token", host "https://eu.i.posthog.com", and workload identity for project "12345" with a caller-supplied token source and no exchange host
- **WHEN** the flag definition loader refreshes
- **THEN** the token source should have been called with audience "https://eu.posthog.com"
- **AND** the token exchange request should go to "https://eu.posthog.com/oauth/token"
- **AND** the token exchange request form field "resource" should equal "https://eu.posthog.com/api/projects/12345"
- **AND** the flag definitions request should go to the host "https://eu.i.posthog.com"

#### Scenario: The app host setting serves as the exchange host, where supported
- **GIVEN** the SDK is initialized with token "test-token", host "https://proxy.example.com", app host "https://posthog.example.com", and workload identity for project "12345" with a caller-supplied token source and no exchange host
- **WHEN** the flag definition loader refreshes
- **THEN** the token source should have been called with audience "https://posthog.example.com"
- **AND** the token exchange request should go to "https://posthog.example.com/oauth/token"
- **AND** no token exchange request should go to "https://proxy.example.com"

#### Scenario: An exchange host with credentials is rejected before PostHog Cloud mapping
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **WHEN** the SDK is initialized with token "test-token", workload identity for project "12345" with a file token source, and exchange host "https://user:pass@us.i.posthog.com?x=1#y"
- **THEN** the SDK should report a configuration error naming the exchange host
- **AND** the configuration error message should not contain "user:pass"
- **AND** the mock server should receive no requests

#### Scenario: An app host with credentials is rejected before PostHog Cloud mapping, where supported
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **WHEN** the SDK is initialized with token "test-token", app host "https://user:pass@us.posthog.com", and workload identity for project "12345" with a file token source and no exchange host
- **THEN** the SDK should report a configuration error naming the app host
- **AND** the configuration error message should not contain "user:pass"
- **AND** the mock server should receive no requests

#### Scenario: An http exchange host without the opt-in is rejected
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **WHEN** the SDK is initialized with token "test-token", workload identity for project "12345" with a file token source, and exchange host "http://posthog.example.com"
- **THEN** the SDK should report a configuration error naming the exchange host
- **AND** the mock server should receive no requests

### Requirement: Token sources

A token source SHALL return a fresh platform OIDC token as a string. The SDK SHALL call the source on every exchange, SHALL pass it the audience, and SHALL NOT cache the token it returns. The platform rotates its tokens, so a cached subject token could be expired at the next exchange.

An SDK that offers workload identity SHALL ship these sources:

- a file source (see "File token source")
- a Google Cloud metadata source (see "Google Cloud metadata token source")
- a caller-supplied function (see "Caller-supplied token source")

An SDK MAY ship further sources, for example for a platform whose token comes from a local endpoint or an SDK call. Each further source SHALL follow the rules in this requirement.

A source that returns an empty string, or a string of only whitespace, has failed. The SDK SHALL trim surrounding whitespace, including a trailing newline, from the token before it sends it. A source failure SHALL be reported as `subject_token_unavailable` (see "Exchange errors").

#### Scenario: The SDK asks the source for a fresh token on every exchange
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a caller-supplied token source
- **AND** the token source will return "subject-token-1" and then "subject-token-2"
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 600 seconds
- **AND** the flag definition loader has refreshed once
- **AND** the mock token endpoint will issue workload token "workload-token-2" expiring in 600 seconds
- **WHEN** the SDK clock advances by "10 minutes"
- **AND** the flag definition loader refreshes
- **THEN** the token source should have been called 2 times
- **AND** the mock server should receive 2 token exchange requests
- **AND** the last token exchange request form field "subject_token" should equal "subject-token-2"

### Requirement: File token source

The file source SHALL take a file path. It SHALL read the file on every exchange and return its trimmed content. It SHALL ignore the audience, because the platform writes the token with the audience set in the deployment, such as a Kubernetes projected volume's `audience`.

It serves platforms that write a rotated token to a file: Kubernetes service account token projection, Render, Nomad and a SPIRE agent writing a JWT-SVID.

A missing file SHALL fail with `subject_token_unavailable` and a message that names the path and the likely cause: the volume is not mounted, or the path is wrong. A file the SDK cannot read for another reason SHALL fail with `subject_token_unavailable` and a message that names the path and the operating system's error. An empty file SHALL fail with `subject_token_unavailable` and a message that names the path and says the platform has not written a token there.

#### Scenario: The file is read on every exchange
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the token file contains "subject-token-1"
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 600 seconds
- **AND** the flag definition loader has refreshed once
- **AND** the token file contains "subject-token-2"
- **AND** the mock token endpoint will issue workload token "workload-token-2" expiring in 600 seconds
- **WHEN** the SDK clock advances by "10 minutes"
- **AND** the flag definition loader refreshes
- **THEN** the first token exchange request form field "subject_token" should equal "subject-token-1"
- **AND** the last token exchange request form field "subject_token" should equal "subject-token-2"

#### Scenario: A missing file names the likely cause
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the token file does not exist
- **WHEN** the flag definition loader refreshes
- **THEN** the SDK should report a workload identity error with code "subject_token_unavailable" and terminal false
- **AND** the SDK should record one error log naming the token file path and an unmounted volume
- **AND** the mock server should receive no token exchange requests
- **AND** the refresh should not throw

### Requirement: Google Cloud metadata token source

The Google Cloud source SHALL send `GET http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/identity?audience={audience}`, with the audience URL-encoded, and the header `Metadata-Flavor: Google`. It SHALL return the trimmed response body. It serves Compute Engine, Cloud Run, Cloud Functions and GKE workloads that use the default service account.

The request SHALL bypass any HTTP proxy that the SDK or the environment configures, because the metadata server is reachable only directly. The source SHALL NOT follow a redirect, so the `Metadata-Flavor` header never reaches another host. A redirect fails as any other response that is not `2xx` fails.

A response that is not `2xx`, an empty body, or a failure to reach the metadata server SHALL fail with `subject_token_unavailable`. The message SHALL say that the metadata server could not issue an identity token, which usually means the code is not running on Google Cloud or the workload has no service account attached.

#### Scenario: The metadata request names the audience
- **GIVEN** the SDK is initialized with token "test-token", host "https://us.i.posthog.com", and workload identity for project "12345" with a Google Cloud token source
- **WHEN** the flag definition loader refreshes
- **THEN** the metadata server should receive a request to "/computeMetadata/v1/instance/service-accounts/default/identity?audience=https%3A%2F%2Fus.posthog.com"
- **AND** the request header "Metadata-Flavor" should equal "Google"

#### Scenario: The metadata request does not follow a redirect
- **GIVEN** the SDK is initialized with token "test-token", host "https://us.i.posthog.com", and workload identity for project "12345" with a Google Cloud token source
- **AND** the metadata server will answer the next request with a redirect to "https://elsewhere.example.com/identity"
- **WHEN** the flag definition loader refreshes
- **THEN** the SDK should report a workload identity error with code "subject_token_unavailable" and terminal false
- **AND** no request should be sent to "https://elsewhere.example.com"
- **AND** the refresh should not throw

### Requirement: Caller-supplied token source

The SDK SHALL accept a caller-supplied function as a token source. The function SHALL receive the audience and return a token or an error, in the platform's synchronous or asynchronous style. It serves platforms whose token comes from an SDK or an environment the SDK does not read itself, such as AWS, Vercel, Fly.io, Azure, or a customer's own token broker.

An error, a rejected promise, an exception or an empty result from the function SHALL fail with `subject_token_unavailable`, and SHALL NOT crash the SDK or the application. The call to the function is bounded by the exchange timeout (see "One exchange at a time").

#### Scenario: The function receives the audience
- **GIVEN** the SDK is initialized with token "test-token", host "https://us.i.posthog.com", and workload identity for project "12345" with a caller-supplied token source
- **WHEN** the flag definition loader refreshes
- **THEN** the token source should have been called with audience "https://us.posthog.com"

#### Scenario: A failing function is contained
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a caller-supplied token source
- **AND** the token source will fail
- **WHEN** the flag definition loader refreshes
- **THEN** the SDK should report a workload identity error with code "subject_token_unavailable" and terminal false
- **AND** the refresh should not throw

### Requirement: Token exchange request

The SDK SHALL exchange the subject token with an OAuth 2.0 token exchange (RFC 8693):

```
POST {exchange host}/oauth/token
Content-Type: application/x-www-form-urlencoded

grant_type=urn:ietf:params:oauth:grant-type:token-exchange
&subject_token={subject token}
&subject_token_type=urn:ietf:params:oauth:token-type:jwt
&resource={exchange host}/api/projects/{projectId}
```

Each value SHALL be form-encoded. The `Content-Type` SHALL have the media type `application/x-www-form-urlencoded`, and MAY carry a `charset=utf-8` parameter. The request SHALL carry no `Authorization` header and no client credentials. The SDK SHALL NOT follow a redirect from the token endpoint, because the request body carries a credential.

#### Scenario: The exchange request has the token exchange form
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the token file contains "subject-token-1"
- **WHEN** the flag definition loader refreshes
- **THEN** the mock server should receive 1 token exchange request
- **AND** the token exchange request header "Content-Type" should have media type "application/x-www-form-urlencoded"
- **AND** the token exchange request form field "grant_type" should equal "urn:ietf:params:oauth:grant-type:token-exchange"
- **AND** the token exchange request form field "subject_token" should equal "subject-token-1"
- **AND** the token exchange request form field "subject_token_type" should equal "urn:ietf:params:oauth:token-type:jwt"
- **AND** the token exchange request form field "resource" should equal the exchange host followed by "/api/projects/12345"
- **AND** the token exchange request should not include header "Authorization"

#### Scenario: A redirect from the token endpoint is not followed
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will answer the next exchange with a redirect to "https://elsewhere.example.com/oauth/token"
- **WHEN** the flag definition loader refreshes
- **THEN** no request should be sent to "https://elsewhere.example.com"
- **AND** the refresh should not throw

### Requirement: Token exchange response

A `200` response SHALL carry a JSON object with `access_token` and `expires_in`, a positive number of seconds. The SDK needs only these two fields, and SHALL NOT check `token_type` or `issued_token_type`. The SDK SHALL treat `access_token` as opaque: it SHALL NOT parse it, decode it as a JWT, or check its prefix. It SHALL ignore fields it does not know.

The SDK SHALL compute the token's expiry as the time it sent the exchange request plus `expires_in`. It SHALL NOT read the expiry from the token or assume a fixed lifetime.

A `200` response that is not a JSON object, or whose `access_token` is missing, not a string, or empty, or whose `expires_in` is missing, not a number, or not positive, is a failed exchange with the code `server_error`.

An error response carries the OAuth fields `error` and `error_description`, PostHog's own `error_code`, and other fields, such as the URL where someone can approve a pending trust policy request. "Exchange errors" says how the SDK reads them.

#### Scenario: The expiry comes from expires_in
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 900 seconds
- **WHEN** the flag definition loader refreshes
- **THEN** the exchange callback should receive an exchanged result with expiry "2025-01-01T00:15:00Z"

#### Scenario: A success response without expires_in is a failed exchange
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will answer the next exchange with status 200 and body {"access_token":"workload-token-1","token_type":"Bearer"}
- **WHEN** the flag definition loader refreshes
- **THEN** the SDK should report a workload identity error with code "server_error" and terminal false
- **AND** no flag definitions request should carry header "Authorization" with value "Bearer workload-token-1"

### Requirement: Definitions requests carry the workload token

With workload identity configured, the SDK SHALL send each local-evaluation flag definitions request with the header `Authorization: Bearer {access_token}`, using a valid cached workload token. The request SHALL otherwise be the request the loader sends today, for example `GET {host}/flags/definitions?token={project token}` to the host the loader uses for a definitions request with a privileged key, with `If-None-Match` when it holds an ETag. "Exchange host and audience" does not govern this host: when it is an ingestion proxy, the workload token goes to the proxy, as a personal API key does. A `304`, a `200` and every other response SHALL be handled as `flag-definition-loader` handles them, except for a `401` (see "Unauthorized definitions responses").

The SDK SHALL NOT send a definitions request without a valid workload token. When it has none and cannot get one, it SHALL skip the request, keep its loaded definitions, and leave local evaluation as it is (see "A failed exchange never stops flag evaluation").

#### Scenario: The definitions request follows the exchange
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **WHEN** the flag definition loader refreshes
- **THEN** the mock server should receive 1 token exchange request
- **AND** the token exchange request should come before the flag definitions request
- **AND** the flag definitions request header "Authorization" should equal "Bearer workload-token-1"
- **AND** the flag definitions request query parameter "token" should equal "test-token"

#### Scenario: A cached token is reused while it is fresh
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the flag definition loader has refreshed once
- **WHEN** the SDK clock advances by "30 seconds"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 1 token exchange request
- **AND** every flag definitions request header "Authorization" should equal "Bearer workload-token-1"

### Requirement: Token refresh point

The SDK SHALL cache the workload token with its expiry. It SHALL check the token before each definitions request and exchange again when the token's remaining life is at or below its refresh threshold. It SHALL NOT run a separate timer for the token.

For a token whose lifetime `L` is its `expires_in`, the refresh threshold SHALL be `max(0.2 × L, 60 seconds) + J`, where `J` is a random jitter between 0 and `0.1 × L`, chosen once for each token. The jitter spreads the exchanges of a fleet that deployed together, so its instances do not exchange in lockstep. A token whose lifetime is at or below its threshold is refreshed before every definitions request.

#### Scenario: The token is refreshed once 20 percent of its life is left
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the flag definition loader has refreshed once
- **AND** the mock token endpoint will issue workload token "workload-token-2" expiring in 3600 seconds
- **WHEN** the SDK clock advances by "41 minutes"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 1 token exchange request
- **AND** the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
- **WHEN** the SDK clock advances by "7 minutes"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 2 token exchange requests
- **AND** the last flag definitions request header "Authorization" should equal "Bearer workload-token-2"

#### Scenario: A short-lived token keeps a 60-second margin
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 120 seconds
- **AND** the flag definition loader has refreshed once
- **WHEN** the SDK clock advances by "60 seconds"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 2 token exchange requests

### Requirement: One exchange at a time

The SDK SHALL run at most one exchange at a time per client. A caller that needs a token while an exchange is in flight SHALL wait for that exchange and use its result, success or failure, rather than start another. This holds for poll refreshes, manual refreshes, and the exchange after a `401`. A load that runs on the thread of the flag read that started it, after the client's first exchange has completed, SHALL NOT wait (see "Flag reads do not wait for exchanges after the first"); an exchange it starts is still the one exchange at a time.

Because every waiter shares the exchange, each exchange attempt, including the call to the token source and the token request, SHALL be bounded by a timeout the SDK chooses. A source that times out fails with `subject_token_unavailable`. A token request that times out fails with `network_error`.

#### Scenario: Concurrent refreshes share one exchange
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds after a delay of "2 seconds"
- **WHEN** two flag definition loader refreshes start at the same time
- **THEN** the mock server should receive 1 token exchange request
- **AND** every flag definitions request header "Authorization" should equal "Bearer workload-token-1"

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

### Requirement: A failed exchange never stops flag evaluation

A failed exchange SHALL NOT crash the application, SHALL NOT clear loaded definitions, SHALL NOT stop background polling or change its schedule, and SHALL NOT throw or return an error from background polling or from flag evaluation. The SDK SHALL keep the loaded definitions and keep using its current workload token for definitions requests while that token is valid, which means before its expiry. When the token has expired and no exchange succeeds, the SDK SHALL skip definitions requests and keep evaluating flags from the loaded definitions. When no definitions are loaded, flags SHALL behave as they do before the first successful definitions load.

A manual refresh whose completion the caller can observe (see "Awaiting a manual definition refresh" in `flag-definition-loader`) SHALL report its outcome as follows:

- When the refresh has no valid workload token and cannot get one, because an exchange failed or because it is before the retry time of an earlier failed exchange, the SDK sends no definitions request, and the refresh SHALL report a failure. The same holds when a definitions request got a `401` and the exchange in step 2 or 5 of "Unauthorized definitions responses" failed, so the SDK did not send the request again. In both cases the failure SHALL be, or carry, the exchange error of the most recent failed exchange (see "Exchange errors").
- When an exchange fails and the cached token is still valid, the SDK sends the definitions request with the cached token, and the refresh SHALL report the outcome of that request only. If the request succeeds, the refresh SHALL report success.
- When a `401` ends the refresh (steps 3 and 4 of "Unauthorized definitions responses", and a second `401`), the refresh SHALL report a failure, as it does for any unsuccessful status.

A failed exchange reaches the exchange callback and the logs in every case.

#### Scenario: A failed refresh keeps the definitions and the current token
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the flag definition loader has refreshed once
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock token endpoint will fail every exchange with status 503 and no error code
- **WHEN** the SDK clock advances by "50 minutes"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive more than 1 token exchange request
- **AND** the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"
- **AND** local feature flag definitions should still include flag "beta-ui"
- **AND** the refresh should not throw

#### Scenario: An expired token stops definitions requests but not evaluation
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the flag definition loader has refreshed once
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock token endpoint will fail every exchange with status 503 and no error code
- **WHEN** the SDK clock advances by "61 minutes"
- **AND** the flag definition loader refreshes
- **THEN** no flag definitions request should be sent after the token expired
- **AND** the flag "beta-ui" should evaluate locally without a remote feature flag evaluation request

#### Scenario: An awaited manual refresh reports a failed exchange when no token is valid
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the SDK exposes a manual definition refresh with an observable completion
- **AND** the mock token endpoint will refuse every exchange with status 400 and error code "workload_no_matching_policy"
- **WHEN** the manual definition refresh completes
- **THEN** the refresh should report a failure
- **AND** the SDK should report a workload identity error with code "workload_no_matching_policy" and terminal true
- **AND** no direct flag definition API request should be sent

#### Scenario: An awaited manual refresh succeeds on the cached token when the exchange fails
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the SDK exposes a manual definition refresh with an observable completion
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the flag definition loader has refreshed once
- **AND** the mock token endpoint will fail every exchange with status 503 and no error code
- **WHEN** the SDK clock advances by "50 minutes"
- **AND** the manual definition refresh completes
- **THEN** the refresh should not report a failure
- **AND** the last flag definitions request header "Authorization" should equal "Bearer workload-token-1"

### Requirement: Exchange errors

The SDK SHALL report each failed exchange as an error with a code, a terminal flag, a message, the HTTP status when there was a response, and details.

An exchange that the SDK cancels because the client is shutting down, such as when a shutdown deadline passes while the exchange is in flight, is not a failed exchange. The SDK SHALL NOT report it as an exchange error, log it, pass it to the exchange callback, or set a retry time for it. An exchange that runs out of the SDK's own exchange timeout is a failed exchange, as "One exchange at a time" requires.

The code SHALL be the `error_code` field of the error body when present, and otherwise its OAuth `error` field. PostHog sends `error_code` values such as `workload_no_matching_policy`, `workload_policy_request_pending`, `workload_issuer_not_allowed`, `workload_audience_mismatch` and `workload_token_invalid`. The SDK SHALL NOT map or rename a server code, and SHALL accept codes it does not know. The SDK SHALL use its own codes only when there is no server code:

| Code | When |
|---|---|
| `subject_token_unavailable` | The token source failed. |
| `network_error` | No response arrived, including a timeout. |
| `rate_limited` | A `429` with no code. |
| `server_error` | A `5xx` with no code, or a `200` the SDK cannot read. |
| `exchange_rejected` | Any other refusal with no code. |

The status, not the code, decides the terminal flag. A `429`, a `5xx`, a `200` the SDK cannot read, a network error and a token source failure are transient. Every other status that is not `200`, such as a `4xx` or an unfollowed redirect, is terminal.

The message SHALL be the server's `error_description` when present. The details SHALL carry every field of the error body other than `error`, `error_code` and `error_description`, unchanged. PostHog puts extra fields, such as an approval URL, at the top level of the body.

The SDK's own messages for a failed token source SHALL follow "File token source" and "Google Cloud metadata token source". The server's description covers the rest. No error, message or log line SHALL contain a subject token or a workload token.

#### Scenario: A policy refusal is terminal and carries the server's details
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will refuse the next exchange with status 400 and error code "workload_policy_request_pending" and approval URL "https://us.posthog.com/approve/example"
- **WHEN** the flag definition loader refreshes
- **THEN** the SDK should report a workload identity error with code "workload_policy_request_pending" and terminal true
- **AND** the error details should include "https://us.posthog.com/approve/example"

#### Scenario: A wrong audience names the expected audience
- **GIVEN** the SDK is initialized with token "test-token", host "https://us.i.posthog.com", and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will refuse the next exchange with status 400 and error code "workload_audience_mismatch" and a description naming audience "https://us.posthog.com"
- **WHEN** the flag definition loader refreshes
- **THEN** the SDK should report a workload identity error with code "workload_audience_mismatch" and terminal true
- **AND** the error message should contain "https://us.posthog.com"

#### Scenario: Tokens never reach the logs
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the token file contains "subject-token-secret"
- **AND** the mock token endpoint will issue workload token "workload-token-secret" expiring in 3600 seconds
- **AND** the mock server will fail every flag definition request with status 401
- **WHEN** the flag definition loader refreshes
- **THEN** no SDK log line should contain "subject-token-secret"
- **AND** no SDK log line should contain "workload-token-secret"

### Requirement: Exchange retry timing

After a failed exchange, the SDK SHALL NOT start another exchange before the failure's retry time. An exchange at the retry time itself is allowed. This holds for the exchange after a `401` too (see "Unauthorized definitions responses"). It SHALL check the retry time before definitions requests, as it checks the refresh point, and SHALL NOT run a separate timer. The retry time SHALL be:

- **Terminal errors:** 5 minutes after the failure.
- **A `429`:** the time the `Retry-After` header gives, in seconds or as an HTTP date. The SDK SHALL NOT wait longer than 1 hour for a `Retry-After`, so a wrong header cannot stop exchanges for longer. A `Retry-After` that is missing, unreadable, zero, negative or in the past counts as absent, and the transient backoff below applies.
- **Other transient errors, a `5xx` included:** an exponential backoff with random jitter. The SDK SHALL ignore `Retry-After` on a `5xx`, so a failing server cannot stop exchanges for longer than the backoff allows. The delay SHALL grow with each transient failure since the last successful exchange, from an initial delay the SDK chooses, and SHALL NOT exceed 5 minutes. A terminal failure SHALL NOT advance the backoff.

A successful exchange SHALL reset the backoff and clear the retry times of earlier failures. The retry time applies to every refresh path, a manual refresh included.

The SDK SHALL log a terminal failure and a `subject_token_unavailable` failure at error level, with the message and details. These failures need someone to change something, such as a trust policy or a token volume. The SDK SHALL log such a failure once, and SHALL NOT log it again on later failures until a failure it logs at error level has a different code or an exchange succeeds. The SDK MAY log other transient failures at warning level on every failure.

#### Scenario: A terminal error retries every 5 minutes and logs once
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** the mock token endpoint will refuse every exchange with status 400 and error code "workload_no_matching_policy"
- **AND** the flag definition loader has refreshed once
- **WHEN** the SDK clock advances by "4 minutes"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 1 token exchange request
- **WHEN** the SDK clock advances by "1 minute"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 2 token exchange requests
- **AND** the SDK should record one error log about the missing trust policy

#### Scenario: Transient failures back off up to 5 minutes
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
- **AND** the mock token endpoint will fail every exchange with status 503 and no error code
- **WHEN** the flag definition loader refreshes every "10 seconds" for "30 minutes" of SDK clock time
- **THEN** every failed exchange result should have code "server_error" and terminal false
- **AND** every failed exchange result should have a retry time no more than 5 minutes after its failure
- **AND** no token exchange request should be sent before the retry time of the failure before it

#### Scenario: A 429 honours Retry-After
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** the mock token endpoint will answer the next exchange with status 429, no error code, and header "Retry-After" set to "120"
- **AND** the flag definition loader has refreshed once
- **WHEN** the SDK clock advances by "90 seconds"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 1 token exchange request
- **AND** the exchange callback should receive a failed result with code "rate_limited" and retry time "2025-01-01T00:02:00Z"
- **WHEN** the SDK clock advances by "30 seconds"
- **AND** the flag definition loader refreshes
- **THEN** the mock server should receive 2 token exchange requests

#### Scenario: A 5xx ignores Retry-After
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** the mock token endpoint will answer the next exchange with status 503, no error code, and header "Retry-After" set to "3600"
- **WHEN** the flag definition loader refreshes
- **THEN** the exchange callback should receive a failed result with code "server_error" and a retry time no more than 5 minutes after the failure

### Requirement: Exchange callback

When `onExchange` is set, the SDK SHALL call it after each exchange attempt, except one it cancels because the client is shutting down (see "Exchange errors"), with one of:

- an exchanged result, with the new token's expiry
- a failed result, with the error (see "Exchange errors") and the retry time (see "Exchange retry timing")

The callback SHALL NOT receive the subject token or the workload token. An exception or error from the callback SHALL be logged and SHALL NOT change the exchange's outcome, stop the refresh, or reach the caller of any SDK method. The SDK MAY call the callback on any thread or task, and MAY call it synchronously or asynchronously.

#### Scenario: The callback reports success and failure
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** the mock token endpoint will refuse the next exchange with status 400 and error code "workload_no_matching_policy"
- **AND** the flag definition loader has refreshed once
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **WHEN** the SDK clock advances by "5 minutes"
- **AND** the flag definition loader refreshes
- **THEN** the exchange callback should receive a failed result with code "workload_no_matching_policy" and retry time "2025-01-01T00:05:00Z"
- **AND** the exchange callback should then receive an exchanged result with expiry "2025-01-01T01:05:00Z"
- **AND** no exchange callback result should contain "workload-token-1"

#### Scenario: A throwing callback does not stop the refresh
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source and an exchange callback that throws
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** the refresh should not throw

### Requirement: Capture and remote flag evaluation keep the project token

Workload identity SHALL NOT change how the SDK sends events or evaluates flags remotely. Capture requests and `/flags` requests SHALL keep authenticating with the public project token exactly as they do without workload identity, SHALL NOT carry the workload token, and SHALL NOT wait for or trigger an exchange. An SDK configured with a personal API key or a project secret key, or with no privileged auth, SHALL behave as it did before this capability.

#### Scenario: Capture and remote flags do not use the workload token
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the flag definition loader has refreshed once
- **WHEN** capture is called with event "Save" and distinct ID "user-123"
- **AND** the remote feature flag "remote-only" is evaluated for distinct ID "user-123"
- **AND** flush is called
- **THEN** the ingestion request should include token "test-token"
- **AND** the remote feature flag evaluation request should include token "test-token"
- **AND** no request other than a flag definitions request should carry header "Authorization" with value "Bearer workload-token-1"
- **AND** the mock server should receive 1 token exchange request
