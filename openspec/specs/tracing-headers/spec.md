# Tracing Headers Specification

## Purpose

Tracing headers let client-side SDKs attach the current PostHog analytics context to outgoing
application HTTP requests so server-side SDKs can correlate backend events, exceptions, LLM/AI
calls, and request metadata back to the same frontend user/session/replay. This is an analytics
correlation feature, not a distributed tracing or authentication mechanism.

The canonical PostHog tracing headers are:

| Header | Meaning | Server-side use |
| --- | --- | --- |
| `X-POSTHOG-DISTINCT-ID` | Current frontend distinct id | Request context `distinctId`; used as event `distinct_id` only when no explicit capture id or stronger authenticated application context is supplied |
| `X-POSTHOG-SESSION-ID` | Current frontend session id | Request context `sessionId`; emitted as event property `$session_id` |

A client SDK MAY also propagate the W3C `traceparent` header, under its own separate opt-in
target list, so the application's backend can continue a trace from the browser request. That
header is consumed by the application's tracing backend, not by a PostHog SDK.

HTTP header names are case-insensitive. SDKs MAY preserve their platform's conventional casing on
write, but server-side readers MUST accept any framework-normalized casing.

## Applicability

`both` — client-side SDKs produce tracing headers for selected outgoing application requests, and
server-side SDKs consume tracing headers through request-scoped middleware or framework helpers.

### Client vs. server responsibilities

| Concern | Client-side SDKs | Server-side SDKs |
| --- | --- | --- |
| Direction | Inject headers into outgoing requests to application backends. | Extract headers from incoming application requests. |
| Configuration | Disabled by default; enabled with an allow-list of hostnames or an equivalent explicit opt-in. | Middleware/helper opt-in; framework integrations may enable extraction by default once installed. |
| Values | Current distinct id and active session id. | Sanitized request-local context values. |
| Trust model | Headers are client-controlled and may be overwritten on allow-listed requests. | Headers are untrusted analytics context only; never authentication or authorization evidence. |
| Propagation | Fetch/XHR/URLSession/OkHttp or equivalent HTTP client interception. | Request-local context (`AsyncLocalStorage`, `contextvars`, `AsyncLocal<T>`, `context.Context`, thread/request-local storage, or equivalent). |

## Public/configuration surface

There is no single cross-SDK method name. Canonical public surfaces are:

- **Client configuration:** an option equivalent to `tracing_headers` / `tracingHeaders` containing
  hostnames for which the SDK should inject PostHog tracing headers. Hostnames are matched exactly
  after normalization; ports, schemes, paths, and wildcard subdomains are not part of the canonical
  match.
- **Client traceparent targets:** a separate option equivalent to `trace_propagation_targets`
  holding the origins or hostnames that receive a W3C `traceparent`. It is independent of the
  tracing-header allow-list and unset by default.
- **Client interceptor installation:** platforms that cannot patch global HTTP primitives safely MAY
  require the application to install an SDK-provided HTTP interceptor/wrapper (for example OkHttp)
  or enable URLSession swizzling/wrapping.
- **Server middleware/helpers:** a framework integration or request-context helper that extracts
  tracing headers and request metadata, runs request handling inside that context, and optionally
  autocaptures exceptions.
- **Server context APIs:** lower-level SDKs MAY expose explicit `withContext` / `enterContext` /
  request-context data helpers for frameworks that cannot use a bundled middleware.

Legacy client SDK aliases are allowed for backwards compatibility, but new SDKs SHOULD expose a
clear public tracing-header host allow-list rather than a broad boolean "all hosts" switch.

## Behavior

### Client-side production

1. **Disabled by default.** The SDK does not add tracing headers unless the application explicitly
   enables the feature for one or more hostnames, or installs an explicitly configured interceptor.
2. **Exact hostname allow-list.** For each outgoing application HTTP request, parse the destination
   hostname and inject headers only when it matches a configured hostname after trimming and
   case-normalization. Do not match by URL path, scheme, port, suffix, or subdomain wildcard unless
   an SDK documents an additional platform-specific extension.
3. **Inject current values at request time.** Read the distinct id and session id when
   the request is made, not when the HTTP primitive was patched, so changes from bootstrap,
   `identify`, `reset`, or session rotation are reflected.
4. **Header set.** Add `X-POSTHOG-DISTINCT-ID` when the current distinct id is present. Add
   `X-POSTHOG-SESSION-ID` when an active session id is present.
5. **Overwrite stale tracing headers on matched requests.** When a matched request already contains
   PostHog tracing headers, replace them with the SDK's current values. Do not mutate the caller's
   original header collection if the platform supports immutable/copy-on-send request objects.
6. **Leave unmatched requests untouched.** Requests to unlisted hosts must not gain or modify
   PostHog tracing headers.
7. **Fail open.** If URL parsing, header construction, or SDK state lookup fails, send the original
   request without tracing headers rather than breaking application network traffic.
8. **Preserve HTTP semantics.** Interception must preserve method, body, credentials/cookies,
   abort/signal handling, request cloning semantics, and downstream errors.

### Server-side consumption

1. **Create request-scoped context.** Middleware/helpers create context for the lifetime of a single
   incoming request and propagate it through async work started by that request.
2. **Read headers case-insensitively.** Recognize `X-POSTHOG-DISTINCT-ID` and
   `X-POSTHOG-SESSION-ID` regardless of framework header casing or normalization.
3. **Sanitize values before storing context.** Accept string values only (or the first valid string
   in an array-valued header), trim surrounding whitespace, remove control characters, cap each
   value at a bounded length such as 1000 characters, and treat empty results as missing.
4. **Store analytics context.** Valid values become request context `distinctId` and `sessionId`.
   `sessionId` is also represented as `$session_id` in context properties.
5. **Capture request metadata where available.** Middleware SHOULD add safe request metadata such as
   `$current_url`, `$request_method`, `$request_path`, `$user_agent`, `$ip`, and, for exception
   events where known, `$response_status_code`. `$current_url` leaves out the query string; see
   "Server request metadata omits the query string".
6. **Apply capture precedence.** Explicit per-call `distinct_id` / `distinctId` wins over request
   context. Explicit event properties win over context-derived properties, including `$session_id`.
7. **Use context only as fallback identity.** If a server capture inside a request has no explicit
   distinct id, the SDK MAY use request context distinct id. If no explicit or context distinct id
   exists, SDKs that support personless server capture SHOULD generate a random id for the event and
   set `$process_person_profile = false` unless the caller explicitly supplied that property.
8. **Require identity for feature-flag evaluation.** If server-side feature-flag evaluation
   (`evaluateFeatureFlags`, `getAllFlags`, or equivalent) is called with no explicit distinct id and
   request context also has no distinct id, the SDK MUST return an empty/no-op evaluation result and
   MUST NOT make a feature-flag request or emit `$feature_flag_called` events. Unlike capture, flag
   evaluation must not invent a random distinct id because doing so would evaluate flags for an
   unrelated synthetic user.
9. **Never trust headers for security.** Tracing header identity must not be used for authentication,
   authorization, account lookup, tenant isolation, or security decisions. Authenticated framework
   user context, when deliberately configured by the application, may override or supersede tracing
   header identity.
10. **Exception autocapture preserves semantics.** Middleware that autocaptures exceptions includes
   request context and tracing-derived properties, but it must rethrow or pass the exception to the
   framework's normal error handling and must not swallow it.
11. **Request isolation.** Concurrent requests must not leak tracing context into each other or into
    later background work unless the application explicitly carries that context forward.
12. **Optional cookie fallback.** A server SDK may offer an off-by-default option that reads the
    session id and the distinct id from the posthog-js cookie when a request has neither tracing
    header. An anonymous visitor's cookie distinct id is used with `$process_person_profile = false`. See the "Optional posthog-js cookie fallback" requirement.

## State & lifecycle

### Client-side state read

- current distinct id
- current session id
- configured tracing-header hostname allow-list
- enabled/installed interceptor state

### Client-side state written

- patched/wrapped HTTP primitive state or interceptor installation state
- no analytics event state is written merely because headers were injected

### Server-side state read

- incoming request headers
- optionally, the posthog-js persistence cookie and consent cookie, when the cookie fallback is on
- optional authenticated application user context
- request metadata
- current request-local PostHog context

### Server-side state written

- request-local PostHog context values (`distinctId`, `sessionId`, `properties`)
- context-derived event properties during capture
- optional exception autocapture bookkeeping

## Error handling

- Client injection failures must not break application requests.
- Server extraction failures, malformed headers, or unsupported header value shapes are treated as
  missing context, not as request or capture failures.
- Capture and exception behavior should remain fire-and-forget: tracing context errors are logged at
  most and must not throw to application code.
- Server middleware must not swallow application exceptions while trying to capture them.

## Concurrency & ordering guarantees

- Client header values are snapshots taken at the time each request is sent.
- Server request contexts are isolated per request/task/fiber/thread according to platform
  conventions.
- Captures inside a request observe the context active for that request. Captures outside any
  request context behave like ordinary server captures and do not inherit stale headers.

## Interactions

- **`capture`** — server captures may use context distinct id and context `$session_id` when
  explicit values are absent.
- **`capture-exception`** — server middleware may attach tracing/request context to exception events.
- **Feature-flag evaluation** — server evaluators may use request context distinct id when no
  explicit distinct id is supplied, but return an empty/no-op result when neither source is present.
- **`get-distinct-id` / `get-session-id`** — client header injection reads the same ambient values
  exposed by these public getters.
- **`session-manager`** — supplies session ids where available.
- **`reset` / `identify`** — future client requests use the updated distinct/session values because
  headers are read at request time.
- **Session replay and AI/LLM analytics** — tracing headers let backend events and generations link
  back to the frontend session/replay that initiated the request.

## Requirements

### Requirement: Client-side tracing header injection

The SDK SHALL provide an opt-in way for client applications to inject PostHog tracing headers into
outgoing requests to configured application backend hostnames.

#### Scenario: allowlisted client request receives tracing headers
- **GIVEN** tracing headers are enabled for hostname "api.example.com"
- **AND** the current distinct id is "user-123"
- **AND** the current session id is "session-123"
- **WHEN** the application sends a request to "https://api.example.com/v1/work"
- **THEN** the request includes `X-POSTHOG-DISTINCT-ID: user-123`
- **AND** the request includes `X-POSTHOG-SESSION-ID: session-123`

#### Scenario: unlisted client request is untouched
- **GIVEN** tracing headers are enabled for hostname "api.example.com"
- **WHEN** the application sends a request to "https://other.example/v1/work"
- **THEN** the request does not include PostHog tracing headers

#### Scenario: client reads identity at request time
- **GIVEN** tracing headers are enabled for hostname "api.example.com"
- **AND** the distinct id changes from "anonymous-1" to "user-123" after the HTTP primitive was patched
- **WHEN** the application sends a request to "https://api.example.com/v1/work"
- **THEN** the request includes `X-POSTHOG-DISTINCT-ID: user-123`

### Requirement: Client injection fails open and keeps the request intact

A client SDK that injects tracing headers SHALL NOT change whether, or how, an application request
is sent. When the SDK cannot prepare its tracing headers for a matched request — URL parsing, SDK
state lookup, or header construction fails — it SHALL send the request as the application built
it, without PostHog tracing headers, and SHALL NOT throw to application code.

A value the platform's HTTP stack cannot carry as a header is such a failure, not a reason to send
part of the set. A distinct id is caller-supplied and may hold characters a header value cannot:
`identify()` accepts any string, while a browser `Headers` value is limited to Latin-1. When the
current distinct id cannot be set as a header value, the SDK SHALL omit **every** PostHog tracing
header for that request — the distinct-id header, the session-id header, and any platform
window-id header — rather than sending the remaining ones. A session id without a distinct id
would stop a server from resolving the person another way, such as the posthog-js cookie fallback,
and would make a cross-origin request need CORS permission for headers the application otherwise
never sends.

Preserving the request includes its body. A platform that builds a copy of the caller's request
object in order to set headers on it, as the browser does for `fetch(Request)`, SHALL send that
copy even when header preparation fails, because constructing it has already consumed the
caller's body and the original can no longer be sent.

A W3C `traceparent` the SDK propagates under its own target list is independent of the PostHog
tracing headers and SHALL still be added when its own targets match.

#### Scenario: a distinct id that cannot be a header value sends no tracing headers
- **GIVEN** tracing headers are enabled for hostname "api.example.com"
- **AND** the current distinct id is a string the platform cannot send as a header value
- **AND** an active session id exists
- **WHEN** the application sends a request to "https://api.example.com/v1/work"
- **THEN** the request is sent and reaches the server
- **AND** the request includes no `X-POSTHOG-DISTINCT-ID`
- **AND** the request includes no `X-POSTHOG-SESSION-ID` and no window-id header
- **AND** the application's own headers are unchanged

#### Scenario: a request keeps its body when tracing headers cannot be prepared
- **GIVEN** tracing headers are enabled for hostname "api.example.com"
- **AND** the current distinct id cannot be set as a header value
- **WHEN** the application sends a POST with a body to "https://api.example.com/v1/work", including through a request object the SDK copies to set headers on
- **THEN** the server receives the request once, with its method and body
- **AND** the SDK does not throw to the caller

#### Scenario: traceparent propagation is unaffected
- **GIVEN** tracing headers are enabled for hostname "api.example.com"
- **AND** traceparent propagation targets include "https://api.example.com"
- **AND** the current distinct id cannot be set as a header value
- **WHEN** the application sends a request to "https://api.example.com/v1/work"
- **THEN** the request includes a `traceparent` header
- **AND** the request includes no PostHog tracing headers

### Requirement: Server-side tracing header extraction

The SDK SHALL provide request-scoped server middleware or helpers that extract PostHog tracing
headers into analytics context for captures made while handling the request.

#### Scenario: server request context applies tracing headers to capture
- **GIVEN** server request context middleware is installed
- **AND** an incoming request has `X-POSTHOG-DISTINCT-ID: user-123`
- **AND** the request has `X-POSTHOG-SESSION-ID: session-123`
- **WHEN** `capture("Backend Work")` is called inside that request with no explicit distinct id
- **THEN** the enqueued event distinct id is "user-123"
- **AND** the event properties include `$session_id: session-123`

#### Scenario: explicit capture values override tracing context
- **GIVEN** server request context middleware stored tracing context distinct id "header-user"
- **AND** context properties include `$session_id: header-session`
- **WHEN** capture is called with distinct id "explicit-user" and property `$session_id: explicit-session`
- **THEN** the enqueued event distinct id is "explicit-user"
- **AND** the event properties keep `$session_id: explicit-session`

#### Scenario: capture without explicit or context distinct id is personless
- **GIVEN** server request context middleware is installed
- **AND** an incoming request has `X-POSTHOG-SESSION-ID: session-123`
- **AND** the request has no `X-POSTHOG-DISTINCT-ID`
- **WHEN** `capture("Backend Work")` is called inside that request with no explicit distinct id
- **THEN** the SDK enqueues a personless event with a generated distinct id
- **AND** the event properties include `$session_id: session-123`
- **AND** the event properties include `$process_person_profile: false` unless explicitly overridden

#### Scenario: feature-flag evaluation without explicit or context distinct id is empty
- **GIVEN** server request context middleware is installed
- **AND** an incoming request has no `X-POSTHOG-DISTINCT-ID`
- **WHEN** server-side feature-flag evaluation is called with no explicit distinct id
- **THEN** the SDK returns an empty/no-op evaluation result
- **AND** no feature-flag request is sent
- **AND** no `$feature_flag_called` event is enqueued

#### Scenario: malformed server headers are sanitized or omitted
- **GIVEN** server request context middleware is installed
- **WHEN** an incoming request contains tracing headers with whitespace, control characters, or overlong values
- **THEN** valid values are trimmed, stripped of control characters, and capped before capture context uses them
- **AND** empty or invalid values are omitted

#### Scenario: tracing header identity is not authentication
- **GIVEN** an incoming request has `X-POSTHOG-DISTINCT-ID: attacker-controlled-id`
- **WHEN** application authorization runs
- **THEN** the SDK does not treat the tracing header as proof of identity
- **AND** application-provided authenticated user context may override or supersede tracing header identity for analytics context

#### Scenario: request contexts are isolated
- **GIVEN** two server requests are handled concurrently with different PostHog tracing headers
- **WHEN** each request captures an event
- **THEN** each event uses only the tracing context from its own request

### Requirement: Optional posthog-js cookie fallback

A server SDK MAY offer an option that lets request middleware read the posthog-js persistence cookie when a request has neither tracing header. The option SHALL be off by default, because the server cannot read an opt-out that posthog-js stores in localStorage. When either tracing header is present, the middleware SHALL use headers only. Cookie-derived identity SHALL NOT be used for authentication or authorization.

#### Scenario: cookie fallback is off by default
- **GIVEN** server request context middleware is installed with default options
- **AND** an incoming request has no tracing headers and a live posthog-js cookie for the project
- **WHEN** `capture("Backend Work")` is called inside that request with no explicit distinct id
- **THEN** the event properties do not include the cookie session id

#### Scenario: tracing headers disable the cookie fallback
- **GIVEN** server request context middleware is installed with the cookie fallback on
- **AND** an incoming request has `X-POSTHOG-DISTINCT-ID: header-user` and no `X-POSTHOG-SESSION-ID`
- **AND** the request has a live posthog-js cookie with session id `cookie-session`
- **WHEN** `capture("Backend Work")` is called inside that request with no explicit distinct id
- **THEN** the enqueued event distinct id is "header-user"
- **AND** the event properties do not include `$session_id: cookie-session`

### Requirement: Cookie fallback identity and consent

With the fallback on, the middleware SHALL read only the configured project's cookie, `ph_<token>_posthog` with `+`, `/`, `=` in the token replaced by `PL`, `SL`, `EQ`. It SHALL ignore the cookie when the consent cookie `__ph_opt_in_out_<token>` is no-like, or absent under configured opt-out by default. It SHALL use the cookie `distinct_id` for identified and anonymous visitors.

#### Scenario: cookie fallback links an identified visitor
- **GIVEN** server request context middleware is installed with the cookie fallback on
- **AND** an incoming request has no tracing headers
- **AND** the posthog-js cookie has `distinct_id: user-123`, `$user_state: identified`, and a live `$sesid` with session id `session-123`
- **WHEN** `capture("Backend Work")` is called inside that request with no explicit distinct id
- **THEN** the enqueued event distinct id is "user-123"
- **AND** the event properties include `$session_id: session-123`

#### Scenario: opted-out visitors are not linked
- **GIVEN** server request context middleware is installed with the cookie fallback on
- **AND** an incoming request has no tracing headers and a live posthog-js cookie
- **AND** the consent cookie `__ph_opt_in_out_<token>` is `0`
- **WHEN** `capture("Backend Work")` is called inside that request with no explicit distinct id
- **THEN** the event uses neither the cookie distinct id nor the cookie session id

### Requirement: Cookie fallback anonymous visitors

When `$user_state` is not `identified`, or is absent, and the event uses the cookie `distinct_id`, the SDK SHALL set `$process_person_profile = false` unless the caller explicitly supplied that property. When an explicit or authenticated distinct id overrides the cookie `distinct_id`, the cookie `$user_state` SHALL NOT change `$process_person_profile`.

#### Scenario: cookie fallback keeps an anonymous visitor's distinct id without a new profile
- **GIVEN** server request context middleware is installed with the cookie fallback on
- **AND** an incoming request has no tracing headers
- **AND** the posthog-js cookie has `distinct_id: anon-123`, `$user_state: anonymous`, and a live `$sesid` with session id `session-123`
- **WHEN** `capture("Backend Work")` is called inside that request with no explicit distinct id
- **THEN** the enqueued event distinct id is "anon-123"
- **AND** the event properties include `$session_id: session-123`
- **AND** the event properties include `$process_person_profile: false` unless explicitly overridden

#### Scenario: an explicit distinct id overrides an anonymous cookie identity
- **GIVEN** server request context middleware is installed with the cookie fallback on
- **AND** an incoming request has no tracing headers
- **AND** the posthog-js cookie has `distinct_id: anon-123`, `$user_state: anonymous`, and a live `$sesid` with session id `session-123`
- **WHEN** capture is called inside that request with distinct id "explicit-user"
- **THEN** the enqueued event distinct id is "explicit-user"
- **AND** the cookie `$user_state` does not add `$process_person_profile: false` to the event

### Requirement: Cookie fallback session liveness

With the fallback on, the middleware SHALL use the `$sesid` session id only when the absolute age of its last activity is within the idle timeout and the absolute age of its start is within 24 hours. The two-item form starts at its last activity. The idle timeout defaults to 30 minutes, MAY be configured, and SHALL be clamped to 60 seconds through 10 hours.

#### Scenario: an idle session is not linked
- **GIVEN** server request context middleware is installed with the cookie fallback on and the default idle timeout
- **AND** an incoming request has no tracing headers
- **AND** the posthog-js cookie `$sesid` last activity is 31 minutes old
- **WHEN** `capture("Backend Work")` is called inside that request with no explicit distinct id
- **THEN** the event properties do not include the cookie session id

### Requirement: Existing request span receives analytics context

When the documented server tracing integration is enabled, the SDK SHALL add available request-context IDs to the active, recording request span after header extraction. It SHALL use `sessionId` and `posthogDistinctId`, as defined by the traces capability. This applies when the span started before PostHog request context existed.

#### Scenario: incoming span starts before header extraction
- **GIVEN** a recording request span is active before PostHog middleware runs
- **WHEN** the middleware extracts valid session and distinct IDs into request context
- **THEN** the exported request span has those IDs as `sessionId` and `posthogDistinctId`

### Requirement: Child spans snapshot analytics context

With the documented child-span integration installed, recording spans started inside an active request context SHALL receive its available IDs at span start. The captured values SHALL remain stable if context later changes or ends. Existing native PostHog span behavior remains governed by the traces capability.

#### Scenario: child span ends after its request context
- **GIVEN** a child span starts in request context with session ID "session-one"
- **WHEN** the request context ends and another request uses session ID "session-two"
- **AND** the original child span ends and is exported
- **THEN** that span has `sessionId` "session-one"

### Requirement: Span attributes take precedence over request headers

The bridge SHALL preserve existing span attributes, including at the span's attribute limit. It SHALL omit enrichment that would evict existing attributes. Header-derived identity SHALL remain fallback analytics context and SHALL NOT replace stronger application identity. It SHALL omit missing or empty IDs without generating IDs or creating a recording. The SDK SHALL document which application identity attributes its integration recognizes.

#### Scenario: explicit span attributes win
- **GIVEN** a request span already has explicit `sessionId` and `posthogDistinctId` attributes
- **WHEN** middleware extracts different IDs from the request headers
- **THEN** the explicit attributes remain unchanged

#### Scenario: span has no capacity for enrichment
- **GIVEN** a recording span already contains its maximum number of attributes
- **WHEN** request context offers a missing session or distinct ID
- **THEN** enrichment does not evict any existing attribute

#### Scenario: no session is available
- **WHEN** span enrichment runs with no session ID in request context
- **THEN** it does not add a `sessionId` attribute

### Requirement: Span enrichment respects request lifetime

Span enrichment SHALL use only the active request's context. Concurrent requests SHALL remain isolated. Work that starts a new span after its inherited request scope has ended SHALL NOT receive that ended scope's IDs unless the application explicitly establishes a new context. Already captured span attributes SHALL remain available after scope cleanup.

#### Scenario: concurrent requests use their own IDs
- **GIVEN** two concurrent requests have different session IDs
- **WHEN** each starts a child span
- **THEN** each exported child span has only its own request's session ID

#### Scenario: detached work starts a span after the request ends
- **GIVEN** detached async work inherited a request's execution context
- **AND** that request scope has ended
- **WHEN** the work starts a span without explicitly establishing a new PostHog context
- **THEN** the span does not receive the ended request's IDs

### Requirement: Span enrichment preserves application tracing

The SDK SHALL keep tracing dependencies optional, preserve application providers, processors, exporters, sampling, and request handling, and perform context enrichment on a best-effort basis. It SHALL NOT create spans just to attach IDs. Setup docs SHALL state supported runtimes, optional packages, middleware order, and any processor or listener registration needed for child spans.

#### Scenario: no tracing runtime is installed
- **WHEN** PostHog request-context middleware runs without a tracing runtime
- **THEN** request handling and existing analytics context behavior continue normally

#### Scenario: enrichment lookup fails
- **WHEN** reading the current span or PostHog context fails
- **THEN** the application request continues with its normal result or exception

#### Scenario: application samples out the request
- **WHEN** the application chooses not to record a request span
- **THEN** context enrichment does not change that sampling decision or create a replacement span

### Requirement: Client-side W3C traceparent propagation

A client SDK MAY propagate a W3C `traceparent` header on outgoing application requests, so the application's backend can continue a trace from the browser request. It SHALL be a separate opt-in from the PostHog tracing headers: its own target list, unset by default, usable with or without the tracing-header allow-list, and never inferred from it. An unexpected header fails CORS preflight, so each host SHALL opt in explicitly.

#### Scenario: propagation is off unless its own targets are set
- **GIVEN** tracing headers are enabled for "api.example.com" and traceparent propagation is not configured
- **WHEN** the application sends a request to "https://api.example.com/v1/work"
- **THEN** the request includes the PostHog tracing headers
- **AND** the request does not include a `traceparent` header

### Requirement: Traceparent target matching

Traceparent targets SHALL match exactly: a scheme-qualified entry matches that origin only, a bare entry matches that hostname, and nothing matches by suffix, subdomain, or path. An unlisted target SHALL NOT gain the header. Changes to the target list SHALL apply to later requests without reinstalling the interception, and the capability's fail-open rule applies unchanged.

#### Scenario: an unlisted target is untouched
- **GIVEN** traceparent propagation is enabled for "api.example.com"
- **WHEN** the application sends a request to "https://other.example/v1/work"
- **THEN** the request does not include a `traceparent` header

#### Scenario: a scheme-qualified entry matches that origin only
- **GIVEN** traceparent propagation is enabled for "https://api.example.com"
- **WHEN** the application sends a request to "http://api.example.com/v1/work"
- **THEN** the request does not include a `traceparent` header

### Requirement: Traceparent header generation

For each matching request the SDK SHALL generate a fresh `traceparent` of the form `00-<32 hex digit trace id>-<16 hex digit span id>-01`, with random lowercase-hex ids, neither all zeros, and SHALL NOT replace a `traceparent` the application already set. The SDK SHOULD draw the ids from a cryptographically secure source where the platform provides one. The propagated span id parents the server's root span; the SDK records no span of its own. An SDK that implements `traces` MAY propagate its active span's context instead, keeping the W3C version-00 format and the target gate.

#### Scenario: a listed target receives a sampled traceparent
- **GIVEN** traceparent propagation is enabled for "api.example.com"
- **WHEN** the application sends a request to "https://api.example.com/v1/work"
- **THEN** the request includes a `traceparent` header of the form `00-<32 hex digits>-<16 hex digits>-01`

#### Scenario: each request gets its own ids
- **GIVEN** traceparent propagation is enabled for "api.example.com"
- **WHEN** the application sends two requests to "https://api.example.com/v1/work"
- **THEN** the two requests carry different trace ids and different span ids

#### Scenario: an application traceparent is preserved
- **GIVEN** traceparent propagation is enabled for "api.example.com"
- **AND** the application sets its own `traceparent` on the request
- **WHEN** the request is sent to "https://api.example.com/v1/work"
- **THEN** the request carries the application's `traceparent` unchanged

### Requirement: Server request metadata omits the query string

Server middleware and request helpers SHALL NOT include the request's query string in a
`$current_url` they derive from an incoming request. Query strings carry values the application did
not choose to send to PostHog, such as reset tokens, OAuth codes and email addresses. Leaving out
the query SHALL NOT otherwise change the scheme, host or path the integration puts in
`$current_url`, except that a percent-encoded `?` or `#` in the request path SHALL stay encoded: an
encoded `%3F` is part of the path, not the start of a query, so an integration whose framework
exposes only a decoded path uses the raw path or re-encodes it. `$request_path` and `$pathname`
likewise exclude the query; this requirement does not govern whether they are percent-decoded.

Removing the query SHALL NOT fail the request, change how the application handles it, or throw to
application code. The SDK SHOULD build the value from request components the framework has already
parsed rather than re-parsing a URL or host with a stricter parser, because a platform URL parser
can reject hosts that the framework serves. If the SDK cannot produce a `$current_url` without the
query, including when such a parse fails, it SHALL omit the property.

This requirement covers only the `$current_url`, `$request_path` and `$pathname` values the
middleware derives. Other request properties an integration sends, such as `$referrer` or a
framework's filtered request parameters, are outside it. A `$current_url` the application passes
explicitly as an event property is sent as given, because explicit event properties win over
context-derived properties. Applications that need specific query parameters add them as their own
properties through the integration's extension point or explicit capture properties.

#### Scenario: the query string is left out of middleware `$current_url`
- **GIVEN** server request context middleware is installed
- **WHEN** a request for `https://app.example.com/orders/42?token=secret&email=a%40example.com` is handled
- **AND** `capture("Backend Work")` is called inside that request
- **THEN** the event property `$current_url` contains no `?` and no `token=secret`
- **AND** `$current_url` ends with `/orders/42`
- **AND** `$request_path`, where the SDK sets it, is `/orders/42`

#### Scenario: an encoded question mark in the path is kept
- **GIVEN** server request context middleware is installed
- **WHEN** a request for `https://app.example.com/files/a%3Fb?x=1` is handled
- **AND** `capture("Backend Work")` is called inside that request
- **THEN** the event property `$current_url` ends with `/files/a%3Fb`
- **AND** `$current_url` does not contain `x=1`

#### Scenario: a host the URL parser rejects does not fail the request
- **GIVEN** server request context middleware is installed
- **AND** the framework accepts the request's host, such as `[1:2]` when any host is allowed
- **WHEN** that request is handled
- **AND** `capture("Backend Work")` is called inside that request
- **THEN** the application handles the request as it would without the middleware
- **AND** the SDK does not throw to application code or capture an exception of its own
- **AND** a captured event either has a `$current_url` without the query or has no `$current_url`

#### Scenario: an explicit `$current_url` is sent as given
- **GIVEN** server request context middleware is installed
- **WHEN** a request for `https://app.example.com/orders/42?token=secret` is handled
- **AND** capture is called inside that request with property `$current_url: https://app.example.com/orders/42?ref=email`
- **THEN** the event property `$current_url` is `https://app.example.com/orders/42?ref=email`
