## 1. Spec delta

- [x] 1.1 Add the **Client capabilities** requirement with its scenarios

## 2. Canonical spec

- [x] 2.1 Property reference: a row for `$mcp_client_capabilities`
- [x] 2.2 Acceptance: scenarios for a declared set, a bare `elicitation`, a URL-only `elicitation`, and an empty object

## 3. Validation

- [x] 3.1 Run `openspec validate --specs --strict`
- [x] 3.2 Sync the delta and archive the change

## 4. Downstream follow-ups (separate changes, not this one)

- [ ] 4.1 posthog-python: read the key on every instrumented path and in `PostHogMCP`; add `request_meta` to `capture_tools_list`, `capture_initialize`, `capture_missing_capability`, and `capture_feedback`; pass `request_meta` to `capture_tool_call` in the README's custom dispatcher example; keep the property off `$exception`, which copies the call's custom properties
- [ ] 4.2 posthog-js: the same, reading the request envelope on MCP TypeScript SDK v2 first; add `requestMeta` to the `PostHogMCP` capture methods that lack it; no property on MCP TypeScript SDK v1 over HTTP; keep the property off `$exception`
- [ ] 4.3 posthog-go, posthog-ruby, posthog-rs: read the key; keep the property off `$exception`
- [ ] 4.4 posthog and posthog.com: the taxonomy entry, then the docs events table
- [ ] 4.5 posthog: the property on PostHog's own MCP server
- [ ] 4.6 posthog-sdk-test-harness: confirm the `_meta` step can set the reserved capabilities key, and add a step that sends a request without it for the no-key scenario
