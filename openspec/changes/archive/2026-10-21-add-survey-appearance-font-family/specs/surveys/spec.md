## ADDED Requirements

### Requirement: Survey appearance font family

A survey definition's `appearance.fontFamily` names the font its UI SHALL use. An SDK that renders
built-in survey UI SHALL apply the resolved font across the whole survey surface — question text,
description, intro screen, confirmation message, button labels, and text input value and
placeholder — rather than to a subset of that text. Applying it SHALL NOT change any other
appearance attribute the renderer already sets: font sizes, weights, text-style scaling, and colors
are unaffected.

The value is a CSS `font-family` list. A renderer that is not resolving CSS SHALL use only the first
family in that list: the content of a leading quoted name (which may itself contain commas), or
otherwise the text before the first comma, with surrounding whitespace and quotes removed. It SHALL
NOT pass the remaining entries, the separators, or the quotes to its font loader. It SHALL pass the
family name with its original casing to a font loader that resolves names case-sensitively, such as
an app-bundled-font loader. It SHOULD match case-insensitively where the platform's system-font
lookup supports it, and MAY lowercase a name only to match a known lowercase system-font alias.

The field SHALL be treated as unset when it is absent, null, empty or whitespace-only, or when its
first family is empty. An unset field SHALL render in the SDK's default survey font, the font its
survey UI uses when no family is given, so a survey that sets none looks unchanged. A CSS renderer
MAY treat an absent field as `inherit`.

The CSS keyword `inherit` (case-insensitive) is the survey editor's default and means the host's
font. A CSS renderer MAY emit it verbatim so the survey takes the host document's font. A non-CSS
renderer SHALL render it in the font the host application configured for surveys when the SDK
supports such a setting, and otherwise in the SDK's default survey font. The CSS generic family
`system-ui` (case-insensitive) means the platform's system UI font. A non-CSS renderer SHALL render
it in the platform system font, which is the same as the default survey font on platforms whose
default is already the system font. Neither keyword names a family, so a non-CSS renderer MUST NOT
pass either to its font loader.

A named family the platform cannot resolve SHALL fall back to the SDK's default survey font. The
fallback MUST NOT raise into the host application and MUST NOT prevent the survey from being
displayed. A CSS renderer SHALL keep its default font stack after a requested named or generic
family so the fallback happens during font matching, and SHALL NOT append it after `inherit`,
because a CSS-wide keyword cannot be part of a list.

An SDK that does not render surveys itself but builds a display model for a host, wrapper, or
framework-native UI layer SHALL carry `fontFamily` through that model unchanged, including a CSS
list or an `inherit` value, so the rendering layer resolves it under this requirement.

#### Scenario: A survey appearance font family is applied across the survey
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `fontFamily` set to a family the platform can resolve
- **WHEN** survey "survey-1" is rendered
- **THEN** the question text, description, button labels, and text input placeholder should use that family
- **AND** their font sizes, weights, and colors should be unchanged

#### Scenario: A non-CSS renderer uses the first family of a CSS list
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** survey "survey-1" has appearance field `fontFamily` set to "\"Times New Roman\", serif"
- **WHEN** survey "survey-1" is rendered
- **THEN** the platform font loader should be asked for the family "Times New Roman"
- **AND** no font named "serif" or containing a quote or comma should be requested from the platform font loader

#### Scenario: A quoted first family keeps its commas
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** survey "survey-1" has appearance field `fontFamily` set to "\"Georgia, Display\", serif"
- **WHEN** survey "survey-1" is rendered
- **THEN** the platform font loader should be asked for the family "Georgia, Display"
- **AND** no font named "Georgia" or "serif" should be requested from the platform font loader

#### Scenario: An empty first family renders the default font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** survey "survey-1" has appearance field `fontFamily` set to ", serif"
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the SDK's default font
- **AND** no font named "serif" should be requested from the platform font loader

#### Scenario: A blank font family renders the default font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `fontFamily` set to a whitespace-only string
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the SDK's default font

#### Scenario: The inherit keyword without a host-configured font renders the default font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** the host application has not configured a survey font
- **AND** survey "survey-1" has appearance field `fontFamily` set to "inherit"
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the SDK's default font
- **AND** no font named "inherit" should be requested from the platform font loader

#### Scenario: The inherit keyword renders the host-configured survey font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** the SDK supports a host-configured default survey font
- **AND** the host application has configured a default survey font
- **AND** survey "survey-1" has appearance field `fontFamily` set to "inherit"
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the host-configured font
- **AND** no font named "inherit" should be requested from the platform font loader

#### Scenario: The system-ui keyword renders the platform system font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** survey "survey-1" has appearance field `fontFamily` set to "system-ui, sans-serif"
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the platform's system UI font
- **AND** no font named "system-ui" should be requested from the platform font loader

#### Scenario: An unresolvable font family falls back without failing the survey
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `fontFamily` set to a family the platform cannot resolve
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the SDK's default font
- **AND** no error should be raised into the host application
- **AND** survey display callback should be invoked for survey "survey-1"

#### Scenario: A delegated display model carries the font family through
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK delegates survey rendering to a host UI layer
- **AND** survey "survey-1" has appearance field `fontFamily` set to "inherit"
- **WHEN** the display model for survey "survey-1" is built
- **THEN** the display model's `fontFamily` should be "inherit"
