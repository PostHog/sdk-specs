## 1. Spec delta

- [x] 1.1 Add the timeout-bounds-every-delivery-mode rule to **Canonical flush behavior**
- [x] 1.2 Refresh the Ruby "Surface variants" bullet, dropping the sync-mode carve-out

## 2. Validation

- [x] 2.1 Check the behavior against posthog-ruby `lib/posthog/client.rb` on `main` (`flush`,
  `shutdown`, `synchronized_within?`)
- [x] 2.2 Confirm `shutdown`'s spec text needs no change
- [x] 2.3 Archive the change and sync the delta into `openspec/specs/flush/spec.md`
