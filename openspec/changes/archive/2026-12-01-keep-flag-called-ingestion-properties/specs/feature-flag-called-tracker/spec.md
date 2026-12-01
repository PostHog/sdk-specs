## MODIFIED Requirements

### Requirement: Minimal event mode for non-experiment flags

The SDK SHALL support a server-controlled "minimal event" mode that reduces `$feature_flag_called` event properties to a fixed allowlist instead of the full enriched properties dict, when both of the following hold:

- **The server has enabled the gate for the team.** Reported as `minimalFlagCalledEvents: true` on the remote `/flags` (v2) response, or `minimal_flag_called_events: true` on the local-evaluation flag-definitions payload used by SDKs that support local evaluation. Absent, falsy, or unrecognized-shape responses mean the gate is off.
- **The evaluated flag's server-reported experiment linkage is exactly `false`.** Flags report `has_experiment` as part of their evaluation metadata. If `has_experiment` is `true` (flag linked to an experiment), or unknown/missing (legacy response shape, stale cache, older server), the SDK MUST NOT minimize — it sends the full event. Only an explicit `false` triggers minimization.

When gated on, the event's properties SHALL be reduced to an allowlist covering, at minimum, these categories:

- **Flag identity and outcome** — the flag key, its resolved value, and the experiment-linkage flag itself (e.g. `$feature_flag`, `$feature_flag_response`, `$feature_flag_has_experiment`).
- **Evaluation debug scalars** the server/SDK already attaches (e.g. `$feature_flag_id`, `$feature_flag_version`, `$feature_flag_reason`, `$feature_flag_request_id`, `$feature_flag_evaluated_at`, `$feature_flag_error`, `locally_evaluated`).
- **Group and person-processing context** needed for correct downstream handling (e.g. `$groups`, `$process_person_profile`).
- **Session/SDK linkage** (e.g. `$session_id`, `$lib`, `$lib_version`) and, on server SDKs, the server marker (e.g. `$is_server`).
- **Static, low-cardinality platform/runtime identity properties** the SDK already attaches to every event, kept for platform/runtime breakdowns on flag-call debugging (e.g. `$os`/`$python_version` on posthog-python; the equivalent OS/runtime identity fields on other SDKs).
- **Session-attribution properties** — `$referring_domain` and the canonical campaign/click-id params the SDK already registers as super properties (e.g. `utm_source`, `utm_medium`, `utm_campaign`, `utm_content`, `utm_term`, `gad_source`, `mc_cid`, and click-id params such as `gclid`/`fbclid`). Web-analytics session-initial attribution (UTM values, channel type) is read from the **first event in a session**, and a minimized event can be that first event; stripping these would silently null out the whole session's attribution. Full `$referrer` remains excluded — only `$referring_domain` and the bare campaign-param keys survive minimization.
- **GeoIP opt-out:** `$geoip_disable`, whenever the SDK attaches it to the full event. Ingestion reads `$geoip_disable` on each event to decide whether to add GeoIP properties. Stripping it would turn GeoIP enrichment back on for flag calls from an app that disabled GeoIP.
- **Cookieless hash inputs:** when the event carries the cookieless marker `$cookieless_mode` set to `true`, the marker itself and the properties ingestion hashes to derive the cookieless distinct id and session id: `$raw_user_agent`, `$host`, `$timezone`, and `$cookieless_extra`, each whenever the SDK attaches it to the full event. Ingestion routes every event with `$cookieless_mode` set to `true` into cookieless processing and drops the event when `$raw_user_agent` or `$host` is missing, so stripping those two would lose every minimized flag call in cookieless mode. Ingestion picks the daily salt from the event's calendar day in `$timezone` and falls back to the team's timezone without it, so stripping `$timezone` can put the flag call on a different day's salt than the user's other events. Ingestion adds `$cookieless_extra` to the hash, so stripping it gives the flag call a different cookieless distinct id and session than the user's other events. `$ip` is also a hash input, but PostHog fills it in from the request, so SDKs do not send it. When the event does not carry `$cookieless_mode` set to `true`, `$raw_user_agent`, `$host`, `$timezone`, and `$cookieless_extra` SHALL still be stripped.
- **Session-initial device properties:** `$browser`, `$browser_version`, `$os`, `$os_version`, `$device_type`, `$viewport_width`, and `$viewport_height`, each whenever the SDK attaches it to the full event. The sessions table stores a session's initial browser, browser version, OS, OS version, device type, and viewport size from the **first event in the session**, and a minimized event can be that first event. The sessions table stores a missing property as an empty string (or `0` for the viewport size) rather than skipping the event, so stripping these would blank those session properties for the whole session. `$os` and `$os_version` also fall under the platform identity category above.
- **Session entry and end URL:** `$current_url`, whenever the SDK attaches it to the full event. The sessions table stores a session's entry URL from the **first event in the session** and its end URL from the last event in the session, and a minimized event can be either one. The sessions table stores a missing `$current_url` as an empty string rather than skipping the event, so stripping it would blank the session's entry URL or end URL.

Everything else — including super properties, custom event properties passed by the caller, and other enriched context tags — SHALL be stripped from a minimized event.

> Note (non-normative): the exact property allowlist is stated here at the category level, not as one fixed literal list, because SDKs differ in exactly which static platform fields they attach. posthog-python's allowlist (`$feature_flag`, `$feature_flag_response`, `$feature_flag_has_experiment`, `$feature_flag_id`, `$feature_flag_version`, `$feature_flag_reason`, `$feature_flag_request_id`, `$feature_flag_evaluated_at`, `$feature_flag_error`, `locally_evaluated`, `$groups`, `$process_person_profile`, `$session_id`, `$lib`, `$lib_version`, `$is_server`, `$geoip_disable`, `$os`, `$os_version`, `$os_distro`, `$python_runtime`, `$python_version`) is the reference implementation other SDKs describe mirroring.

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

#### Scenario: Minimal event keeps the cookieless hash inputs in cookieless mode (@client)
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

#### Scenario: Minimal event strips the cookieless hash inputs outside cookieless mode (@client)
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
  | $raw_user_agent | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host           | app.example.com                             |
  | $timezone       | Europe/London                               |
- **AND** a super property "$cookieless_extra" with value "tenant-42" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should not include "$raw_user_agent"
- **AND** the enqueued event properties should not include "$host"
- **AND** the enqueued event properties should not include "$timezone"
- **AND** the enqueued event properties should not include "$cookieless_extra"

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
