## Narrative alignment

When syncing this delta into `openspec/specs/session-replay-network-timing/spec.md`:

- In the `posthog-react-native` on Android known divergence, replace "during JS reload or project mismatch" with these cases: early setup from `AndroidManifest`, setup by app code, a JS reload, a new JS client that replaces an earlier one for the same project, and a project mismatch or a host mismatch on an instance the plugin set up (both can only turn the flag off).
- Replace the single explicit-stop ordering with a pointer to the `posthog-android` explicit-stop divergence, state that all three orderings apply, and state that PostHog/posthog-android#1105 describes only the first.

No requirement or scenario changes.
