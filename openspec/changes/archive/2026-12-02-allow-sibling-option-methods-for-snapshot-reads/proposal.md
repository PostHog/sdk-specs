## Why

`evaluate-flags` (**Snapshot feature flag event control**) requires the snapshot's enablement and
value accessors to take the per-read `sendFeatureFlagEvents` option "in the platform's idiomatic
optional-argument form". Go has neither optional arguments nor overloads, and the only shapes that
keep `IsEnabled(key)` and `GetFlag(key)` compiling for existing callers are a variadic parameter —
which still changes the method type and breaks a stored method value or an interface that declares
the method — or a sibling method.

posthog-go shipped the sibling-method shape in
[posthog-go#488](https://github.com/PostHog/posthog-go/pull/488): `IsEnabledWithOptions(key,
IsEnabledOptions{SendFeatureFlagEvents})` and `GetFlagWithOptions(key, GetFlagOptions{
SendFeatureFlagEvents})`, with `IsEnabled` and `GetFlag` unchanged. Everything else in the
requirement — the decision order, the dedupe rules, the missing-key behavior and `OnlyAccessed()` —
is implemented as specified. The spec's wording is the only part that is out of date.

## What Changes

- `evaluate-flags`: where a platform has no optional argument or overload that leaves the plain
  accessor's signature untouched, an SDK MAY expose the per-read option on a sibling method beside
  each accessor, on an options value whose field keeps the `sendFeatureFlagEvents` name. The plain
  accessor then reads as a call that supplies no option. posthog-go is named as the SDK that does
  this.

No scenario changes: every scenario in the requirement describes reads "with the per-read option",
which a sibling method satisfies.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `evaluate-flags`: **Snapshot feature flag event control**

## Impact

- **posthog-go**: the shipped `…WithOptions` pair is compliant rather than a divergence.
- Other SDKs: unaffected. Platforms with optional arguments or overloads keep using them.
