## 1. Spec delta

- [x] 1.1 Confirm the delta modifies the existing `Minimal event mode for non-experiment flags` requirement, adding four allowlist categories and five scenarios, with every other category and scenario copied unchanged
- [x] 1.2 Confirm the cookieless category names the properties `cookieless-manager.ts` reads (`$raw_user_agent`, `$host`, `$timezone`, `$cookieless_extra`, gated on `$cookieless_mode`)
- [x] 1.3 Confirm the device and URL categories name the properties `sessions_v2.py` reads for the session-initial device columns and the entry and end URL

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict` and resolve any errors
- [x] 2.2 Apply and archive the change to sync the delta into `specs/feature-flag-called-tracker/spec.md`

## 3. Downstream follow-up (separate changes, not this one)

- [ ] 3.1 posthog-ios: keep `$geoip_disable` and `$device_type` on minimal events
- [ ] 3.2 posthog-js: keep the cookieless hash inputs in cookieless mode and the session-initial device properties
- [ ] 3.3 posthog-android: keep `$os_name`, `$os_version`, and `$device_type` on minimal events
- [ ] 3.4 posthog-react-native: keep `$os_name`, `$os_version`, and `$device_type` on minimal events
