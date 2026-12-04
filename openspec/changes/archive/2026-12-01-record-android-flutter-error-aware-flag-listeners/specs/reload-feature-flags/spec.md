## Narrative alignment

When syncing this delta, record in **Error handling** that Android (4.0+) passes the last known flags
with `errorsLoading` to the reload completion, and that Flutter (6.0+) resolves
`reloadFeatureFlags()` with them, the same `PostHogFeatureFlagsLoaded` shape as `onFeatureFlags`.
No requirement changes.
