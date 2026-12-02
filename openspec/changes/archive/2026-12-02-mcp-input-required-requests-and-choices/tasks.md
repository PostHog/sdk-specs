## 1. Spec delta

- [x] 1.1 Modify **Payload capture**: `$mcp_parameters` on rounds, `inputResponses` only as
  `$mcp_input_responses`, and response capture over `$mcp_input_requests`
- [x] 1.2 Modify **Manual capture**: the call step takes `inputResponses`, and a round's capture method
  takes `inputRequests`
- [x] 1.3 Modify **Optional events**: define `$mcp_input_requests` and `$mcp_input_responses`, with four
  scenarios
- [x] 1.4 Modify **Payload privacy** and **Event size bounds** to cover the new properties and their keys

## 2. Prose alignment (applied at archive, outside the requirement-delta mechanism)

- [x] 2.1 Configuration: the response capture row also governs the content of `$mcp_input_requests`
- [x] 2.2 Property reference: rows for `$mcp_input_requests` and `$mcp_input_responses`, and
  `$mcp_parameters` on `$mcp_input_required`

## 3. Acceptance

- [x] 3.1 Add the four scenarios to `acceptance/public/mcp-analytics.feature` under
  `@mcp_input_required_capable`

## 4. Validation

- [x] 4.1 Run `openspec validate --specs --strict`
- [x] 4.2 Run `openspec archive` to sync the delta and archive the change

## 5. Downstream follow-ups (separate changes, not this one)

- [ ] 5.1 posthog-python: PostHog/posthog-python#1305 implements the change, apart from the response
  capture rule, because posthog-python has no response capture option yet
- [ ] 5.2 `@posthog/mcp`: emit `$mcp_input_required` with both properties, and `$mcp_parameters` on rounds
- [ ] 5.3 posthog-go: add both properties to `CaptureInputRequired` and the adapters
- [ ] 5.4 posthog-rs: add both properties to `StartedToolCall::input_required` and the retry's call
- [ ] 5.5 posthog-ruby: emit `$mcp_input_required` with both properties
- [ ] 5.6 posthog-sdk-test-harness: step bindings for the four new `@mcp_input_required_capable`
  scenarios
