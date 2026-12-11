## Why

Server request middleware adds `$current_url` as "safe request metadata", but nothing says what
"safe" means for the URL, and the server SDKs disagree. Query strings routinely carry values the
application never chose to send to PostHog: password-reset and magic-link tokens, OAuth codes,
email addresses, search terms. Most server integrations already leave the query out of
`$current_url`, while posthog-node's Express and NestJS middleware, posthog-elixir's Plug and
posthog-python's Django middleware keep it, so the same request produces different data depending
on the backend.

Removing the query also has to be safe. In posthog-python, stripping it by re-parsing the URL
Django had already built made the middleware raise for a bracketed `Host` that Django accepts,
which turned the request into a 500 (PostHog/posthog-python#1332).

## What Changes

- **Added: "Server request metadata omits the query string".**
  - A `$current_url` that server middleware derives from an incoming request SHALL NOT include the
    request's query string. Scheme, host and path stay as the integration already records them, and
    an encoded `%3F` in the path stays encoded.
  - Removing the query SHALL NOT fail the request or raise to application code. An SDK that cannot
    produce the value omits `$current_url`.
  - A `$current_url` passed explicitly to capture is unchanged, because explicit event properties
    already win over context-derived ones.
- The "Capture request metadata where available" behavior item points to the new requirement.

Non-goals:

- Whether `$current_url` is absolute or path-relative. posthog-node's Express and NestJS middleware
  record a path-relative URL; that difference is separate from this change.
- Fragment handling. Clients do not send fragments to servers, and SDK options such as
  posthog-node's `disableCaptureUrlHashes` are unchanged.
- Redacting query parameters in `$current_url` values set by the application or captured by
  client SDKs.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `tracing-headers`: one added requirement defining how server middleware derives `$current_url`.

## Impact

- **Already aligned:** posthog-python Flask, posthog-rails, posthog-dotnet ASP.NET Core, posthog-go
  `NewRequestContextMiddleware`, posthog-node's request-exception and React Router integrations, and
  `@posthog/next`'s `captureRequestError`, which omits `$current_url` when the WHATWG URL parser
  rejects the host.
- **Change needed:**
  - posthog-node Express and NestJS middleware, and posthog-elixir `PostHog.Integrations.Plug`.
  - posthog-python's ASGI middleware, which builds the value from the decoded ASGI `path`, so a
    request for `/files/a%3Fb` records `/files/a?b`; it needs `raw_path` or a re-encoded path.
  - posthog-python's Django middleware keeps the query on `main`; PostHog/posthog-python#1332
    removes it and keeps an encoded `%3F`.
- **Not applicable:** SDKs whose middleware does not set `$current_url` (posthog-php core, the
  posthog-rs tower layer, the Java server SDK). posthog-php's Laravel autocapture builds
  `$current_url` from the route template, which has no query.
- Applications that relied on query parameters in server-side `$current_url` (insight filters,
  the "URL parameters to event properties" transformation, `$initial_current_url`) need to add the
  parameters they want as explicit properties through their integration's extension point.
- No new public API.
