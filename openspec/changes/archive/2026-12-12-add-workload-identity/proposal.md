## Why

A server SDK that evaluates flags locally needs a personal API key or a project secret key to download flag definitions. That key is long-lived. It sits in an environment variable or a secret store on every server, it is copied between deployments, and it keeps working after it leaks until someone revokes it.

Most platforms that run servers already give each workload a short-lived OIDC token that the platform rotates: Kubernetes service account tokens, AWS, Google Cloud, Vercel, Render and Fly.io, and self-run issuers such as SPIRE and Vault. PostHog can exchange such a token for a short-lived PostHog workload token. With that, a server can load flag definitions without any stored PostHog secret. No spec says how an SDK gets that token, when it refreshes it, or what it does when the exchange fails, so each SDK would invent its own rules for an auth path that must never stop flag evaluation.

## What Changes

- A new capability, `workload-identity`:
  - An optional `workloadIdentity` configuration for server SDKs, with `projectId`, `subjectToken` (a token source), an optional `exchangeHost` and an optional `onExchange` callback. Setting it together with a personal API key or a project secret key is a configuration error.
  - Token sources that return a fresh platform OIDC token on every exchange: a file source, a Google Cloud metadata source, and a caller-supplied function that receives the audience.
  - The exchange request: an RFC 8693 token exchange at `POST {exchange host}/oauth/token` that names the project in `resource`, and how the SDK reads its success and error responses.
  - The definitions request sends the PostHog workload token as `Authorization: Bearer <token>`. Nothing else about the request changes.
  - Refresh rules: cache the token with the expiry from `expires_in`, refresh before a definitions request once less than 20% of its life is left (at least 60 seconds), jitter the refresh point, and run one exchange at a time.
  - Error rules: on a `401`, retry once with a newer cached token or exchange once and retry once, with at most one `401`-triggered exchange every 5 minutes; a failed exchange keeps the loaded definitions and the current token while it is valid; terminal errors retry every 5 minutes and transient errors back off exponentially up to 5 minutes; a `429` honours `Retry-After`; a bad subject token fails loudly and names the likely cause.
  - Error codes: PostHog's own error code passes through unchanged, the SDK uses its own codes only when the server sent none, and the HTTP status decides whether an error is terminal.
  - Event capture and remote `/flags` evaluation keep using the project token.
- `flag-definition-loader`: workload identity is a third way to load definitions, next to a personal or secret key and an external flag definition cache provider. Where the loader speaks of privileged local-evaluation auth, workload identity counts, including the cache provider's fetch decision.
- Acceptance: a new `acceptance/private/workload-identity.feature`, and four workload identity scenarios in `acceptance/private/flag-definition-loader.feature`.

No breaking change. An SDK configured with a personal or secret key, or with no privileged auth, behaves as before.

## Capabilities

### New Capabilities

- `workload-identity`: the workload identity configuration, token sources, the token exchange, how the definitions request carries the workload token, and the refresh and error rules.

### Modified Capabilities

- `flag-definition-loader`: workload identity counts as privileged local-evaluation auth, including for external flag definition cache providers.

## Impact

- Specs and acceptance features only. No SDK code changes in this repository.
- Reference implementation: posthog-go (in progress). Other server SDKs follow on their own schedule.
- Server: PostHog's support for workload tokens on the flag definitions endpoint is in progress. The token exchange endpoint is the existing OAuth token endpoint on the app host.
- posthog-sdk-test-harness needs a mock token endpoint and step bindings before the new scenarios can run. Until then the features keep the legacy `@server` tag.

## Open questions left to the server

The spec deliberately does not fix these. An SDK that follows the refresh and error rules works whatever the server decides.

- **Token lifetime.** The SDK reads `expires_in` on every exchange and never assumes a fixed lifetime, so the server can change it.
- **Exchange budget.** How many exchanges a project or a workload may make before a `429`. The SDK honours `Retry-After` and jitters its refresh point, but does not know the budget.
- **Decrypted payloads.** Whether a definitions response authenticated with a workload token carries decrypted payloads for encrypted remote config flags, as a personal API key does today.
- **Optional `projectId`.** Whether the server could take the project from the trust policy, so the exchange no longer needs `resource`. Today the SDK always sends it.
- **Self-hosted `exchangeHost`.** How a self-hosted PostHog instance exposes the exchange and which audience its subject tokens need. Until then an SDK whose host is not PostHog Cloud needs an explicit `exchangeHost` or app host.
