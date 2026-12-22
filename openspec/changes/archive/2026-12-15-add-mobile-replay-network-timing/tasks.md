## 1. Spec delta

- [x] 1.1 Re-read posthog-ios, posthog-android, posthog-flutter and posthog-js at the fetched `origin/main` and cite `file:line` for each requirement
- [x] 1.2 Write the `session-replay-network-timing` delta, with a reference and a covering test (or "none") under each requirement
- [x] 1.3 List the known divergences, the Flutter implementation and the overlap with the headers and bodies draft in `design.md`

## 2. Validation

- [x] 2.1 `openspec validate add-mobile-replay-network-timing --strict`
- [x] 2.2 `openspec validate --specs --strict --no-interactive`

## 3. Apply and archive (same PR, before it merges)

- [x] 3.1 Sync the delta into `openspec/specs/session-replay-network-timing/spec.md`
- [x] 3.2 Add the sections that a delta cannot carry: Purpose, Applicability (`client`, mobile SDKs), Public signature, Behavior, State and lifecycle
- [x] 3.3 Add the capability row to the table in `README.md`
- [x] 3.4 Point the `capturePerformance` row in `openspec/specs/remote-config/spec.md` at the new capability
- [x] 3.5 Name network timing next to replay masking as an exception to what `reset()` clears: two places in `openspec/specs/reset/spec.md` and three in `openspec/specs/remote-config/spec.md`
- [x] 3.6 Say in `openspec/specs/reset/spec.md` and `openspec/specs/opt-in/spec.md` that a network request that is not in an event yet is dropped
- [x] 3.7 Archive the change under `openspec/changes/archive/YYYY-MM-DD-add-mobile-replay-network-timing/`
- [x] 3.8 Run `openspec validate --specs --strict --no-interactive` again
- [x] 3.9 Add `acceptance/private/session-replay-network-timing.feature` (unmigrated `@private @client`) and refresh references in `proposal.md` and `design.md` at `sdk-specs` `fd4ecaa9`, `posthog-android` `08300a34e` and `posthog-flutter` `43b46e886`
- [x] 3.10 Add Timing capture fails open (P2) and strip URL fragments by default (P3) across canonical spec, archived delta, design/proposal and acceptance feature
- [x] 3.11 Clarify explicit `stopSessionRecording()` cancellation, early response body close or cancel, and non-negative `duration`; add `posthog-kmp` (`1099925`) and refresh `posthog-android` references and divergences at `0175fcc83` (`android-v4.4.2`)
