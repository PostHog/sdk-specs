## MODIFIED Requirements

### Requirement: Per-team keep list for minimal flag-called events

The SDK SHALL read a per-team list of event property keys that a minimized `$feature_flag_called` event keeps on top of the SDK's minimal allowlist. The list arrives in these fields:

| Source | Field | Type |
| --- | --- | --- |
| Remote `/flags` response, API `v=2` and later | `minimalFlagCalledEventsKeep` | array of strings |
| Local-evaluation definitions payload, legacy and version 2 feeds | `minimal_flag_called_events_keep` | array of strings |

For context, the server fills the fields in this way, except when it fails closed as the note below describes. The SDK follows the gate rule below for every combination, including ones that the server does not send:

- A team with minimal events on and at least one key to keep gets the list. Its `/flags` response does not carry `minimalFlagCalledEvents`, and its definitions payload carries `minimal_flag_called_events` as `false` or not at all. An SDK that predates the list therefore sees the gate as off and sends full events.
- A team with minimal events on and no key to keep gets `minimalFlagCalledEvents: true` (`minimal_flag_called_events: true` on the definitions payload) and no list.
- A team with minimal events off gets neither the list nor a `true` boolean.

**Gate.** The SDK SHALL treat the minimal-event gate as on when `minimalFlagCalledEvents` is exactly `true`, or when `minimalFlagCalledEventsKeep` is a valid list with at least one entry, whatever the boolean says. Otherwise the gate is off. A valid list is an array whose entries are all strings. The SDK SHALL treat an invalid list as absent, and an invalid list SHALL NOT make the SDK reject the rest of the `/flags` response or definitions payload. For local evaluation the same rules apply to `minimal_flag_called_events` and `minimal_flag_called_events_keep`.

**Allowlist.** When the gate is on and the evaluated flag's `has_experiment` is exactly `false`, the minimized event SHALL keep every property of the SDK's minimal allowlist (see "Minimal event mode for non-experiment flags") and every top-level property of the event's own whose key equals an entry of the list. Keys match exactly and case-sensitively. In a language with prototype inheritance, a listed key such as `toString` or `__proto__` SHALL NOT match an inherited member or change the event's prototype.

- The SDK SHALL keep a listed key only when the full event carries it, and SHALL keep the full event's value. It SHALL NOT add a listed key that the full event lacks, set it to `null`, or fill in a default.
- A listed key SHALL be kept even when another rule for minimized events, in this spec or another one, would strip it. Examples are the rule that a server SDK strips `$current_url` and the session-initial device properties, the rule that a config version 1 event strips the config version 2 attribution names, and the rule in `session-replay-debug-properties` that strips `$recording_status` and every `$sdk_debug_*` key.
- The SDK SHALL use every entry as sent. It SHALL NOT drop, rewrite, or expand an entry, including a key the SDK sets itself.

**Experiment-linked flags.** The list can turn the gate on, but it does not change the `has_experiment` condition in "Minimal event mode for non-experiment flags". A flag whose `has_experiment` is not exactly `false` SHALL still send the full event.

**Source and lifecycle.**

- The SDK SHALL take the gate and the list from the same source: the same `/flags` response, or the same definitions snapshot. It SHALL NOT combine the gate from one source with the list from another. An SDK that keeps one current gate for the whole client SHALL replace the gate and the list together, whichever source it last read.
- A client SDK SHALL store the list with the stored gate, in persistent storage when it persists the gate. Each time it stores the gate from a `/flags` response, it SHALL replace the stored list with that response's list. A response without the list clears the stored list, even when it still carries `minimalFlagCalledEvents: true`. Whatever leaves the stored gate in place, such as a failed request, SHALL leave the stored list in place too. Whatever clears the stored gate, such as `reset()`, SHALL clear the stored list too, because a list that stays behind turns the gate on by itself. An SDK that stores the boolean where an earlier version of the SDK reads it SHALL store the boolean from the response, not the gate computed from the list.
- When an earlier version of a client SDK can write the same persistent storage, the SDK SHOULD tie the stored list to the stored flags it came with, for example by a request ID, and ignore the list when they don't match. The earlier version replaces the flags and leaves a list it doesn't know in place, and that list would apply until the next successful `/flags` response.
- A server SDK that uses local evaluation SHALL take the list from each definitions payload it loads, together with the gate. A loaded payload without the list clears the list. A `304 Not Modified` response keeps the current snapshot and its list. Whatever clears the loaded definitions or the gate, such as an unauthorized or quota-limited response, SHALL clear the list too. Definitions that pass through an external flag definition cache provider carry the list in `minimal_flag_called_events_keep` (see `flag-definition-loader`, "External flag definition cache providers").

> Note (non-normative): how the server builds the list. SDKs must not depend on any of it. The list holds the keys of two kinds of entry in the team's test-account filter (`Team.test_account_filters`, edited under "Filter out internal and test users"). The first kind has the `type` `event` or no `type`, because queries treat a missing type as an event property. The second kind has the `type` `feature`, which reads `$feature/<key>` event properties. The list includes every event property key that a filter reads, such as `distinct_id`, `$ip`, `$geoip_*` and `$group_0` to `$group_4`. Ingestion sets `$ip`, `$geoip_*` and `$group_0` to `$group_4` only on some events, and on the others the filter reads the value that the caller sent. An `event_metadata` entry adds no key, because it reads event columns and not properties. The server expands each virtual property (`$virt_*`, such as `$virt_is_bot` and `$virt_traffic_type`) into the event properties that the virtual property reads. For example, `$virt_is_bot` expands to both `$ip` and `$raw_user_agent`, but `$virt_mcp_harness` adds no key, because it reads event properties only on events whose names start with `$mcp_`, and a flag call is not one of them. The list is deduplicated and sorted. It holds key names only and never filter values, because anyone with the public project token can read the flags responses, and filter values can hold emails and IP addresses. When the server cannot show that the list is complete for a team with minimal events on, such as when the filter has a `hogql` entry, an entry on `$active_feature_flags` or `$feature_flags`, or too many keys, it fails closed: it sends neither the list nor a `true` boolean, so SDKs send full events. An entry on `$active_feature_flags` or `$feature_flags` fails closed because PostHog rebuilds both properties from every `$feature/<key>` value on the event, and no list can name them all.

Why: queries with "filter test accounts" on check each event-property entry of the test-account filter against each event row. A missing property passes an `is_not`, `not_icontains` or `not_regex` check, so a minimized event from localhost, staging, or internal traffic that drops the filtered property counts as real traffic. Filters read customer super properties such as `environment` or `is_internal`, which no fixed allowlist can name, and an admin can add an entry after minimal events are on. Sending the list with the flags payloads keeps it current with the filter.

#### Scenario: A keep list alone turns minimal events on and keeps its keys (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["environment", "realm"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **AND** a super property "realm" with value "eu" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
  | realm       | eu      |
- **AND** the enqueued event properties should not include "team"

#### Scenario: The boolean alone keeps only the minimal allowlist (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEvents` as true and no `minimalFlagCalledEventsKeep`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "environment"
- **AND** the enqueued event properties should not include "team"

#### Scenario: The boolean and a keep list together keep the listed keys (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEvents` as true and `minimalFlagCalledEventsKeep` as `["environment"]`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "team"

#### Scenario: An empty keep list alone does not turn minimal events on (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `[]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
  | team        | growth  |

#### Scenario: An empty keep list with the boolean keeps only the minimal allowlist (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEvents` as true and `minimalFlagCalledEventsKeep` as `[]`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "environment"

#### Scenario: A keep list that is not an array is ignored (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as the string "environment" and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: A listed key the event lacks is not added (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["environment", "is_internal"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "is_internal"
- **AND** the enqueued event properties should not include "team"

#### Scenario: An experiment-linked flag sends the full event despite a keep list (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["environment"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as true
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized
- **AND** the enqueued event properties should include:
  | property | value  |
  | team     | growth |

#### Scenario: A later flags response without the keep list clears it (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **AND** the flags response carries `minimalFlagCalledEventsKeep` as `["environment"]` and no `minimalFlagCalledEvents`, with "beta-ui" true and `has_experiment` false
- **AND** feature flags are loaded from the remote flags endpoint
- **AND** get feature flag "beta-ui" is called
- **WHEN** the next flags response carries `minimalFlagCalledEvents` as true and no `minimalFlagCalledEventsKeep`, with "beta-ui" false and `has_experiment` false
- **AND** feature flags are reloaded
- **AND** get feature flag "beta-ui" is called
- **THEN** the "$feature_flag_called" event for response true should include "environment"
- **AND** the "$feature_flag_called" event for response true should not include "team"
- **AND** the "$feature_flag_called" event for response false should be minimized per the allowlist
- **AND** the "$feature_flag_called" event for response false should not include "environment"

#### Scenario: A failed flags request keeps the stored keep list (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **AND** the flags response carries `minimalFlagCalledEventsKeep` as `["environment"]` and no `minimalFlagCalledEvents`, with "beta-ui" true and `has_experiment` false
- **AND** feature flags are loaded from the remote flags endpoint
- **WHEN** the mock server will fail the next feature flag request with status 500
- **AND** feature flags are reloaded
- **AND** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "team"

#### Scenario: Local evaluation reads the keep list from the definitions payload (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events_keep` as `["environment"]` and `minimal_flag_called_events` as false
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property          | value   |
  | locally_evaluated | true    |
  | environment       | staging |
- **AND** the enqueued event properties should not include "team"

#### Scenario: The keep list persists across a definitions 304 (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events_keep` as `["environment"]` and `minimal_flag_called_events` as false
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** the local-evaluation definitions are refreshed via a `304 Not Modified` response
- **AND** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "team"

#### Scenario: A refreshed definitions payload without the keep list clears it (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events_keep` as `["environment"]` and `minimal_flag_called_events` as false
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** the local-evaluation definitions are refreshed with a `200` payload that carries `minimal_flag_called_events` as true and no `minimal_flag_called_events_keep`
- **AND** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "environment"

#### Scenario: A listed key overrides the server strip rule (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events_keep` as `["$current_url"]` and `minimal_flag_called_events` as false
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "$current_url" with value "https://api.example.com/api/checkout" is registered
- **AND** a super property "$browser" with value "Chrome" is registered
- **WHEN** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** the enqueued event properties should include:
  | property     | value                                |
  | $current_url | https://api.example.com/api/checkout |
- **AND** the enqueued event properties should not include "$browser"

#### Scenario: A keep list with a non-string entry is ignored (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["environment", 42]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: An invalid keep list with the boolean keeps only the minimal allowlist (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEvents` as true and `minimalFlagCalledEventsKeep` as `["environment", 42]`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "environment"

#### Scenario: Keep-list keys match case-sensitively (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["Environment"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should not include "environment"
- **AND** the enqueued event properties should not include "Environment"

#### Scenario: A listed key overrides the config version 1 attribution strip (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["$feature_flag_variant_key"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" is a config version 1 flag that reports `has_experiment` as false
- **AND** a super property "$feature_flag_variant_key" with value "test" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued event properties should include:
  | property                  | value |
  | $feature_flag_variant_key | test  |
- **AND** the enqueued event properties should not include "$feature_flag_config_version"
- **AND** the enqueued event properties should not include "team"

#### Scenario: A persisted keep list survives a restart (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the flags response carries `minimalFlagCalledEventsKeep` as `["environment"]` and no `minimalFlagCalledEvents`, with "beta-ui" true and `has_experiment` false
- **AND** feature flags are loaded from the remote flags endpoint
- **WHEN** the mock server will fail the next feature flag request with status 500
- **AND** the SDK is restarted against the same persistent storage
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **AND** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "team"
