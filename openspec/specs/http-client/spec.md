# HTTP Client Specification

## Purpose

`http-client` is the internal transport layer that turns prepared SDK payloads into HTTP requests to PostHog endpoints.

It is responsible for:

- choosing the correct endpoint (legacy `/batch` and `/capture`, capture v1 `/i/v1/analytics/events` and `/i/v1/ai/events`, `/flags`, `/decide`, remote-config/local-evaluation endpoints, snapshot/replay endpoints)
- serializing request bodies
- applying headers, timeouts, compression, and authentication
- executing the request through the host platform's HTTP stack
- surfacing success/failure information back to retry, caching, and higher-level components

## Applicability

`both` — both client and server SDKs use an internal HTTP transport, though the specific endpoints and integrations differ.

## Public signature(s)

No single public API.

Canonical internal operations look like:

```ts
sendBatch(events): Result
sendEvent(payload): Result
fetchFlags(context): Result
fetchRemoteConfig(): Result
```

Platform-specific implementations often split these into dedicated methods per endpoint.

## Behavior

1. **Build endpoint URLs from host configuration.**
   - Event ingestion uses `/batch` or `/capture` on legacy capture, and `/i/v1/analytics/events` (analytics) and `/i/v1/ai/events` (AI) on capture v1 (posthog-python 8.0, posthog-go v2, posthog-rs 1.0 and posthog-node 6.0).
   - Feature flags use `/flags` or `/decide`-family endpoints.
   - Remote config / local evaluation may use asset/API endpoints distinct from the ingestion host.
2. **Construct request bodies.**
   - Serialize event payloads, batched event arrays, flag request bodies, or local-evaluation/authenticated requests as JSON.
3. **Apply SDK headers and metadata.**
   - User-Agent / library identification
   - Content-Type / Accept
   - optional Content-Encoding (gzip on legacy capture; `gzip`, `deflate`, `br` or `zstd` on capture v1)
   - authentication headers for privileged endpoints where required; on capture v1 the project token travels as `Authorization: Bearer <token>`, never in the body
   - on capture v1, the per-request headers `PostHog-Sdk-Info`, `PostHog-Request-Id`, `PostHog-Attempt` and `PostHog-Request-Timestamp` (see `capture`, **Capture v1 request headers**)
4. **Apply timeouts and request configuration.**
   - Each endpoint family may use different timeout or cache/revalidation settings.
5. **Execute via platform HTTP stack.**
   - `fetch` in js-core-based SDKs
   - `URLSession` on iOS
   - `OkHttp` on Android
   - `UnityWebRequest` in Unity
   - `requests.Session` in Python
   - `HttpClient` in .NET
6. **Allow wrapper SDKs to delegate transport ownership instead of creating a second HTTP client.** Flutter's Dart layer forwards setup/config to the underlying native SDKs and delegates all runtime transport to those native/browser clients rather than implementing its own request stack.
7. **Translate HTTP failures into SDK-meaningful errors.**
   - Status codes and response bodies are surfaced so retry/caching layers can decide whether to retry, clear caches, or log errors.
   - Some transports parse `Retry-After` headers.
   - On capture v1 a 2xx body carries a per-event `results` map the retry layer reads (see `capture`), and the transport never follows a cross-origin or non-307/308 redirect for a capture request (see **Capture v1 transport**).
8. **Support endpoint-specific extras.**
   - gzip compression for batched event uploads
   - `$anon_distinct_id` / person/group properties for flag requests
   - conditional fetches / asset-host remapping / authenticated endpoints for config/definitions

## State & lifecycle

### State read

- SDK host / API key / personal API key config
- timeout / compression / custom transport configuration
- current identity/context for flag requests
- optional cached ETag / request metadata for conditional config fetches

### State written

Usually none directly, aside from transient request/response objects. Higher layers persist any returned metadata.

### Lifecycle behavior

- The HTTP client is created during SDK setup and reused by higher-level components.
- Some SDKs keep persistent session/connection pools for reuse across requests.
- Platform shutdown/disposal may close underlying clients or sessions.
- Wrapper SDKs may only bind to an existing transport owner. Flutter Web, for example, attaches to an already-initialized `posthog-js` instance instead of initializing a separate browser HTTP client from Dart.

## Error handling

- HTTP transport should surface status code failures, network errors, and timeouts without crashing application code.
- Non-2xx responses are converted into SDK-specific error types or result objects.
- Malformed URLs, serialization failures, or parsing failures are logged and returned as transport failures.
- Rate-limit metadata such as `Retry-After` is extracted when available.

## Concurrency & ordering guarantees

- The transport itself is typically stateless per request, but may share pooled clients/sessions.
- Ordering is not guaranteed by the transport layer; higher-level queue/batcher components determine submission order.
- Concurrent requests are allowed unless the higher layer intentionally serializes them.

## Interactions

- **retry-queue** uses HTTP failures and status codes to decide retry/backoff behavior.
- **feature-flag-cache** and **reload-feature-flags** depend on flag/decide/remote-config requests made by this layer.
- **persistent-storage** may persist metadata returned by HTTP-backed components (for example cached flags/request ids).
- **consent-gating** may prevent higher layers from calling the transport at all.
- **wrapper setup/config** may act only as a pass-through surface. Flutter serializes host/API/batching/privacy config into platform setup payloads and then relies on native/browser transports to perform the actual requests.
## Requirements
### Requirement: Canonical http-client behavior

The SDK SHALL implement the canonical `http-client` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: HTTP client sends ingestion requests with authentication and JSON payload
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and host "https://mock.posthog.test"
- **AND** the event queue contains events:
  | event | distinct_id |
  | Save  | user-123    |
- **WHEN** flush is called
- **THEN** the mock server should receive a request to an ingestion endpoint
- **AND** the request should include token "test-token"
- **AND** the request body should contain event "Save"

#### Scenario: HTTP client treats successful status codes as delivered
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server will accept the next ingestion request with status 200
- **AND** the event queue contains events:
  | event | distinct_id |
  | Save  | user-123    |
- **WHEN** flush is called
- **THEN** the event queue should be empty after a successful flush

#### Scenario: HTTP client reports retryable failures without throwing to capture callers
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server will fail the next ingestion request with status 503
- **WHEN** capture is called with event "Retry Me"
- **AND** flush is called
- **THEN** the call should not throw
- **AND** the event named "Retry Me" should remain queued for retry

### Requirement: Feature flag evaluation retry policy

The SDK SHALL apply a bounded, endpoint-specific retry policy to feature flag evaluation requests sent to `/flags` or an equivalent flag-evaluation endpoint. This policy is separate from the durable ingestion retry queue and applies to both client-side flag reloads and server-side direct flag evaluation when they use the remote flags endpoint.

A flag evaluation request SHALL retry when the SDK did not receive an HTTP/API response because request execution failed with a transient transport condition, such as a network error, connection reset/lost, timeout, DNS/socket/TLS transport failure, or equivalent platform error. A flag evaluation request SHALL also retry HTTP `502 Bad Gateway` and `504 Gateway Timeout` responses from the flags endpoint. SDKs MAY also treat response-body read failures before a valid flags response is available as transport failures. SDKs SHALL NOT retry serialization/programming errors that occur before a valid request can be sent. A connection refused by the destination (the server actively rejected the connection, for example `ECONNREFUSED` or `java.net.ConnectException`) is not a transient transport condition: the SDK SHALL NOT retry it and SHALL surface it as the flag error immediately. DNS, TLS, timeout, and connection reset/lost failures still retry.

A flag evaluation request SHALL NOT retry any HTTP/API status response from the flags endpoint other than `502 Bad Gateway` or `504 Gateway Timeout`. Non-retryable responses include `408 Request Timeout`, `429 Too Many Requests`, `500 Internal Server Error`, `503 Service Unavailable`, all other `5xx` responses, and all other non-2xx statuses. Those responses SHALL be surfaced to the feature-flag caller/cache layer according to the SDK's normal flag error behavior without issuing another flags request for the same evaluation.

The default retry budget SHALL be one retry after the initial attempt (two total attempts). SDKs that expose a flag-request retry configuration SHALL interpret `0` retries as disabled and SHALL bound any configured retry count so the SDK never retries indefinitely.

Retries SHALL use exponential backoff starting at 300ms before the first retry, then 600ms before the second retry, doubling for each later retry. SDKs MAY cap the delay to an implementation-defined maximum to preserve bounded behavior. The retry SHALL resend the same flag evaluation endpoint, request body, and evaluation context as the failed attempt; it SHALL NOT enqueue a durable event or change feature-flag called tracking by itself.

#### Scenario: Flags request retries one transient transport failure by default (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the current distinct id is "user-123"
- **AND** the next feature flag request will fail with a transient transport timeout before any HTTP response
- **AND** the following feature flag request will return feature flags:
  | key     | value |
  | beta-ui | true  |
- **WHEN** feature flags are loaded from the remote flags endpoint
- **THEN** exactly 2 feature flag requests should be sent
- **AND** the first retry should not be sent before 300ms have elapsed
- **AND** cached feature flags should include:
  | key     | value |
  | beta-ui | true  |

#### Scenario: Flags request does not retry a refused connection (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the current distinct id is "user-123"
- **AND** the next feature flag request will fail with connection refused before any HTTP response
- **WHEN** feature flags are loaded from the remote flags endpoint
- **THEN** exactly 1 feature flag request should be sent

#### Scenario: Flags request retries transient gateway HTTP status errors by default (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the current distinct id is "user-123"
- **AND** the next feature flag request will fail with HTTP status <status>
- **AND** the following feature flag request will return feature flags:
  | key     | value |
  | beta-ui | true  |
- **WHEN** feature flags are loaded from the remote flags endpoint
- **THEN** exactly 2 feature flag requests should be sent
- **AND** the first retry should not be sent before 300ms have elapsed
- **AND** cached feature flags should include:
  | key     | value |
  | beta-ui | true  |
  Examples:
  | status |
  | 502    |
  | 504    |

#### Scenario: Flags request does not retry non-transient HTTP status errors (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the next feature flag request will fail with HTTP status 503
- **WHEN** feature flags are loaded from the remote flags endpoint
- **THEN** exactly 1 feature flag request should be sent
- **AND** cached feature flags should still include:
  | key     | value |
  | beta-ui | true  |
- **AND** the call should not throw in normal client reload operation

#### Scenario: Zero configured flag retries disables retry (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and feature flag request max retries 0
- **AND** the next feature flag request will fail with a transient transport timeout before any HTTP response
- **WHEN** feature flags are loaded from the remote flags endpoint
- **THEN** exactly 1 feature flag request should be sent

#### Scenario: Configured flag retries use 300ms exponential backoff (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and feature flag request max retries 2
- **AND** the next 2 feature flag requests will fail with transient transport timeouts before any HTTP response
- **AND** the following feature flag request will return feature flags:
  | key     | value |
  | beta-ui | true  |
- **WHEN** feature flags are loaded from the remote flags endpoint
- **THEN** exactly 3 feature flag requests should be sent
- **AND** the first retry should not be sent before 300ms have elapsed
- **AND** the second retry should not be sent before 600ms have elapsed after the first retry
- **AND** cached feature flags should include:
  | key     | value |
  | beta-ui | true  |

### Requirement: Capture v1 transport

An SDK that delivers events through capture v1 SHALL build the capture URL as `{host}/i/v1/analytics/events` (and `{host}/i/v1/ai/events` for the AI lane), SHALL send the project token only as `Authorization: Bearer <token>`, and SHALL send the header set defined in `capture` (**Capture v1 request headers**) on every attempt.

The SDK MAY compress the body with `gzip`, `deflate`, `br` or `zstd`, offering only the codecs its runtime provides, and SHALL then set `Content-Encoding` to exactly that token. It SHALL NOT use legacy encodings (`gzip-js`, `lz64`, `base64`) or a `?compression=` query parameter on capture v1. If local compression fails, the SDK MAY send the body uncompressed without `Content-Encoding`. Each delivery lane SHALL have its own compression setting; the analytics setting SHALL NOT change AI uploads. The default is the SDK's choice: posthog-python, posthog-go and posthog-rs default to no compression; posthog-node defaults to gzip, and client SDKs default to gzip as **Request body compression and opt-out** requires.

For capture requests the transport SHALL follow a redirect only when the status is `307` or `308` and the target has the same origin (scheme, host and port) as the configured host, at most five times, resending the same method, headers and body. Any other redirect, a cross-origin target or a sixth hop is a terminal failure of that request. A caller-supplied HTTP client either keeps its own redirect policy or, where the SDK can intercept its redirects, gets this same rule applied to capture requests; both are compliant.

Known gap: posthog-react-native 5.0 follows every redirect the platform follows, including a cross-origin target and a `301`, `302` or `303` that turns the `POST` into a `GET`. React Native's `fetch` follows redirects before the SDK sees a response, and on react-native-web `redirect: 'manual'` returns an opaque response with status `0` that hides a `307` or `308`, so the batch would be dropped.

Legacy capture: the token was sent as `api_key` in the body and most SDKs followed the HTTP library's default redirect policy, which can turn a `POST` into a `GET` or send the body to another host.

#### Scenario: A compressed request declares exactly its encoding (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and compression "gzip" and flush threshold 1
- **WHEN** capture is called with distinct id "user-123" and event "Compressed"
- **AND** pending captures are flushed
- **THEN** a received request header "Content-Encoding" should equal "gzip"
- **AND** the first request body should decompress as gzip into a JSON object with an array "batch"
- **AND** the first request path should not contain "compression="

#### Scenario: An uncompressed request sends no Content-Encoding (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key", flush threshold 1, and compression disabled
- **WHEN** capture is called with distinct id "user-123" and event "Plain"
- **AND** pending captures are flushed
- **THEN** the first request header "Content-Encoding" should be absent
- **AND** the first request body should parse as a JSON object with an array "batch"

#### Scenario: A same-origin 308 is followed with the same body (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the mock answers the first request to "/i/v1/analytics/events" with status 308 and a Location of "/i/v1/analytics/events/" on the same origin
- **WHEN** capture is called with distinct id "user-123" and event "Moved"
- **AND** pending captures are flushed
- **THEN** exactly 2 requests should have been received
- **AND** the second request path should equal "/i/v1/analytics/events/"
- **AND** the second request method should equal "POST"
- **AND** the second request body should equal the first request body
- **AND** the second request should authenticate with bearer token "phc_test_key"

#### Scenario: A cross-origin or non-307/308 redirect is terminal (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the mock answers the first request with status <status> and a Location of "<location>"
- **WHEN** capture is called with distinct id "user-123" and event "Redirected"
- **AND** pending captures are flushed
- **AND** 2000 milliseconds elapse without a public SDK call
- **THEN** exactly 1 request should have been received
- **AND** no request should have been sent to "<location>"
- **AND** the SDK should report the event "Redirected" as not delivered
  Examples:
  | status | location                                           |
  | 301    | /i/v1/analytics/events/                            |
  | 302    | /i/v1/analytics/events/                            |
  | 307    | https://other.example.com/i/v1/analytics/events    |
  | 308    | http://mock.posthog.test:8081/i/v1/analytics/events |

### Requirement: Request body compression and opt-out

A client SDK that compresses outgoing request bodies SHALL use gzip, SHALL apply it by default, and SHALL expose a configuration option that turns compression off for the whole client, except a delivery lane that has its own compression setting (`capture-ai`, **AI lane configuration is scoped to the AI lane**). A client SDK MAY send uncompressed, or use another encoding the server advertises, when gzip is unavailable on the platform or the server's remote configuration does not advertise gzip. A compressed request SHALL declare gzip with the `Content-Encoding: gzip` header where the transport can set it. A browser transport that must keep a CORS-simple request MAY send the gzip body without a declaration and rely on the server detecting gzip bodies, as posthog-js does.

The option MAY be an extensible encoding enum (`compression`, with a gzip default and a "none" member) or a boolean switch, named in the SDK's own style (for example `disable_compression`). New configuration surfaces SHOULD use the enum shape so further encodings can be added without another option. Whichever shape a client SDK ships, the default SHALL leave gzip enabled, so an app that sets nothing keeps the current behavior.

Server SDKs MAY default to no compression, MAY offer other encodings, and MAY expose compression as a positive or negative boolean or as an enum. The rules below apply to every SDK that compresses request bodies.

When compression is turned off, every request the SDK would otherwise have compressed SHALL carry the uncompressed body, plain JSON for JSON endpoints, and SHALL omit any gzip declaration. A browser unload beacon that must avoid a CORS preflight MAY instead send a CORS-simple body without gzip, such as base64 form data. Endpoints the SDK never compressed are unaffected, and so is a delivery lane that has its own compression setting. The set of compressed endpoints is SDK-specific and is not fixed by this requirement.

A client SDK's opt-out SHALL be reachable through configuration. An SDK that reserves `Content-Encoding` against caller-supplied custom headers SHALL NOT treat overriding that header as the way to disable compression.

When compression fails locally, for example when a gzip encoder throws, the SDK MAY send the uncompressed body instead of dropping the request. The SDK SHALL NOT silently downgrade to an uncompressed body and resend after a server rejects a compressed request; a server rejection is surfaced to the retry layer like any other failure, and opting out stays an explicit application decision.

#### Scenario: Compression is on by default (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and no compression configuration
- **AND** the event queue contains events:
  | event | distinct_id |
  | Save  | user-123    |
- **WHEN** flush is called
- **THEN** the ingestion request body should be gzip-compressed
- **AND** the decompressed request body should contain event "Save"

#### Scenario: Opting out sends a plain JSON body (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and compression turned off
- **AND** the event queue contains events:
  | event | distinct_id |
  | Save  | user-123    |
- **WHEN** flush is called
- **THEN** the ingestion request should not declare gzip
- **AND** the request body should parse as plain JSON containing event "Save"

#### Scenario: Opting out covers every endpoint the SDK compresses (@client)
- **GIVEN** the SDK is initialized with token "test-token" and compression turned off
- **WHEN** the SDK sends requests to each endpoint whose body it compresses by default, other than a delivery lane that has its own compression setting
- **THEN** none of those requests should declare gzip
- **AND** each request body should parse as plain JSON

#### Scenario: A server rejection does not silently disable compression (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and compression enabled
- **AND** the mock server will fail the next ingestion request with status 400
- **WHEN** capture is called with event "Save"
- **AND** flush is called
- **AND** capture is called with event "Next"
- **AND** flush is called
- **THEN** the SDK should not resend the "Save" payload uncompressed
- **AND** the ingestion request containing event "Next" should still be compressed with the configured encoding

### Requirement: Browser transport referrer

A browser transport SHALL NOT let a PostHog request carry the page's path or query string in its
`Referer` header, and SHALL leave the page's own referrer policy in charge of whether the page
origin is sent at all.

On a Fetch request the SDK SHALL set the request `referrer` to the document's origin followed by
`/` and SHALL NOT set `referrerPolicy`. A page served with `Referrer-Policy: no-referrer` then
sends no `Referer`, while a page with the default policy still sends its origin and never the path
or query. The SDK SHALL use the origin only when it can confirm that the URL-derived origin is the
document's real origin: `location.origin` is present, is not the string `"null"`, and equals
`window.origin`. Otherwise — an `about:` document, a sandboxed frame, or any other opaque-origin
document — the SDK SHALL set `referrerPolicy` to `strict-origin` and leave `referrer` unset,
because the URL-derived origin is not the document's own and WebKit would otherwise send the full
URL. `window.origin` is page-writable, so the SDK SHALL compare against it and SHALL NOT send it.

Caller-supplied fetch options SHALL still take precedence, so an app that sets its own `referrer`
or `referrerPolicy` keeps it. XHR and beacon transports SHALL NOT set a referrer of their own; the
page's policy already governs them.

Known consequence: on a `no-referrer` page served through a same-origin reverse proxy, requests
carry neither `Referer` nor `Origin`, so server-side domain checks that read them (the deprecated
session replay authorized domains setting, support-widget allowed domains) see no domain unless the
proxy adds an `Origin` header with the site's origin.

Server SDKs have no page referrer and are out of scope.

#### Scenario: A no-referrer page sends no Referer (@client)
- **GIVEN** a browser page served with the header `Referrer-Policy: no-referrer`
- **AND** the SDK is initialized with token "test-token" and an api host on the page's own origin
- **WHEN** the SDK sends its config, flags and capture requests through Fetch
- **THEN** none of those requests should carry a `Referer` header

#### Scenario: A default-policy page sends only its origin (@client)
- **GIVEN** a browser page at "https://app.example.com/private/page?token=secret" with no
  `Referrer-Policy` header
- **AND** the SDK is initialized with token "test-token" and an api host on the page's own origin
- **WHEN** the SDK sends its config, flags and capture requests through Fetch
- **THEN** each of those requests should carry the `Referer` header "https://app.example.com/"
- **AND** no request should carry the page's path or query string in `Referer`

#### Scenario: An opaque-origin document never sends its path (@client)
- **GIVEN** the SDK runs in a sandboxed frame whose document origin is opaque
- **WHEN** the SDK sends a request through Fetch
- **THEN** the request should have been sent with `referrerPolicy` "strict-origin" and no explicit
  `referrer`
- **AND** the request should not carry the frame's path or query string in `Referer`

#### Scenario: Caller-supplied fetch options win (@client)
- **GIVEN** the SDK is initialized with token "test-token" and fetch options that set
  `referrerPolicy` to "no-referrer"
- **WHEN** the SDK sends a request through Fetch
- **THEN** the request should have been sent with `referrerPolicy` "no-referrer"
