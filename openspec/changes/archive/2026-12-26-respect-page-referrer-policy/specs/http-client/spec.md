## ADDED Requirements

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
