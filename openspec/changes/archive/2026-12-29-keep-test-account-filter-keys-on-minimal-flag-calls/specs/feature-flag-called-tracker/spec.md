## MODIFIED Requirements

### Requirement: Minimal event mode for non-experiment flags

The SDK SHALL support a server-controlled "minimal event" mode that reduces `$feature_flag_called` event properties to a fixed allowlist, plus the team's keep list, instead of the full enriched properties dict, when both of the following hold:

- **The server has enabled the gate for the team.** The remote `/flags` response (API `v=2` and later) reports the gate in `minimalFlagCalledEvents` and `minimalFlagCalledEventsKeep`. The local-evaluation flag-definitions payload used by SDKs that support local evaluation reports it in `minimal_flag_called_events` and `minimal_flag_called_events_keep`. "Per-team keep list for minimal flag-called events" defines which values turn the gate on. When neither field turns it on, the gate is off.
- **The evaluated flag's server-reported experiment linkage is exactly `false`.** Flags report `has_experiment` as part of their evaluation metadata. If `has_experiment` is `true` (flag linked to an experiment), or unknown/missing (legacy response shape, stale cache, older server), the SDK MUST NOT minimize — it sends the full event. Only an explicit `false` triggers minimization.

When gated on, the event's properties SHALL be reduced to an allowlist covering, at minimum, these categories:

- **Flag identity and outcome** — the flag key, its resolved value, and the experiment-linkage flag itself (e.g. `$feature_flag`, `$feature_flag_response`, `$feature_flag_has_experiment`).
- **Evaluation debug scalars** the server/SDK already attaches (e.g. `$feature_flag_id`, `$feature_flag_version`, `$feature_flag_reason`, `$feature_flag_request_id`, `$feature_flag_evaluated_at`, `$feature_flag_error`, `locally_evaluated`). A config version 2 event has no `$feature_flag_reason`; its `$feature_flag_reason_code` takes that place.
- **Group and person-processing context** needed for correct downstream handling (e.g. `$groups`, `$process_person_profile`).
- **Session/SDK linkage** (e.g. `$session_id`, `$lib`, `$lib_version`) and, on server SDKs, the server marker (e.g. `$is_server`).
- **Static, low-cardinality platform/runtime identity properties** the SDK already attaches to every event, kept for platform/runtime breakdowns on flag-call debugging (e.g. `$os`/`$python_version` on posthog-python; the equivalent OS/runtime identity fields on other SDKs).
- **Session-attribution properties** — `$referring_domain` and the canonical campaign/click-id params the SDK already registers as super properties (e.g. `utm_source`, `utm_medium`, `utm_campaign`, `utm_content`, `utm_term`, `gad_source`, `mc_cid`, and click-id params such as `gclid`/`fbclid`). Web-analytics session-initial attribution (UTM values, channel type) is read from the **first event in a session**, and a minimized event can be that first event; stripping these would silently null out the whole session's attribution. Full `$referrer` remains excluded — only `$referring_domain` and the bare campaign-param keys survive minimization.
- **Config version 2 attribution** — on a config version 2 event only, `$feature_flag_config_version`, `$feature_flag_reason_code`, `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`, whenever the event carries them (see "Config version 2 attribution on `$feature_flag_called`"). A minimized config version 1 event keeps the allowlist it has today and strips these names like any other property, even when a super property or caller property uses one of them. A config version 2 flag can report `has_experiment` as `false` while one of its experiment rules assigns a variant, because no experiment links to that rule yet, so a minimized event can be the only flag-called record of the rule and the variant. Ingestion also relies on `$feature_flag_config_version` to tell these events apart from config version 1 events.
- **Ingestion inputs:** `$geoip_disable`, `$ip`, `$cookieless_mode`, `$raw_user_agent`, `$host`, `$timezone`, and `$cookieless_extra`, each whenever the full event carries it, whether or not the event is in cookieless mode. Ingestion reads `$geoip_disable` on each event to decide whether to add GeoIP properties, so stripping it would turn GeoIP enrichment back on for flag calls from an app that disabled GeoIP. Ingestion fills in `$ip` from the capture request only when the event has none. A server SDK sends from the app's server, so stripping a visitor `$ip` that a server SDK attached would give the flag call the server's GeoIP location. Ingestion treats an event as cookieless when the `$cookieless_mode` property or the `cookieless_mode` capture option has a truthy value. It hashes `$ip`, `$raw_user_agent`, `$host`, `$timezone`, and `$cookieless_extra` to derive the event's distinct id and session id. It drops a cookieless event that is missing `$raw_user_agent`, `$ip`, or `$host`, and without `$timezone` or `$cookieless_extra` the flag call can get a different distinct id and session than the user's other events. The SDK keeps these properties without checking for cookieless mode, because cookieless mode can come from the `$cookieless_mode` property, from the `cookieless_mode` option at any layer, or from a `before_send` hook that runs after the allowlist.
- **Session-initial device properties (client SDKs only):** `$browser`, `$browser_version`, `$os`, `$os_name`, `$os_version`, `$device_type`, `$viewport_width`, and `$viewport_height`, each whenever the full event carries it. Ingestion copies `$os_name` into `$os` when the event has no `$os`, so an SDK that reports the OS as `$os_name` keeps `$os_name`. Sessions v2, the default sessions table, stores a session's initial browser, browser version, OS, OS version, device type, and viewport size from the **first event in the session**, and a minimized event can be that first event. Sessions v2 stores a missing property as an empty string (or `0` for the viewport size) rather than skipping the event, so stripping these would blank those session properties for the whole session. Sessions v3 stores a missing value as null, but these categories stay because sessions v2 is the default.
- **Session entry and end URL (client SDKs only):** `$current_url`, whenever the full event carries it. Sessions v2 reads the entry URL from the first event in the session and the end URL from the last, so stripping it blanks them the same way as the device properties above. Sessions v3 takes entry and end URLs from `$pageview` and `$screen` events first.

A server SDK SHALL strip `$current_url` and the session-initial device properties, except the ones the platform/runtime category keeps (such as `$os` and `$os_version`). That exception covers only values that describe the server's own host and runtime, not values taken from the request it is handling. On a server, `$current_url` is the URL of the backend request, which can be an API endpoint, so keeping it could make that endpoint a session's end URL.

Everything else — including super properties, custom event properties passed by the caller, and other enriched context tags — SHALL be stripped from a minimized event. The team's keep list overrides every stripping rule in this requirement (see "Per-team keep list for minimal flag-called events").

> Note (non-normative): the exact property allowlist is stated here at the category level, not as one fixed literal list, because SDKs differ in exactly which static platform fields they attach. posthog-python's allowlist (`$feature_flag`, `$feature_flag_response`, `$feature_flag_has_experiment`, `$feature_flag_id`, `$feature_flag_version`, `$feature_flag_reason`, `$feature_flag_request_id`, `$feature_flag_evaluated_at`, `$feature_flag_error`, `locally_evaluated`, `$groups`, `$process_person_profile`, `$session_id`, `$lib`, `$lib_version`, `$is_server`, `$geoip_disable`, `$os`, `$os_version`, `$os_distro`, `$python_runtime`, `$python_version`) is the reference implementation other SDKs describe mirroring. For config version 2 events only, every SDK's allowlist also includes the config version 2 attribution properties listed above; config version 1 events use the allowlist above unchanged. `$feature_flag_reason` stays on the allowlist for config version 1 events; config version 2 events never carry it.

> Note (non-normative): posthog-python's list does not yet include `$ip` or the cookieless inputs, so an SDK that mirrors it still has to add every ingestion input listed above.

> Note (non-normative): the scenario step "the SDK attaches these properties to every event" means the SDK adds the values itself, as it does for its own platform, device, and request context. A harness binds it by setting the values where the SDK collects them, such as a stubbed device or request context, and not with `register()`. A harness binds only the rows its SDK collects and asserts only those rows.

> Note (non-normative): the scenario step "the server reports the minimal-event gate as enabled" means `minimalFlagCalledEvents: true` on the `/flags` response, or `minimal_flag_called_events: true` on the definitions payload, with no keep list. The step "the server reports the minimal-event gate with ..." names the exact gate fields instead. For both steps, the harness sets the gate fields together with the cached flags, so the gate and the list come from one source. The step "the flags response carries ..." sets the mock server's next `/flags` response, which the SDK reads only when a later step loads flags.

If the gate is off, the `has_experiment` signal is missing/unknown, or the flag is linked to an experiment, the SDK SHALL send the full, unminimized event unchanged — minimization fails safe to "send everything" rather than risk silently dropping properties a consumer depends on.

The gate SHALL persist alongside cached flag/local-evaluation definition state (including through external/shared `flag_definition_cache`-style provider round-trips) so it survives polls, `304 Not Modified` responses, and cache reloads without requiring a fresh network round trip to re-learn it. The keep list persists with the gate under the same rules.

#### Scenario: Full event when the server does not report the gate (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" has no reported `has_experiment` and the server reports no minimal-event gate
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: Full event when the flag's experiment linkage is unknown (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" has no reported `has_experiment` value
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: Full event when the flag is linked to an experiment (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key           | value |
  | experiment-ui | true  |
- **AND** the flag "experiment-ui" reports `has_experiment` as true
- **WHEN** get feature flag "experiment-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: Minimal event when gated on and the flag has no experiment (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property     | value   |
  | $feature_flag | beta-ui |
  | $feature_flag_response | true |
  | $feature_flag_has_experiment | false |
- **AND** the enqueued event properties should not include "team"

#### Scenario: Minimal event preserves session-attribution properties but not the full referrer (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "$referring_domain" with value "google.com" is registered
- **AND** a super property "utm_source" with value "google" is registered
- **AND** a super property "$referrer" with value "https://google.com/search?q=posthog" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property           | value      |
  | $referring_domain  | google.com |
  | utm_source         | google     |
- **AND** the enqueued event properties should not include "$referrer"

#### Scenario: Minimal event keeps the GeoIP opt-out the SDK attaches (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property       | value |
  | $geoip_disable | true  |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property       | value |
  | $geoip_disable | true  |

#### Scenario: Minimal event keeps the cookieless inputs in cookieless mode (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property         | value                                       |
  | $cookieless_mode | true                                        |
  | $raw_user_agent  | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host            | app.example.com                             |
  | $timezone        | Europe/London                               |
- **AND** a super property "$cookieless_extra" with value "tenant-42" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property          | value                                       |
  | $cookieless_mode  | true                                        |
  | $raw_user_agent   | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host             | app.example.com                             |
  | $timezone         | Europe/London                               |
  | $cookieless_extra | tenant-42                                   |

#### Scenario: Minimal event keeps the ingestion inputs outside cookieless mode (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property        | value                                       |
  | $ip             | 203.0.113.7                                 |
  | $raw_user_agent | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host           | app.example.com                             |
  | $timezone       | Europe/London                               |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property        | value                                       |
  | $ip             | 203.0.113.7                                 |
  | $raw_user_agent | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host           | app.example.com                             |
  | $timezone       | Europe/London                               |

#### Scenario: Minimal event keeps the ingestion inputs when cookieless mode is an option (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK-level default options carry "cookieless_mode" equal to true
- **AND** the SDK attaches these properties to every event:
  | property        | value                                       |
  | $ip             | 203.0.113.7                                 |
  | $raw_user_agent | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host           | app.example.com                             |
  | $timezone       | Europe/London                               |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property        | value                                       |
  | $ip             | 203.0.113.7                                 |
  | $raw_user_agent | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host           | app.example.com                             |
  | $timezone       | Europe/London                               |

#### Scenario: Minimal event keeps the session-initial device properties (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property         | value     |
  | $browser         | Chrome    |
  | $browser_version | 120       |
  | $os              | Mac OS X  |
  | $os_version      | 14.0      |
  | $device_type     | Desktop   |
  | $viewport_width  | 1440      |
  | $viewport_height | 900       |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property         | value     |
  | $browser         | Chrome    |
  | $browser_version | 120       |
  | $os              | Mac OS X  |
  | $os_version      | 14.0      |
  | $device_type     | Desktop   |
  | $viewport_width  | 1440      |
  | $viewport_height | 900       |

#### Scenario: Minimal event keeps the mobile OS and device properties (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property     | value   |
  | $os_name     | Android |
  | $os_version  | 14      |
  | $device_type | Mobile  |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property     | value   |
  | $os_name     | Android |
  | $os_version  | 14      |
  | $device_type | Mobile  |

#### Scenario: Server minimal event strips the request URL and browser properties (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property     | value                                |
  | $current_url | https://api.example.com/api/checkout |
  | $browser     | Chrome                               |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should not include "$current_url"
- **AND** the enqueued event properties should not include "$browser"

#### Scenario: Minimal event keeps the current URL (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property     | value                            |
  | $current_url | https://app.example.com/pricing  |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property     | value                            |
  | $current_url | https://app.example.com/pricing  |

#### Scenario: Gate persists across a local-evaluation definitions refresh (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events` as true
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **WHEN** the local-evaluation definitions are refreshed via a `304 Not Modified` response
- **AND** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist

#### Scenario: Minimal event keeps config version 2 attribution (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** the loaded record for "checkout-flow" has value true, reason code `experiment_split`, config version 2, rule type `experiment`, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13", variant key "test" and `has_experiment` false
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "checkout-flow" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property                     | value                                |
  | $feature_flag                | checkout-flow                        |
  | $feature_flag_response       | true                                 |
  | $feature_flag_config_version | 2                                    |
  | $feature_flag_reason_code    | experiment_split                     |
  | $feature_flag_rule_id        | 3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13 |
  | $feature_flag_rule_type      | experiment                           |
  | $feature_flag_variant_key    | test                                 |
- **AND** the enqueued event properties should not include "team"
- **AND** the enqueued event properties should not include "$feature_flag_reason"

#### Scenario: A minimized config version 1 event does not keep attribution names (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" is a config version 1 flag that reports `has_experiment` as false
- **AND** a super property "$feature_flag_rule_id" with value "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "$feature_flag_rule_id"
- **AND** the enqueued event properties should not include "$feature_flag_config_version"

## ADDED Requirements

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

> Note (non-normative): how the server builds the list. SDKs must not depend on any of it. The list holds the keys of two kinds of entry in the team's test-account filter (`Team.test_account_filters`, edited under "Filter out internal and test users"). The first kind has the `type` `event` or no `type`, because queries treat a missing type as an event property. The second kind has the `type` `feature`, which reads `$feature/<key>` event properties. It leaves out keys that capture or ingestion set, or that are columns, because they survive minimization anyway: `distinct_id`, `$ip`, `$geoip_*` except `$geoip_disable`, `$group_0` to `$group_4`, and every `event_metadata` entry. It expands each virtual property (`$virt_*`, such as `$virt_is_bot` and `$virt_traffic_type`) into the event properties that the virtual property reads. It is deduplicated and sorted. It holds key names only and never filter values, because anyone with the public project token can read the flags responses, and filter values can hold emails and IP addresses. When the server cannot show that the list is complete for a team with minimal events on, such as when the filter has a `hogql` entry or too many keys, it fails closed: it sends neither the list nor a `true` boolean, so SDKs send full events.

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
