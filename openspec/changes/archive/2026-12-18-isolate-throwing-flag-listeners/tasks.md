## 1. Spec delta

- [x] 1.1 Sync the delta into `openspec/specs/on-feature-flags/spec.md` (new requirement "A listener that throws reaches no other listener and no caller")

## 2. Hand edits outside requirement blocks (the delta carries requirements only)

- [x] 2.1 `on-feature-flags/spec.md`, Error handling: replace "Some SDKs catch and log callback exceptions so one failing handler does not break flag loading" with a pointer to the new requirement

## 3. Acceptance features

- [x] 3.1 `acceptance/public/on-feature-flags.feature` is left unchanged: no adapter binds a "listener that throws" step, and the file is tagged `@client` while the requirement is `@both`. The scenarios live in the spec until an adapter runs them end to end, as `openspec/specs/on-feature-flags/spec.md`'s reset scenarios already do

## 4. Compliance notes (finish step; not edited in this change)

- [x] 4.1 `compliance/posthog-js.md` (row 22) and `compliance/posthog-android.md` (row 45, [n13]): both pass today; posthog-js passes once PostHog/posthog-js#6253 ships
- [x] 4.2 Do not edit per-SDK scores in this change. Only posthog-js and posthog-android were read; the other SDKs need a conformance pass before a score moves

## 5. Validation and archive

- [x] 5.1 Run `openspec validate isolate-throwing-flag-listeners --strict --no-interactive`
- [x] 5.2 Run `openspec validate --specs --strict --no-interactive` after the sync
- [x] 5.3 Archive the change under `openspec/changes/archive/`
- [ ] 5.4 Read posthog-python, posthog-ruby, posthog-php, posthog-go, posthog-dotnet, posthog-java, posthog-flutter and posthog-kmp for listener isolation and update the compliance matrix
