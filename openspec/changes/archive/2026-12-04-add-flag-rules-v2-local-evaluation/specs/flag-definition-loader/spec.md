## ADDED Requirements

### Requirement: Shared definition caches keep config version 1 entries in `flags`

An SDK that requests the version 2 definitions feed (`flag-rules-v2-local-evaluation`) SHALL write only config version 1 entries, as "The config version selects the evaluator" in `local-feature-flag-evaluator` defines them, to the `flags` field of the data it hands to an external flag definition cache provider or another supported definition store. It SHALL write every other entry of the feed, in feed order, to a separate field named `flags_v2`, and SHALL omit `flags_v2` when there is no such entry. An entry whose `filters.version` is a boolean, a string or `null` therefore goes to `flags_v2`, and `true` is not `1`. The other fields of the cached data do not change. The SDK ignores the feed field `null_counts_as_not_set` for now, as "Loading the version 2 feed" in `flag-rules-v2-local-evaluation` says, so the cached data need not carry it.

When it reads cached data, such an SDK SHALL load the entries of both fields and choose each entry's evaluator by that entry's own `filters.version`, as "The config version selects the evaluator" in `local-feature-flag-evaluator` defines, whichever field holds it. Cached data without `flags_v2` loads as a snapshot without config version 2 flags: those keys have no local definition, so a single read fetches them remotely, as it does any key without a local definition. The reader SHALL treat a `flags_v2` that is `null`, or that is not a list, as omitted, because a cache provider's serializer can write an absent list as `null`. Cached data with an empty `flags` and a non-empty `flags_v2` is a loaded snapshot of those entries, not an empty cache.

When such an SDK installs definitions that it read from the cache, and they are not the definitions that its stored ETag validates, it SHALL drop that ETag, so that its next definitions request carries no `If-None-Match`. It MAY keep the ETag when it installs the definitions that the ETag validates. If it kept the ETag of other definitions, a `304` would keep the cached ones, such as a snapshot without config version 2 flags that an older release wrote, until the project's flags next change.

An SDK release that does not request the version 2 feed reads only `flags`, also in a worker that only reads the cache and never sends a definitions request itself. It therefore never receives a config version 2 document from data that a newer SDK wrote, and a provider that drops fields it does not know loses only the config version 2 flags. A release reads `flags_v2` only once it also requests the version 2 feed, so the ETag rule above covers every reader of `flags_v2`.

Why: several SDK releases can share one cache. An SDK without a config version 2 evaluator that found a config version 2 document in `flags` would return `false` for that flag as a local result, with no fallback. A release that read `flags_v2` but polled the legacy feed could keep a config version 2 flag after it changed: the legacy feed leaves the flag out, so its ETag stays the same and the release's conditional request gets `304`.

#### Scenario: The writer keeps config version 2 entries out of flags (@server)
- **GIVEN** an SDK with `flag-rules-v2-local-evaluation` fetched a version 2 feed with the config version 1 flag "legacy-banner", the config version 2 flag "layout-preview" and the config version 3 flag "future-config-version"
- **WHEN** it hands the definitions to its external flag definition cache provider
- **THEN** the cached `flags` field holds only "legacy-banner"
- **AND** the cached `flags_v2` field holds "layout-preview" and "future-config-version", in that order
- **AND** `group_type_mapping`, `cohorts`, `minimal_flag_called_events` and `property_matching_version` are cached as before

#### Scenario: A reader that does not request the version 2 feed sees only config version 1 flags (@server)
- **GIVEN** cached data with "legacy-banner" in `flags` and "layout-preview" in `flags_v2`
- **WHEN** an SDK that does not request the version 2 feed reads it with the fetch-decision operation returning false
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

#### Scenario: Definitions read from the cache drop the ETag of other definitions (@server)
- **GIVEN** an SDK with `flag-rules-v2-local-evaluation` fetched a version 2 feed with ETag `W/"definitions-v2"` that holds "legacy-banner" and "layout-preview"
- **AND** it then read cached data with "legacy-banner" in `flags` and no `flags_v2`, with the fetch-decision operation returning false
- **WHEN** it sends its next definitions request
- **THEN** the request carries no `If-None-Match`

#### Scenario: Cached data with only config version 2 entries is loaded (@server)
- **GIVEN** cached data with an empty `flags` list and "layout-preview" in `flags_v2`
- **WHEN** an SDK with `flag-rules-v2-local-evaluation` reads it with the fetch-decision operation returning false
- **THEN** it evaluates "layout-preview" with the config version 2 evaluator
- **AND** no direct flag definition API request is sent
