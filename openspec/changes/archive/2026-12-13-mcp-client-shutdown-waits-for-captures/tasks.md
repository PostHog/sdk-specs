## 1. Spec delta

- [x] 1.1 Extend **Observer-only instrumentation** with the rule for the passed-in client's shutdown
- [x] 1.2 Add the scenario for a shutdown while a before-send hook is still running

## 2. Canonical spec

- [x] 2.1 Sync the delta into `openspec/specs/mcp-analytics/spec.md`

## 3. Validation

- [ ] 3.1 Run `openspec validate --specs --strict` (CLI unavailable in this environment; structure checked by hand)
- [x] 3.2 Sync the delta and archive the change

## 4. Downstream follow-ups (separate changes, not this one)

- [ ] 4.1 posthog-python, posthog-go, posthog-ruby, posthog-rs: make the passed-in client's shutdown/close wait for instrumentation's pending captures where instrumentation returns no handle
- [ ] 4.2 posthog-sdk-test-harness: a step that shuts the PostHog client down, and a before-send hook still running when the tool result arrives, so the new scenario can run
- [ ] 4.3 `acceptance/public/mcp-analytics.feature`: add the scenario once those steps exist
