## Context

`add-flag-rules-v2-local-evaluation` (archived 2026-12-04) reads config version 2 dates in UTC, its decision 8, and deferred the project's timezone in the feed. Config version 1 local evaluation already has an effective timezone ("Date criteria compare normalized instants in the effective timezone"): the project's timezone when the evaluator has one, and UTC otherwise. No SDK has one, because the feed does not carry it. Both evaluators of posthog-python and posthog-node already take the timezone as an input, and the config version 2 evaluators decline a date that needs one without it.

## Goals / Non-Goals

**Goals:**

- Local date results equal the flags service's in every project, once the feed and the SDK carry the timezone.
- Against a server or cache entry without the timezone, config version 2 stays correct by falling back, and config version 1 keeps its results.

**Non-Goals:**

- Any change to how either evaluator compares dates once it has a timezone. The contract and the config version 1 date requirement already define that.

## Decisions

### 1. One top-level `timezone` in both feeds

**Choice.** The feed carries the project's stored IANA name, such as `Europe/Oslo`, in an optional top-level `timezone`, in the legacy and the version 2 feed. Older servers, self-hosted installs and older cache entries leave it out.

**Why.** It sits with the other project settings of the body, such as `property_matching_version`, and both evaluators take an IANA name. An offset would be wrong on one side of each daylight saving change.

### 2. Known means the runtime resolves the name

**Choice.** The SDK knows the timezone when the value is a non-empty string that its runtime resolves (Python `zoneinfo.ZoneInfo`, Node `Intl.DateTimeFormat`). Any other value is unknown, never a load error, and a shared cache keeps it unchanged.

**Why.** Failing the load would drop every flag for one setting. Another host may resolve a name that this one cannot.

### 3. Config version 2 falls back without the timezone

**Choice.** Without a known timezone, a predicate that compares a date without an offset, or a relative date, is `missing_context`, and the flag falls back. A date with an offset and epoch seconds still decide. The evaluator reads the property before it asks for the timezone, as the flags service does, so a property that is not a date is still a no-match.

**Why.** A date read in the wrong timezone is a wrong value, not a fallback. Without the timezone the SDK cannot tell a right reading from a wrong one, so it asks the flags service, which can.

**Alternative.** Read such dates in UTC, as `add-flag-rules-v2-local-evaluation` did. Rejected: it gives wrong values near each date boundary in every project that is not on UTC.

### 4. Config version 1 is unchanged without the timezone

**Choice.** With a known timezone it is the effective timezone of the config version 1 date requirement. Without one, config version 1 reads dates as before, in UTC. A wall-clock time that a spring-forward transition skips stays inconclusive, as that requirement says; config version 2 keeps the contract's no-match (`relative_dst_gap`).

**Why.** Config version 1 has no fallback for this today. Adding one would send every date flag of a project remote until its server sends the timezone.

### 5. The timezone is part of the definition state

**Choice.** A snapshot keeps the feed's timezone with its definitions, under the rules that the property matching version follows. A shared cache stores it in a top-level `timezone`, and leaves the field out when the feed had none. A change of timezone alone replaces the snapshot.

**Why.** A definition and the timezone it was evaluated with must stay paired across refreshes, `304` responses and processes that share a cache.

## Risks / Trade-offs

- [A server that does not send `timezone` yet, or an SDK runtime that cannot resolve it] → Config version 2 date predicates that need it fall back: one `/flags` request per single read of such a flag, and in auto mode one per unscoped bulk read while such a flag is active. Config version 1 dates read as before.
- [The first feed with the field has a new ETag] → Each SDK downloads the full body once.

## Migration Plan

Safe in any deploy order: without the field, config version 2 falls back on these predicates and config version 1 is unchanged.

1. Release contract 13.1.0 (posthog-sdk-test-harness#126), and point this change at the release.
2. The flags service sends the field (PostHog/posthog#145585).
3. posthog-python and posthog-node read it, in the releases that request `v=2` or earlier.
4. Archive this change in this PR, as the repository requires.
