## 1. Contract

- [x] 1.1 Read the implementations in PostHog/posthog-ios#1199 and PostHog/posthog-android#1055, and write the proposal, the design and the delta spec. Verified by `openspec validate add-app-actions --strict`.

## 2. Acceptance and discoverability

- [x] 2.1 Add `acceptance/public/app-actions.feature` with the scenarios of the spec, tagged with the legacy `@client` until the shared harness can run an app action.
- [x] 2.2 When syncing, write the Purpose, Applicability and supporting sections of `openspec/specs/app-actions/spec.md`, and add "App Actions" to the capability index in `README.md`.

## 3. Validation and archive

- [x] 3.1 Archive the change so the canonical spec is synced in the same PR, then run `openspec validate --specs --strict`.
