## Context

The flags service resolves the bucketing identifier per person condition. For a `device_id`-bucketed flag with no `$device_id` (absent or empty), it used to skip every person condition. PostHog/posthog#100512 narrowed the skip to conditions where `condition_needs_bucketing_hash` is true, and evaluates the rest. A flags service older than that change, such as a lagging self-hosted instance, returns `false` for a condition that conforming SDKs now resolve locally; #100512 treats the old result as a bug.

## Decisions

1. Copy `condition_needs_bucketing_hash` exactly: a condition needs the hash when its rollout is below 100% (an omitted rollout counts as 100%), or when no valid variant is pinned and the first variant with a positive rollout has less than 100%.
2. A single reachable variant below 100% still needs the hash. Hashes past its share map to no variant, so the result depends on the identifier. The service deliberately doesn't use `has_hash_dependent_variants` here for this reason.
3. A pinned variant that names no variant in the flag counts as unpinned, as `pinned_variant` returns nothing for it.
4. Alternative considered: keep every condition inconclusive. It costs a remote call, or an unresolved flag in local-only mode, for a value the server computes without a hash, and the SDKs would disagree with the server on local-only results.
