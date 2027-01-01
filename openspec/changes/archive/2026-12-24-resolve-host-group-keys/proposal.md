## Why

"Group keys are rendered for bucketing like the flags service" classifies the group key by the JSON type of the value the caller passed: a non-empty string or a number is usable, and anything else, "such as JSON null, a boolean, an array, or an object", counts as no group. Host runtimes have no JSON types, so each SDK had to decide what a UUID, a date, a database identifier, an enum member or a boxed number is. Reading the rule as "the host object is an object, so it is not usable" makes local evaluation disagree with the flags service: a `/flags` request serializes such a key and the service does see a key, so the same flag reads `false` locally and `true` remotely, without a request.

Three server SDKs hit this and fixed it the same way within a day of each other, each resolving the key to the value its own request serialization sends before classifying it:

- posthog-node (PostHog/posthog-js#6349): an `ObjectId`, a `Date` (as ISO text, not `String(date)`), a boxed string or a `BigInt` counts as its request text. Regressed in posthog-node 6.4.0.
- posthog-python (PostHog/posthog-python#1441): a `UUID`, `date` or `datetime` counts as its text, and a `str`-backed enum member as its value. Regressed in 8.9.0.
- posthog-php (PostHog/posthog-php#371): an object with a usable `jsonSerialize()` result, or a backed enum, counts as that value. Regressed in 4.28.0.

All three keep "a key the request cannot carry is no key", and all three resolve the key once per read so local evaluation, the request and the captured event use the same key.

## What Changes

- **"Group keys are rendered for bucketing like the flags service"** gains the resolution step that was previously left to each SDK:
  - A flag read SHALL resolve each supplied group key to the JSON value its own request serialization would send to `/flags`, once per read and group type.
  - Local evaluation, any remote evaluation request from that read, and the captured event use the resolved value.
  - The existing classification then applies to the resolved value: a non-empty string or a number is usable; JSON null, a boolean, an array, an object, or a value the serialization cannot carry is not.
  - The host's general-purpose string conversion (a locale or debug representation of a date, for example) SHALL NOT be substituted, because its spelling can bucket away from the flags service.
- Two scenarios and a new `@host_group_keys_capable` tag for SDKs whose API can carry a host value as a group key.

No change for keys that are already JSON strings or numbers, and no change to the empty-string or JSON-typed rows.

## Open questions

- **A serialization that raises is unsettled and deliberately left out of the spec.** posthog-node lets the key's own error reach the caller when the read needs a request or sends a flag event; posthog-python and posthog-php count the key as no group key. The existing sentence "An unusable group key SHALL NOT crash, panic, or raise out of any caller-facing surface that evaluates flags locally" reads as siding with Python and PHP, which would make the posthog-node behavior a divergence. This change does not touch that sentence. **Needs human review.**
- **Property filter values are out of scope.** posthog-php#371 extends the same resolution to person and group property values in filters, where a UUID object previously failed `exact` and matched `is_not`. posthog-node and posthog-python did not, beyond `$group_key`. That belongs with "backend-compatible stringification" rather than here, and the SDKs have not converged. **Needs human review.**
- All three PRs note separately that a supplied `$group_key` property still wins over the group key in local evaluation while the flags service uses the group key, and say it "should be decided for all SDKs together". Unchanged here.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `local-feature-flag-evaluator`: modifies "Group keys are rendered for bucketing like the flags service".

## Impact

- posthog-node, posthog-python, posthog-php: the merged fixes conform.
- posthog-go, posthog-ruby, posthog-java, posthog-dotnet, posthog-elixir, posthog-rs: unaffected where the API only accepts a string key; otherwise they follow the resolution rule.
- Acceptance: two scenarios added to `acceptance/private/local-feature-flag-evaluator.feature`. Their steps are not bound by an adapter yet.
