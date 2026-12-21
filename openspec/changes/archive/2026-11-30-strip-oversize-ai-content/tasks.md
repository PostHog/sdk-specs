## 1. Spec delta

- [x] 1.1 Add **Oversized AI events are sent without their content** with its scenarios
- [x] 1.2 Modify **Canonical capture_ai behavior**, **AI lane configuration is scoped to the AI lane**
  and **AI event size and batching on capture v1** so an over-cap event is no longer always dropped
- [x] 1.3 Add the matching scenario to `acceptance/public/capture-ai.feature`

## 2. Prose alignment (applied at archive, outside the requirement-delta mechanism)

- [x] 2.1 Purpose: the pass-through promise names the size exception beside the null-property one
- [x] 2.2 Error handling and Transport: content removal before any drop

## 3. Validation

- [x] 3.1 Run `openspec validate --specs --strict`
- [x] 3.2 Run `openspec archive` to sync the delta and archive the change

## 4. Downstream follow-ups (separate changes, not this one)

- [ ] 4.1 posthog-python and posthog-node: remove content and set the two properties over the cap
- [ ] 4.2 Other SDKs: adopt through the compliance audit
