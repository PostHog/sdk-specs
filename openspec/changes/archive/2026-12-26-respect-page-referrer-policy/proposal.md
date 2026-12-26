## Why

Since `posthog-js` 1.433.3 the browser transport set `referrerPolicy: 'strict-origin'` on every
Fetch request. That kept page paths and query strings out of `Referer`, but it also overrode
stricter page policies: a site served with `Referrer-Policy: no-referrer` still sent its origin to
PostHog on config, flags and capture requests.

[`PostHog/posthog-js#6332`](https://github.com/PostHog/posthog-js/pull/6332) changed the browser
transport to set `referrer` to the document origin and leave `referrerPolicy` unset, falling back
to `strict-origin` only when the URL-derived origin is not the document's real origin. `http-client`
said nothing about the referrer of a browser request in either shape, so the privacy guarantee the
transport now makes — never the page path or query, and the page's own policy decides the origin —
is unrecorded.

Source:

- `PostHog/posthog-js#6332`, merged 2026-12-23; `packages/browser/src/request.ts` (`getReferrerOptions`).
- Prior behavior: `PostHog/posthog-js#4945` (1.433.3).

## What Changes

- `http-client`: add "Browser transport referrer", requiring that a browser transport never sends
  the page path or query in `Referer`, sets `referrer` to the document origin with
  `referrerPolicy` unset, falls back to `strict-origin` for an opaque or untrusted document origin,
  lets caller-supplied fetch options win, and leaves XHR and beacon transports on the page policy.
  Records the same-origin-reverse-proxy consequence for domain checks that read `Referer` or
  `Origin`.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `http-client`: new requirement "Browser transport referrer".

## Impact

- Browser transports only; server SDKs have no page referrer.
- No public API or wire-format change. The affected header is `Referer` on requests PostHog
  receives.
- On a `no-referrer` page behind a same-origin reverse proxy, requests now carry neither `Referer`
  nor `Origin`, so the deprecated session replay authorized domains setting and support-widget
  allowed domains see no domain unless the proxy adds `Origin`.
- No acceptance feature change: the behavior is observable only through a real browser's `Referer`
  header, which the shared harness does not drive. `posthog-js` covers it with a Playwright spec.
