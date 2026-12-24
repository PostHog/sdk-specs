## MODIFIED Requirements

### Requirement: Semantic-version criteria use consistent normalization and range matching

For direct `semver_eq`, `semver_neq`, `semver_gt`, `semver_gte`, `semver_lt`, and `semver_lte`, the evaluator SHALL stringify each JSON operand, remove one lowercase `v` prefix only when it is the first character, then trim surrounding whitespace. It SHALL pad an omitted minor or patch component with zero and strip leading zeros from all-numeric core components before parsing. Thus `v1.02`, `v 1.02`, and ` 1.02 ` normalize to `1.2.0`, while ` v1.02 ` is invalid because prefix removal occurs before trimming. JSON numeric properties such as `1` and `1.2` are runtime-compatible and normalize to `1.0.0` and `1.2.0`.

Core components SHALL be unsigned 64-bit integers written with ASCII decimal digits `0` through `9` only, as the flags service's own parser accepts. The same holds for the numeric identifiers of a prerelease or build suffix and for the numeric components of a `semver_tilde`, `semver_caret`, or `semver_wildcard` range. A component containing any other Unicode decimal digit, such as the Arabic-Indic `١٢` or the fullwidth `１２`, SHALL make that version or range invalid rather than being read as its numeric value: the evaluator SHALL NOT use a digit test or an integer conversion whose accepted alphabet is wider than ASCII. An invalid property version and an invalid condition version or range then resolve as this requirement already defines. More than three core components, an empty prerelease suffix such as `1.2.3-`, and other invalid SemVer syntax SHALL be rejected. Prerelease identifiers SHALL use standard SemVer precedence. Direct equality SHALL distinguish versions whose build metadata differs. Direct ordering SHALL compare dot-separated build identifiers lexicographically, comparing numeric identifiers numerically and sorting them before nonnumeric identifiers. Range matching SHALL ignore build metadata.

For `semver_tilde` and `semver_caret`, the evaluator SHALL normalize and pad the condition to a complete version before applying the corresponding range. Consequently `~1` behaves as `~1.0.0`, and `^0` behaves as `^0.0.0`. For `semver_wildcard`, it SHALL strip leading zeros from numeric components without padding and accept `*`, `x`, or `X` as wildcard tokens. Supported spellings include `*`, `x`, `X`, `1.*`, `1.*.*`, and `1.2.*`; an interior wildcard such as `1.*.3` is invalid. A condition without a wildcard token, such as `1.2`, uses caret semantics.

A prerelease property SHALL satisfy a range only when the range contains a prerelease comparator with the same major, minor, and patch tuple. An invalid property version SHALL be a definitive no-match for every semantic-version operator, including `semver_neq`; an omitted or invalid condition version or range SHALL be inconclusive. For a key listed as known absent, every semantic-version operator SHALL be a definitive no-match, and the evaluator SHALL NOT parse a present condition version or range, so an invalid one does not change the result, as the canonical operator inventory requirement defines.

#### Scenario Outline: Direct semantic-version comparison uses normalized total ordering (@server)
- **GIVEN** a local property condition with operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion result should be <result>

  | operator | condition | property | result |
  | `semver_eq` | `"1.2.0"` | `"v1.02"` | true |
  | `semver_eq` | `"1.2.0"` | `"v 1.02"` | true |
  | `semver_eq` | `"1.2.0"` | `" v1.02 "` | false |
  | `semver_eq` | `"1.2.0"` | `1.2` | true |
  | `semver_neq` | `"1.2.0"` | `"1.2.1"` | true |
  | `semver_gt` | `"1.2.3-beta.1"` | `"1.2.3"` | true |
  | `semver_gte` | `"1.2.3"` | `"1.2.3"` | true |
  | `semver_eq` | `"1.2.3"` | `"1.2.3+build.7"` | false |
  | `semver_gt` | `"1.2.3+build.1"` | `"1.2.3+build.2"` | true |
  | `semver_lt` | `"2.0.0"` | `"1.9.9"` | true |
  | `semver_lte` | `"1.2.3"` | `"1.2.4"` | false |
  | `semver_neq` | `"1.2.3"` | `"not-a-version"` | false |
  | `semver_eq` | `"1.2.3"` | `"1.2.3.4"` | false |
  | `semver_eq` | `"1.2.3-"` | `"1.2.3"` | inconclusive |
  | `semver_gt` | `"1.0.0"` | `"١٢.0.0"` | false |
  | `semver_gt` | `"1.0.0"` | `"１２.0.0"` | false |
  | `semver_gt` | `"１.0.0"` | `"12.0.0"` | inconclusive |

#### Scenario Outline: Semantic-version ranges use consistent boundaries (@server)
- **GIVEN** a local property condition with operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion result should be <result>

  | operator | condition | property | result |
  | `semver_tilde` | `"1.2.3"` | `"1.2.9"` | true |
  | `semver_tilde` | `"1.2.3"` | `"1.3.0"` | false |
  | `semver_tilde` | `"1"` | `"1.1.0"` | false |
  | `semver_caret` | `"1.2.3"` | `"1.9.9"` | true |
  | `semver_caret` | `"1.2.3"` | `"2.0.0"` | false |
  | `semver_caret` | `"0.2.3"` | `"0.3.0"` | false |
  | `semver_caret` | `"0"` | `"0.0.1"` | false |
  | `semver_caret` | `"0.0.0"` | `"0.0.1"` | false |
  | `semver_tilde` | `"1.2.0"` | `1.2` | true |
  | `semver_tilde` | `"1.2.3+build.7"` | `"1.2.4+other"` | true |
  | `semver_wildcard` | `"1.2.*"` | `"1.2.99"` | true |
  | `semver_wildcard` | `"1.2.*"` | `"1.3.0"` | false |
  | `semver_wildcard` | `"1.*.*"` | `"1.9.0"` | true |
  | `semver_wildcard` | `"1.2"` | `"1.9.0"` | true |
  | `semver_wildcard` | `"1.*.3"` | `"1.2.3"` | inconclusive |
  | `semver_tilde` | `"not-a-range"` | `"1.2.3"` | inconclusive |

#### Scenario Outline: Semantic-version ranges apply prerelease admission (@server)
- **GIVEN** a local property condition with operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion match result should be <matches>

  | operator | condition | property | matches |
  | `semver_tilde` | `"1.2.3"` | `"1.2.4-beta.1"` | false |
  | `semver_caret` | `"1.2.3"` | `"1.3.0-beta.1"` | false |
  | `semver_wildcard` | `"1.2.*"` | `"1.2.4-beta.1"` | false |
  | `semver_tilde` | `"1.2.3-beta.1"` | `"1.2.3-beta.2"` | true |
  | `semver_tilde` | `"1.2.3-beta.1"` | `"1.2.4-beta.1"` | false |

