## 1. Spec delta

- [x] 1.1 Sync the delta into `openspec/specs/autocapture/spec.md` (new requirement "Autocapture value sensitivity filtering" with its six scenarios)

## 2. Hand edits outside requirement blocks (the delta carries requirements only)

- [x] 2.1 Behavior step 2, "Ignore sensitive controls and values ...": keep the sensitive-control
      half and point the value half at the new requirement instead of "where the platform
      implementation can detect them"
- [x] 2.2 Interactions, "Session replay privacy" line: leave as is. It already says autocapture
      applies its own text/attribute sanitization, which is now the new requirement
- [x] 2.3 Grep `openspec/specs/` for "unsafe to collect" and fix every hit (one hit, the line in 2.1)

## 3. Acceptance features

- [x] 3.1 `acceptance/private/autocapture.feature`: add the six value-filtering scenarios next to
      the existing "Sensitive input values are not captured" scenario
- [x] 3.2 The new steps (visible text, a captured attribute value, the captured element text and
      attribute assertions) are bound by no adapter yet; a note in the feature says so. The feature
      is not opted into the integration suite, so nothing runs them today
- [x] 3.3 The scenarios stay without `@sdk:client` until an adapter runs them end to end

## 4. Compliance notes (not edited in this change)

- [x] 4.1 `compliance/posthog-js.md`, `compliance/posthog-react-native.md` and
      `compliance/posthog-ios.md` are left unchanged. posthog-js and posthog-react-native already
      satisfy the requirement, and the posthog-ios gap is recorded in the proposal's Impact
      section. Per-SDK scores are re-scored when the SDKs are next audited

## 5. Validation and archive

- [x] 5.1 Validate the change (`openspec validate scrub-sensitive-autocapture-values --strict --no-interactive`)
- [x] 5.2 Validate the specs after the sync (`openspec validate --specs --strict --no-interactive`)
- [x] 5.3 Archive the change under `openspec/changes/archive/`
