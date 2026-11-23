# Apple: App Privacy answers (App Store Connect → App Privacy)

Source of truth: the data map in `docs/plans/module-16-store-readiness-privacy.md`. Keep this file, `ios/Runner/PrivacyInfo.xcprivacy` and `google-data-safety.md` in sync.

**"Do you or your third-party partners collect data from this app?"** → Yes.
**Tracking** (used to follow people across other companies' apps/sites) → **No**, for every type below. `NSPrivacyTracking = false`, no tracking domains.

| Apple data type | Collected | Purpose | Linked to the person | Tracking |
|---|---|---|---|---|
| Contact Info → Name | Yes (optional, order name) | App Functionality | Yes | No |
| Contact Info → Phone Number | Yes | App Functionality | Yes | No |
| Contact Info → Physical Address | Yes (delivery only) | App Functionality | Yes | No |
| Purchases → Purchase History | Yes (orders, plans) | App Functionality | Yes | No |
| Identifiers → User ID | Yes (account id) | App Functionality | Yes | No |
| Usage Data → Product Interaction | Yes (6 fixed events) | Analytics | **No** (anonymous id, not tied to name or phone) | No |

Not collected: location, contacts, photos, health, browsing history, search history, diagnostics, advertising data, payment card numbers (the payment provider handles those; the app never sees them).

Notes for the person filling the form:
- "Usage Data" can be switched off by the user (Account → Help improve Mawzoon). Apple still wants it declared.
- Payment: when Cardcom goes live, re-check "Financial Info → Payment Info". The app itself never receives card numbers, so it stays "not collected" unless the payment SDK is embedded in the app.
- Account deletion is in the app: Account → Delete my account (guideline 5.1.1(v)).
