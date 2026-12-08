## ADDED Requirements

### Requirement: Definition snapshots retain the project's timezone

The loader SHALL deserialize the definitions response's top-level `timezone`, the IANA name of the project's timezone that the flags service reads dates in, such as `Europe/Oslo`, and retain it with the complete definition snapshot under the replacement, preservation and state-change rules that "Definition snapshots retain the property matching version" gives the matching version. The flags service sends it in the legacy and the version 2 feed. Older servers and older cached data leave it out, and a snapshot from a response or cache entry without it has no timezone.

The SDK knows the project's timezone when the retained value is a non-empty string that its runtime resolves to a timezone. A missing `timezone`, `null`, another JSON type, an empty string, or a name that the runtime cannot resolve is an unknown timezone. An unknown timezone SHALL NOT fail the load or a cache read.

In data that the SDK hands to an external flag definition cache provider or another supported definition store, the SDK SHALL write the feed's `timezone` value unchanged in a top-level field named `timezone`, and SHALL omit the field when the feed had none. A reader SHALL take a cached `timezone` as the feed's.

Why: an SDK reads dates without an offset in this timezone, so a snapshot and its timezone must stay paired across refreshes and shared caches.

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
