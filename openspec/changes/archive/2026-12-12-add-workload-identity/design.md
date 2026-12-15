## Context

`flag-definition-loader` knows two ways to get local-evaluation definitions: a privileged key (a personal API key, or a project secret key where the SDK accepts one) that authenticates a direct request, and an external flag definition cache provider. This change adds a third: a short-lived PostHog workload token that the SDK gets by exchanging the platform's OIDC token (see proposal.md, "Why"). The token exchange is the OAuth token endpoint on the app host. The definitions request stays on the ingestion host and changes only in its `Authorization` header.

posthog-go is the reference implementation and is in progress. PostHog's support for workload tokens on the definitions endpoint is also in progress, so the spec fixes the SDK side and leaves server policy (see proposal.md, "Open questions left to the server") open.

## Goals / Non-Goals

**Goals:**

- One refresh and error contract for every server SDK, so a failed exchange never stops flag evaluation and a fleet does not overload the token endpoint.
- Token sources that cover the common platforms with three primitives (file, Google Cloud metadata, function), so an SDK does not need a source per platform.
- Error codes that tell an operator what to fix without reading SDK source.

**Non-Goals:**

- Workload identity for event capture, remote `/flags` evaluation, or any endpoint other than flag definitions.
- Client SDKs. A browser or mobile app has no workload OIDC token.
- Server policy: token lifetime, exchange budget, trust policy matching, payload decryption.

## Decisions

1. **A new capability, plus a small change to `flag-definition-loader`.** The configuration, sources, exchange and refresh rules are a distinct behavior with their own failure modes, so they live in `workload-identity`. The loader only needs to know that workload identity counts as privileged auth, including for the cache provider's fetch decision. Folding the exchange into the loader spec would bury it in a spec that is already long. Alternative considered: change `http-client`. Its authentication text is already generic ("authentication headers for privileged endpoints where required"), so it needs no change.

2. **Refresh on demand, no timer.** The SDK checks the token before each definitions request. The loader already wakes on its poll interval, so a second timer would add a lifecycle to start and stop for no benefit. With polling disabled, a manual refresh exchanges when it needs to.

3. **Refresh at 20% of remaining life, at least 60 seconds, with up to 10% jitter.** The server caps workload tokens at 10 minutes today, so the refresh margin is about 2 to 3 minutes, enough for the first retries of a transient failure. The 60-second floor keeps a margin for a short-lived token. Jitter is chosen once per token, so a fleet that deployed together spreads out after the first refresh and stays spread. Alternative considered: refresh only on `401`. It makes every token expiry a failed request, and a fleet would still refresh in lockstep.

4. **Expiry from `expires_in`, measured from when the request was sent.** The workload token is opaque. Decoding it would tie SDKs to a token format the server may change, and measuring from the send time errs on the early side when the response is slow.

5. **Terminal and transient errors.** A terminal error (no matching policy, untrusted issuer, wrong audience, any other refusal) needs a person to change a policy or a deployment. Retrying it quickly only adds load, so the SDK retries every 5 minutes and logs once. A transient error (network, `5xx`) usually clears on its own, so the SDK backs off exponentially, capped at 5 minutes. A token source failure is transient too: a volume that mounts after the process starts, or a platform that has not written the file yet, fixes itself, and the backoff picks the token up sooner than a 5-minute wait. A refusal without a server code gets `exchange_rejected`, so a caller never reads a policy problem into a refusal PostHog did not explain.

6. **Server error codes pass through unchanged.** The error's code is PostHog's `error_code`, or the OAuth `error`, exactly as the server sent it, so a new server code reaches callers without an SDK release. The SDK only decides whether an error is terminal or transient, and it decides by status.

7. **The subject token is never cached.** Platforms rotate the token, often more often than the PostHog token lives.

8. **No guessed exchange host for a custom host.** A custom host is often an ingestion proxy, and the subject token is a credential. The `emails` capability makes the same choice for its secret key. A self-hosted instance sets `exchangeHost`, or the SDK's app host setting, which the caller sets explicitly as the PostHog app host and which already receives the secret key.

9. **A personal API key or a project secret key with workload identity is an error, in any setting.** Allowing both would need a precedence rule, and a deployment that moves to workload identity would keep the long-lived key it meant to remove. This includes a secret key the SDK uses only for another feature, such as sending email: those features are unavailable while workload identity is configured, because the workload token never stands in for a key.

## Risks / Trade-offs

- [A terminal error at startup leaves the SDK without definitions for up to 5 minutes after the cause is fixed] → Flags fall back to remote evaluation as they do before any definitions load, and the `onExchange` callback lets an application surface the error at once.
- [The server has not fixed the token lifetime or the exchange budget] → The SDK reads `expires_in` every time and honours `Retry-After`, so server changes need no SDK release.
- [The harness has no mock token endpoint yet] → The features keep the legacy `@server` tag until the harness binds the steps and a reference SDK passes them.

## Migration Plan

No migration. Workload identity is optional and additive. A deployment moves by removing its personal API key and adding the workload identity configuration once the server trusts its platform's issuer.

## Open Questions

None that change the SDK contract. The server questions in proposal.md can be answered later without changing these requirements.
