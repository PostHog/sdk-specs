## 1. Spec delta

- [x] 1.1 Modify "Bootstrapped and overridden values emit no exposure" in `experiment-exposure`: a flags response confirms an earlier read of a bootstrapped value
- [x] 1.2 Add scenarios for a confirmed read, another value, another payload, an opt-in after the payload changed, a failed request and another identity
- [x] 1.3 Modify "Bootstrapped feature flags are served before the first flags response" in `bootstrap`: a `false` is served

## 2. Acceptance features

- [x] 2.1 Add the six scenarios to `acceptance/private/experiment-exposure.feature`
- [x] 2.2 Change the scenario of a disabled flag in `acceptance/public/bootstrap.feature`

## 3. Validation

- [x] 3.1 Run `openspec validate --specs --strict`
- [x] 3.2 Run `openspec archive` to sync the delta and archive the change

## 4. Downstream follow-ups (separate changes, not this one)

- [ ] 4.1 Merge the posthog-js change
- [ ] 4.2 Client SDKs that add `$experiment_exposure` later: implement the same rule
- [ ] 4.3 posthog-ios, posthog-android and posthog-flutter: serve a bootstrapped `false`
