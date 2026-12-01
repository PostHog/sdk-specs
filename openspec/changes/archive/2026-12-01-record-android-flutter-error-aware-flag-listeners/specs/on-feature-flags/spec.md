## Narrative alignment

When syncing this delta, add Android 4.0+ and Flutter 6.0+ to the **error-aware** listeners in
**Behavior** item 4, alongside browser and iOS. In **Surface variants**, record that the Android
callback receives a `PostHogFeatureFlagsLoaded` with the enabled flag keys, their variants, and
`errorsLoading`. No requirement changes.
