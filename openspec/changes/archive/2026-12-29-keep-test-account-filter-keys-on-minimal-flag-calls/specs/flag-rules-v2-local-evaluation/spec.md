## MODIFIED Requirements

### Requirement: Loading the version 2 feed

The SDK SHALL read the version 2 feed as it reads the legacy feed: `flags`, `group_type_mapping`, `cohorts`, and the optional `minimal_flag_called_events`, `minimal_flag_called_events_keep`, `property_matching_version` and `timezone` (see "Dates are read in the project's timezone"). The `flags` list holds config version 1 entries, exactly as the legacy feed carries them, and config version 2 entries, inactive ones included. For a project without config version 2 flags, the flags service answers `v=2` with the legacy body and its ETag. The SDK SHALL load that body as a complete version 2 feed, and its results SHALL NOT change.

The flags service also answers `v=2` with the legacy body and its ETag while a project's version 2 entry is missing or cannot be read, for a project with config version 2 flags too. The SDK loads that body the same way. The project's config version 2 flags then have no local definition until a later response carries them, as for a key the feed leaves out.

The SDK does not read the optional team setting `null_counts_as_not_set` yet, as config version 1 local evaluation does not read it today. It ignores the field like any other unknown top-level field, and a JSON `null` that the caller supplies is a present value: `is_set` matches it and `is_not_set` does not. A later change specifies the setting for both config versions together.

The SDK SHALL load every entry it can read. It SHALL NOT reject the feed, or another entry, because one entry is unsupported. It SHALL ignore top-level fields, and entry fields outside `filters`, that it does not know. The entry fields that describe the row, such as `evaluation_runtime` and `evaluation_contexts`, mean for a config version 2 entry what they mean for a config version 1 entry. `ensure_experience_continuity` and `bucketing_identifier` do not apply to a config version 2 entry (see "Ordered evaluation of config version 2 flags").

#### Scenario: A legacy body is a complete version 2 feed (@server)
- **GIVEN** a project has only config version 1 flags, and the flags service answers `v=2` with the legacy body
- **WHEN** the SDK loads the body and evaluates the config version 1 flag "legacy-banner"
- **THEN** the result is the result the SDK returned before it requested `v=2`
- **AND** no remote evaluation request is sent

#### Scenario: Config version 1 and 2 entries load side by side (@server)
- **GIVEN** the feed holds the config version 1 flag "legacy-banner" and the config version 2 flag "layout-preview"
- **WHEN** both flags are read locally
- **THEN** the config version 1 evaluator decides "legacy-banner" and the config version 2 evaluator decides "layout-preview"
- **AND** no remote evaluation request is sent

#### Scenario: An unknown entry field outside filters is ignored (@server)
- **GIVEN** a config version 2 entry carries an entry field that this SDK does not know, outside `filters`
- **WHEN** the feed is loaded and the flag is read
- **THEN** the flag is evaluated as if the field were absent
