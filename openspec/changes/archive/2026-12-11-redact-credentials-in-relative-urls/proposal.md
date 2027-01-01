## Why

`mcp-analytics`'s **Payload privacy** requirement says the SDK redacts "URL user info, and URL query
and fragment fields named by that key list or as a signature". It never says what counts as a URL, and
both ports that implemented it read that as a reference with a scheme in front. A callback, a redirect
target and an OAuth response reach a tool's result and its error text written relative
(`/callback?code=…`, `?access_token=…`, `#access_token=…`), and a scheme-relative `//user:pw@host/`
was read with `user` as its scheme, so its password stayed. Response capture is on by default, so
those values were captured in `$mcp_response`, `$mcp_error_message` and exception text.

posthog-go and posthog-python now read a relative reference as a URL
([posthog-go#524](https://github.com/PostHog/posthog-go/pull/524),
[posthog-python#1370](https://github.com/PostHog/posthog-python/pull/1370)). The spec should say so,
so the remaining MCP instrumentations have a rule to follow rather than a reading to pick.

## What Changes

- Modify **Payload privacy** in `mcp-analytics` to state that the URL pass reads a relative URL
  reference as a URL: a scheme-relative reference from its `//`, and a reference carrying fields from
  its `?` or `#`.
- State that a reference with neither, such as a bare path, comes back unchanged, as does any text the
  passes match but find nothing to redact in.
- Cover each with a scenario: a credential in a relative reference, user info in a scheme-relative
  reference, and an unchanged path.

## Impact

- Affected spec: `mcp-analytics`.
- Conformant today: posthog-go and posthog-python.
- posthog-js's shared URL pass (`packages/core/src/privacy.ts`) still requires a scheme, so it
  deviates until it ports the same fix. posthog-ruby's MCP instrumentation was not inspected for this
  change.
- Out of scope, and left for a separate change: how a URL nested in another URL's query or fragment is
  kept or dropped. The two ports agreed on a rule there ("kept only as a plain address"), but it is
  newer than this clarification and was not verified against the other MCP instrumentations.
