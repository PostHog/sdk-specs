## 1. Spec delta

- [x] 1.1 Modify **Payload capture**: the whole `_meta` in `$mcp_parameters`, and why `id` and `jsonrpc`
  stay out, with three scenarios
- [x] 1.2 Modify **Client conversation ids**: the value may be sent in the `_meta` of `$mcp_parameters`

## 2. Acceptance

- [x] 2.1 Add the three scenarios to `acceptance/public/mcp-analytics.feature`

## 3. Validation

- [x] 3.1 Run `openspec validate --specs --strict`
- [x] 3.2 Run `openspec archive` to sync the delta and archive the change

## 4. Downstream follow-ups (separate changes, not this one)

- [ ] 4.1 `@posthog/mcp`: drop `id` and `jsonrpc`, and keep the client conversation id in `_meta`
- [ ] 4.2 posthog-ruby: drop `id` and `jsonrpc`, and keep the client conversation id in `_meta`
- [ ] 4.3 posthog-python: add `_meta`
- [ ] 4.4 posthog-go: add `_meta`
- [ ] 4.5 posthog-rs: add `_meta`
- [ ] 4.6 posthog-sdk-test-harness: step bindings for the three new scenarios
