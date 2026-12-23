## Narrative alignment

When syncing this delta into `openspec/specs/session-replay-network-timing/spec.md`:

- In the `posthog-react-native` on Android known divergence, replace "during JS reload or project mismatch" with the full set of cases: early setup from `AndroidManifest`, setup by app code, a JS reload, and a project mismatch (which can only turn the flag off).
- Replace the single explicit-stop ordering with a pointer to the `posthog-android` explicit-stop divergence, state that all three orderings apply, and state that PostHog/posthog-android#1105 describes only the first.

No requirement or scenario changes.
