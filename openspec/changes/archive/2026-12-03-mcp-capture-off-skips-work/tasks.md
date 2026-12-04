## 1. Spec delta

- [x] 1.1 Modify the **Payload capture** requirement as a full copied-and-edited block
- [x] 1.2 Say that an option that is off skips the payload's work, and that before-send is not a substitute
- [x] 1.3 Add a scenario for a call with parameter and response capture off

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Sync the delta and archive the change

## 3. Downstream follow-ups (separate changes, not this one)

- [ ] 3.1 posthog-python: `capture_parameters`, `capture_responses`, `capture_error_messages` (PostHog/posthog-python#1346)
- [ ] 3.2 posthog-js and posthog-ruby: add the options
- [ ] 3.4 posthog-go and posthog-rs: stop parsing or cloning the argument map with parameter capture off
- [ ] 3.3 posthog-sdk-test-harness: step bindings for the new scenario
