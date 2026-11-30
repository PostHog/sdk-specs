## Why

The spec says a `group` filter that sets `group_type_index` reads that group type. It doesn't say what the filter reads when that group type differs from the condition's aggregation and the request has no usable key or no properties for it, or when the group type mapping has no entry for the index. SDKs disagree on these cases:

- posthog-go and posthog-rs follow the flags service and resolve them locally.
- posthog-dotnet and posthog-php fall back to `/flags` for them.
- posthog-python, posthog-ruby, posthog-js and posthog-elixir match the filter against the condition's own group, which can return a local result that `/flags` contradicts.

Found while reviewing PostHog/posthog-php#328.

## What Changes

- A `group` filter whose `group_type_index` differs from the condition's effective aggregation reads that group type's properties and known-absent keys, in person and group conditions.
- When the mapping has no entry for the index, the filter doesn't match if the request has group context. Without group context, it reads an empty property map, so the known-absent table decides it.
- When the index is mapped but the supplied groups have no usable key for that group type, the supplied properties for that group type, or none, are complete. A missing key is absent.
- When the group type has a usable key, a key that is neither supplied nor listed stays inconclusive.
- Group context means a usable group key, or a supplied group property other than a `$group_key` whose value is not a usable key.
- Spec and acceptance scenarios cover each case.

## Capabilities

### Modified Capabilities

- `local-feature-flag-evaluator`: the per-condition aggregation requirement.

## Impact

posthog-go and posthog-rs already follow this. posthog-dotnet and posthog-php resolve these cases locally instead of falling back. posthog-python, posthog-ruby, posthog-js and posthog-elixir need to route the filter to the group type its index names.

## Non-goals

No change to a `group` filter without `group_type_index`, or to a filter whose index equals the condition's aggregation.
