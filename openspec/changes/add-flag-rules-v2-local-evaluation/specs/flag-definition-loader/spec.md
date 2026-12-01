## ADDED Requirements

### Requirement: Shared definition caches keep config version 1 entries in `flags`

An SDK that requests the version 2 definitions feed (`flag-rules-v2-local-evaluation`) SHALL write only config version 1 entries, as "The config version selects the evaluator" in `local-feature-flag-evaluator` defines them, to the `flags` field of the data it hands to an external flag definition cache provider or another supported definition store. It SHALL write every other entry of the feed, in feed order, to a separate field named `flags_v2`, and SHALL omit `flags_v2` when there is no such entry. An entry whose `filters.version` is a boolean, a string or `null` therefore goes to `flags_v2`, and `true` is not `1`. The other fields of the cached data do not change. The SDK ignores the feed field `null_counts_as_not_set` for now, as "Loading the version 2 feed" in `flag-rules-v2-local-evaluation` says, so the cached data need not carry it.

When it reads cached data, such an SDK SHALL load the entries of both fields and choose each entry's evaluator by that entry's own `filters.version`, as "The config version selects the evaluator" in `local-feature-flag-evaluator` defines, whichever field holds it. Cached data without `flags_v2` loads as a snapshot without config version 2 flags: those keys have no local definition, so a single read fetches them remotely, as it does any key without a local definition. The reader SHALL treat a `flags_v2` that is `null`, or that is not a list, as omitted, because a cache provider's serializer can write an absent list as `null`. Cached data with an empty `flags` and a non-empty `flags_v2` is a loaded snapshot of those entries, not an empty cache.

An SDK that does not request the version 2 feed reads only `flags`. It therefore never receives a config version 2 document from data that a newer SDK wrote, and a provider that drops fields it does not know loses only the config version 2 flags.

Why: several SDK releases can share one cache. An SDK without a config version 2 evaluator that found a config version 2 document in `flags` would return `false` for that flag as a local result, with no fallback.

#### Scenario: The writer keeps config version 2 entries out of flags (@server)
- **GIVEN** an SDK with `flag-rules-v2-local-evaluation` fetched a version 2 feed with the config version 1 flag "legacy-banner", the config version 2 flag "layout-preview" and the config version 3 flag "future-config-version"
- **WHEN** it hands the definitions to its external flag definition cache provider
- **THEN** the cached `flags` field holds only "legacy-banner"
- **AND** the cached `flags_v2` field holds "layout-preview" and "future-config-version", in that order
- **AND** `group_type_mapping`, `cohorts`, `minimal_flag_called_events` and `property_matching_version` are cached as before

#### Scenario: An older reader of the shared cache sees only config version 1 flags (@server)
- **GIVEN** cached data with "legacy-banner" in `flags` and "layout-preview" in `flags_v2`
- **WHEN** an SDK without `flag-rules-v2-local-evaluation` reads it with the fetch-decision operation returning false
- **THEN** it loads "legacy-banner" and has no local definition for "layout-preview"
- **AND** a single read of "layout-preview" fetches it remotely and does not return `false` as a local result

#### Scenario: A newer reader loads both fields (@server)
- **GIVEN** cached data with "legacy-banner" in `flags` and "layout-preview" in `flags_v2`
- **WHEN** an SDK with `flag-rules-v2-local-evaluation` reads it with the fetch-decision operation returning false
- **THEN** it evaluates "legacy-banner" with the config version 1 rules and "layout-preview" with the config version 2 evaluator
- **AND** no direct flag definition API request is sent

#### Scenario Outline: Cached data without flags_v2 has no config version 2 flags (@server)
- **GIVEN** cached data with "legacy-banner" in `flags` and <flags_v2>
- **WHEN** an SDK with `flag-rules-v2-local-evaluation` reads it
- **THEN** it loads "legacy-banner"
- **AND** a single read of "layout-preview" fetches it remotely

  | flags_v2 |
  | no `flags_v2`, as an older SDK writes it |
  | `flags_v2` set to `null` |

#### Scenario: Cached data with only config version 2 entries is loaded (@server)
- **GIVEN** cached data with an empty `flags` list and "layout-preview" in `flags_v2`
- **WHEN** an SDK with `flag-rules-v2-local-evaluation` reads it with the fetch-decision operation returning false
- **THEN** it evaluates "layout-preview" with the config version 2 evaluator
- **AND** no direct flag definition API request is sent

### Requirement: Definition snapshots retain the project's timezone

The loader SHALL deserialize the definitions response's top-level `timezone`, the project's timezone that the flags service reads dates in, and retain it with the complete definition snapshot, as it retains `property_matching_version` ("Definition snapshots retain the property matching version"). The flags service sends it in the legacy feed and in the version 2 feed. Whether the SDK knows the timezone follows from the retained value: "Dates are read in the project's timezone" in `flag-rules-v2-local-evaluation` defines when a value is a known timezone, and "Config version 1 dates use the project's timezone" in `local-feature-flag-evaluator` defines what config version 1 evaluation does with it.

- A successful fresh response or cache hydration SHALL replace the timezone together with the definitions. One that leaves `timezone` out SHALL leave the snapshot without a timezone, even if the previous snapshot had one.
- A transient failure, `304 Not Modified`, or an empty, unavailable or failed provider read that keeps the existing definitions SHALL keep their timezone too.
- A change of `timezone` alone SHALL count as a definition-state change, as a change of matching version alone does.
- In data that the SDK hands to an external flag definition cache provider or another supported definition store, the SDK SHALL write the feed's `timezone` value unchanged in a top-level field named `timezone`, and SHALL omit the field when the feed had none. A reader SHALL take a cached `timezone` as the feed's, and cached data without the field, as an older SDK writes it, as a snapshot without a timezone. An unknown or unresolvable cached value SHALL NOT fail the read.

Why: an SDK reads dates without an offset in this timezone, so a snapshot and its timezone must stay paired across refreshes and shared caches. A snapshot without a timezone is safe: config version 2 dates that need one fall back, and config version 1 dates read as they did before the feed carried it.

#### Scenario: The cache round-trips the project's timezone (@server)
- **GIVEN** an SDK fetched definitions whose feed has `timezone` "Europe/Oslo"
- **WHEN** it hands them to its external flag definition cache provider, and another instance reads them with the fetch-decision operation returning false
- **THEN** the cached data has `timezone` "Europe/Oslo"
- **AND** the second instance reads dates without an offset in Europe/Oslo, without a direct flag definition API request

#### Scenario: Cached data without a timezone has none (@server)
- **GIVEN** cached data without `timezone`, as an older SDK writes it
- **WHEN** an SDK that reads the timezone loads it, after a snapshot that had `timezone` "Europe/Oslo"
- **THEN** the loaded snapshot has no timezone
- **AND** a config version 2 date that needs a timezone is not decided locally

#### Scenario: A refresh that keeps the definitions keeps their timezone (@server)
- **GIVEN** definitions with `timezone` "Europe/Oslo" and ETag `current` are loaded
- **WHEN** the next refresh returns `304`, fails with `503`, or reads an empty provider cache
- **THEN** the definitions and the timezone "Europe/Oslo" remain paired and usable

#### Scenario: A timezone change alone replaces the snapshot (@server)
- **GIVEN** definitions with `timezone` "UTC" are loaded and a date flag was evaluated with them
- **WHEN** otherwise identical definitions are refreshed with `timezone` "Europe/Oslo"
- **THEN** the next local evaluation of the date flag reads dates without an offset in Europe/Oslo
