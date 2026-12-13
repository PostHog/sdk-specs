## 1. Contract

- [x] 1.1 Read `flag-definition-loader`, `http-client`, `emails` (app host mapping) and `capture` (project token handling), and write the proposal, the design and the delta specs for `workload-identity` and `flag-definition-loader`. Verified by `openspec validate add-workload-identity --strict`.
- [x] 1.2 Cover in scenarios: the exchange before the definitions request, refresh at the 20% point, one exchange at a time, the `401` drop-exchange-retry-once rule, a failed exchange keeping definitions and the current token, terminal and transient retry timing, `Retry-After` on a `429`, the file source read on every exchange, the configuration error for a personal API key with workload identity, and capture and remote `/flags` keeping the project token. Verified by reading each requirement's scenarios.

## 2. Acceptance and discoverability

- [x] 2.1 Add `acceptance/private/workload-identity.feature` with the scenarios of the `workload-identity` spec, tagged with the legacy `@server` until posthog-sdk-test-harness binds a mock token endpoint and a reference SDK passes them. Verified by the scenario names matching the spec.
- [x] 2.2 Add the workload identity scenarios of `flag-definition-loader` to `acceptance/private/flag-definition-loader.feature`. Verified by the scenario names matching the spec.
- [x] 2.3 When syncing, write the Purpose, Applicability and supporting sections of `openspec/specs/workload-identity/spec.md`; update Behavior step 1 and "State read" in `openspec/specs/flag-definition-loader/spec.md`, which a delta cannot change outside its requirements; and add "Workload Identity" to the capability index in `README.md`. Verified by reading the synced files.

## 3. Validation and archive

- [x] 3.1 Run `openspec validate add-workload-identity --strict` and resolve all issues.
- [x] 3.2 Archive the change so the canonical specs are synced in the same PR, then run `openspec validate --specs --strict`.
