## MODIFIED Requirements

### Requirement: Minimal event mode for non-experiment flags

The SDK SHALL support a server-controlled "minimal event" mode that reduces `$feature_flag_called` event properties to a fixed allowlist instead of the full enriched properties dict, when both of the following hold:

- **The server has enabled the gate for the team.** Reported as `minimalFlagCalledEvents: true` on the remote `/flags` response (API `v=2` and later), or `minimal_flag_called_events: true` on the local-evaluation flag-definitions payload used by SDKs that support local evaluation. Absent, falsy, or unrecognized-shape responses mean the gate is off.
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

Everything else — including super properties, custom event properties passed by the caller, and other enriched context tags — SHALL be stripped from a minimized event.

> Note (non-normative): the exact property allowlist is stated here at the category level, not as one fixed literal list, because SDKs differ in exactly which static platform fields they attach. posthog-python's allowlist (`$feature_flag`, `$feature_flag_response`, `$feature_flag_has_experiment`, `$feature_flag_id`, `$feature_flag_version`, `$feature_flag_reason`, `$feature_flag_request_id`, `$feature_flag_evaluated_at`, `$feature_flag_error`, `locally_evaluated`, `$groups`, `$process_person_profile`, `$session_id`, `$lib`, `$lib_version`, `$is_server`, `$geoip_disable`, `$os`, `$os_version`, `$os_distro`, `$python_runtime`, `$python_version`) is the reference implementation other SDKs describe mirroring. For config version 2 events only, every SDK's allowlist also includes the config version 2 attribution properties listed above; config version 1 events use the allowlist above unchanged. `$feature_flag_reason` stays on the allowlist for config version 1 events; config version 2 events never carry it.

> Note (non-normative): posthog-python's list does not yet include `$ip` or the cookieless inputs, so an SDK that mirrors it still has to add every ingestion input listed above.

> Note (non-normative): the scenario step "the SDK attaches these properties to every event" means the SDK adds the values itself, as it does for its own platform, device, and request context. A harness binds it by setting the values where the SDK collects them, such as a stubbed device or request context, and not with `register()`. A harness binds only the rows its SDK collects and asserts only those rows.

If the gate is absent, the `has_experiment` signal is missing/unknown, or the flag is linked to an experiment, the SDK SHALL send the full, unminimized event unchanged — minimization fails safe to "send everything" rather than risk silently dropping properties a consumer depends on.

The gate SHALL persist alongside cached flag/local-evaluation definition state (including through external/shared `flag_definition_cache`-style provider round-trips) so it survives polls, `304 Not Modified` responses, and cache reloads without requiring a fresh network round trip to re-learn it.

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
