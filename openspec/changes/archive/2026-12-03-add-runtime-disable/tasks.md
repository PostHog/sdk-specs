## 1. Spec delta

- [x] 1.1 Add **A server client can be disabled and enabled while it runs** to `capture`
- [x] 1.2 Record the allowed variation in naming and in the value a disabled call returns

## 2. Validation

- [x] 2.1 Review the delta against posthog-python, posthog-php#346 and posthog-go#500
- [x] 2.2 Sync the delta into `openspec/specs/capture/spec.md` and archive the change

## 3. Downstream follow-ups (separate changes, not this one)

- [ ] 3.1 Decide whether posthog-node's capture-only `disable()` / `enable()` should become the
      disabled state, or be renamed so it is not mistaken for it
- [ ] 3.2 Decide whether a disabled call may return an SDK error (posthog-go `ErrSDKDisabled`)
- [ ] 3.3 Add harness steps for disabling and enabling a client at runtime, so the scenarios here
      can be tagged `@sdk:server`
