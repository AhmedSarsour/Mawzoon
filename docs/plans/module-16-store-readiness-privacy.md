# Module 16 — Store readiness: privacy, terms, account deletion, Apple + Google

Status: CODE DONE, waiting on owner steps. Opus shipped D1, T2, T5, P1–P3 (2026-11-22). Sonnet shipped everything else (2026-11-23). What is left is under "Ahmed must do".

## Shipped by Opus (2026-11-22)

**D1: server deletion**, `supabase/migrations/20261122120000_module16_delete_account.sql`
- `public.delete_my_account() → {"ok": true}`, for any signed-in user including anonymous ones. Errors (raised, `P0001`, the message is the code): `not_signed_in`, `staff_account`, `active_order` (any order not COMPLETED/CANCELLED), `refund_pending` (a payment with `needs_refund`).
- `public.erase_customer(p_phone text, p_confirm boolean default false)`, manager only. Without `p_confirm` it returns `{"preview": true, "phone_tail", "orders", "last_order_number", "last_order_at"}` and erases nothing. With `true` it erases. Errors: `manager_only`, `not_found`, plus the ones above. Logs `audit_log` (area `staff`, action `erase_customer`, target = last digits only).
- Both call `private.erase_account(uid)`, the only copy of the logic. Orders, plan_sales, subscriptions and credit_lots get `customer_id = null`, and orders get `erased_at` plus a fresh `idempotency_key`. Name, phone, address and note are wiped, and `payments.raw` is wiped. The loyalty card and its events are deleted. All of the user's coupons (rewards, welcome, referral code) are **kept as dead rows**: `active = false`, `owner_phone = hash`. Redemptions get the hash instead of the phone. The auth user is deleted, which cascades to profile and app_events.
- The hash is `private.phone_mark()`: an **HMAC** with a random key in `private.mark_key`, not a plain sha256. Brute force was proven possible by any staff login. **Never rotate the key.** `private.erased_phones` blocks a rejoining phone from the welcome deal, the sign-up stamp and first-order coupons, and per-phone coupon limits and the referral monthly cap keep counting.
- Cron `mawzoon-trim-erased` runs `private.trim_erased_phones()` daily and removes hashes older than 7 years from all 3 places.
- Changed from the plan:
  - Delivery check constraints now exempt `erased_at is not null`. Otherwise wiping a delivery address fails.
  - Coupons are kept dead instead of deleted. Deleting reset the referral cap.
  - Added `erase_customer` for the email path. Nothing else could serve Google's web-deletion requirement.
  - The plan's "pgcrypto digest" became an `extensions.hmac` call.
- Re-defined to cope with a null `customer_id`, each copied exactly with one change:
  - `cancel_order`: `is distinct from`
  - `refund_plan_sale`: new error `customer_erased`
  - `reward_referral`: the cap counts the hash
  - `office_metrics` and `office_customers`: skip erased orders
  - `coupon_refusal`, `claim_member_perks`, `ensure_card`: the erased phone, plus a profile `for key share` lock so a racing claim can't re-create a plain-phone card

**T2 + race tests**: `supabase/tests/module16_delete_account.sql` (about 50 assertions) and `supabase/tests/module16_concurrency.sh` (4 two-connection races: order vs delete, delete vs order, double delete, claim vs delete).
- **Proof of failure:** 18 bugs were put back one at a time: no anonymize, welcome farm, per-phone limit, sign-up bonus, active-order check, office blank row, manager guard, plain sha256, refund guard (both copies), `<>` in cancel, idempotency replay, referral cap, old-phone plaintext, former-staff history, metrics extra person, preview step, card race guard, 7-year trim. **Every one made a test fail.** All restored, all green.
- All 12 SQL suites + the module 14/14b/15/16 race scripts pass on a local DB (16/16). `flutter analyze`: 0 errors. `flutter test`: 1342 passed.

**T5: rls-auditor** ran against D1. 10 findings: 2 medium (staff could reverse the plain hash; refund of an erased member paid in full), 3 low-medium, 5 low/info. All fixed above, and each fix has a failing-then-passing test.

**P1–P3: legal pages**: `site/{en,ar,he}/{privacy,terms,delete-account}.html` + `site/assets/legal.css` (system fonts, no external loads, no cookies; the policy says so). Unfilled values are `<span class="ph">{{NAME}}</span>`: `EFFECTIVE_DATE, LEGAL_ENTITY, BUSINESS_ID, ADDRESS, CONTACT_EMAIL, SERVER_REGION, SMS_PROVIDER, JURISDICTION_CITY` and `{{LAWYER: …}}` notes. Terms facts were checked against the code: card orders have 15 minutes and counter orders 45 minutes to be paid; a guest can cancel only while `AWAITING_PAYMENT`; a monthly plan can pause once for 30 days; stamps come only from paid plates.

**How to run the DB tests (no shared dev DB is touched):**
1. `cd <scratch> && supabase init && supabase start -x gotrue,realtime,storage-api,imgproxy,kong,mailpit,postgrest,postgres-meta,studio,edge-runtime,logflare,vector,supavisor` with the repo's migrations copied into `supabase/migrations/` and the ports moved off the defaults (another local project uses 543xx/553xx; 563xx worked).
2. `psql $DB -1 -f supabase/seed/module11_catalogue.sql`. Without it, every order test fails with "query returned no rows".
3. `psql $DB -X -q -v ON_ERROR_STOP=1 -f supabase/tests/<file>.sql` and `DB_URL=$DB bash supabase/tests/module16_concurrency.sh`. It requires `DB_URL` and never defaults to the shared project.

## Shipped by Sonnet (2026-11-23)

Nothing is committed yet. `ios/` and `android/` were git-ignored (generated and patched by `tool/patch_platforms.dart`), which contradicted this plan's "edit the pbxproj". Ahmed chose to track them, so `.gitignore` no longer lists them (web/macos/linux/windows stay ignored).

- **P4/P5**: `site/{en,ar,he}/support.html`, `site/index.html`, `.github/workflows/pages.yml` (publishes `site/` on push to main).
- **S1–S5**: `docs/store/{apple-privacy-labels,google-data-safety,review-notes,listing,release-checklist}.md`.
- **I1–I3**: `ios/Runner/PrivacyInfo.xcprivacy` in the Runner Resources phase; bundle ID `com.mawzoon.app` (Runner) / `.RunnerTests`; `ITSAppUsesNonExemptEncryption=false`; display name kept `Mawzoon`.
- **A1–A3**: `com.mawzoon.app`, `MainActivity.kt` moved, label `Mawzoon`; release signs with `android/key.properties` (debug fallback when absent); `targetSdk` already resolves to 36 (read `FlutterExtension.kt`), no change.
- **U1**: `lib/core/config/legal_links.dart` (host, `privacy/terms/support/deleteAccount(lang)`, `contactEmail`, `contactLine`), `lib/services/open_url.dart`, `url_launcher` pinned **6.3.3** (it was already resolved through `share_plus`).
- **U2**: `PrivacyNotice` under the verify-sheet phone field and in the checkout bar (delivery mode only; pickup collects nothing).
- **U3**: `AnalyticsConsent` (key `mawzoon.analytics_enabled.v1`), switch in the account sheet, welcome-screen line. Checked at add time **and** at flush time, and again inside the sink before and after `ensureSession`.
- **D2/D3**: `SupabaseAccountDeleter` signs out locally only on `{"ok": true}` (or `not_signed_in`), then wipes the device-held delivery phone and signs in as a fresh guest. Confirm sheet with losses, prepaid-plates notice with the refund contact line, and the 4 refusal messages. `OffersController.reset()` and the past-orders list are cleared after success.
- **M1**: manager "Erase a customer" sheet (`erase_customer_sheet.dart`), reached from the customers screen chip; ownership checkbox gates the red button.
- **T1, T3, T4**: `test/core/legal_links_test.dart`, `test/features/account/analytics_switch_test.dart` (also greps `main_kiosk.dart` / `main_counter.dart` for the account scope), `tool/check_store_ready.sh`. Also new: `account_deletion_test.dart`, `privacy_notice_test.dart`, `erase_customer_test.dart`.
- **Dev preview**: `lib/dev/offers_preview.dart` has steps `m16-account`, `m16-delete`, `m16-checkout`, `m16-erase` (fake deleter and eraser, nothing is really deleted).

**Proofs**
- `flutter analyze`: 0 errors (infos/warnings left are in files this module did not create, plus `require_trailing_commas` infos in new test files).
- Full `flutter test`: 1386 passed, 0 failed.
- Arabic RTL simulator screenshots (iPhone 17 Pro Max, dark): `docs/store/screens/m16-{account,delete,checkout,erase}.png`. The checkout one needed `LaunchSwitches.delivery` flipped on temporarily (reverted): **delivery is off at launch, so the checkout notice does not show in the shipped app until delivery is switched on** (pickup collects no personal data).
- T4 fails when each of these is broken (then restored): Resources-phase entry removed, a `com.example` ID added, malformed manifest (`</dict>`→`</dic>`), a site page deleted.
- T3 non-vacuous: with the `allowed` checks removed from `BufferedEventLog` and the sink, 4 tests fail; restored, 9 pass.
- T1 non-vacuous: host changed to `http://` fails the https/host test; privacy link pointed at the terms URL fails the account-sheet tests; restored, all pass.
- iOS: the built simulator `.app` contains `PrivacyInfo.xcprivacy`, bundle ID `com.mawzoon.app`.
- Android: release APK reports package `com.mawzoon.app`, targetSdk 36, label `Mawzoon`; with a throwaway keystore + `key.properties` apksigner showed that key, without them it is debug-signed. The throwaway files were deleted.
- Checkout golden `checkout_light_remembered.png` was regenerated on purpose (the notice makes the pinned bar taller).

**Left as is, on purpose**
- `macos/ linux/ windows/` still say `com.example` (not shipped). T4 checks only `ios/` and `android/`.
- `LegalLinks.contactEmail` is empty (no email was given). While empty the app shows the support-page URL as the contact line, and T4 warns.
- `supabase_offers.dart` does not map RPC error codes (any error becomes null), so there was no pattern to reuse. The delete and erase code mappers live in `account_deletion.dart` and `customer_erasure.dart`.

Decisions taken (Ahmed, 2026-11-22):
- Legal pages hosted on **GitHub Pages** from `site/` in this repo.
- **Customer app only** goes public. Kitchen / counter / kiosk / manager stay off the stores.
- Legal pages in **Arabic + Hebrew + English**.
- Account deletion **anonymizes orders** (amounts/VAT kept 7 years for tax), deletes everything else.
- App ID **`com.mawzoon.app`** on both platforms.
- Usage analytics: **on by default + "Help improve Mawzoon" switch** in the account sheet, disclosed in the policy and on first launch.
- Publish as an **organization** on both stores (D-U-N-S needed; skips Play's 12-testers/14-days rule).

## What the store rules require (checked online 2026-11-17)

| Rule | Source | Where this plan meets it |
|---|---|---|
| Privacy policy link in store metadata **and inside the app**; must list data, uses, third parties, retention, how to delete | Apple 5.1.1(i) | P1, U1 |
| Consent for usage data even if anonymous, and an easy way to withdraw it | Apple 5.1.1(ii) | U3 |
| If you can create an account, you must be able to delete it **in the app** | Apple 5.1.1(v) | D1, D2 |
| Demo login for review if the app has login | Apple 2.1(a) | S3 (Supabase test phone + fixed OTP) |
| Food is a physical good → card/Apple Pay, **not** in-app purchase | Apple 3.1.3(e) | No change. Note it in review notes. |
| Phone OTP is not "social login" → Sign in with Apple **not** required | Apple 4.8 | No change |
| Privacy manifest with reasons for required-reason APIs (UserDefaults → `CA92.1`) | Apple privacy manifest | I1 |
| Build with Xcode 26 / iOS 26 SDK (since 2026-04-28), min target iOS 13 | Apple upcoming requirements | Already OK: Xcode 26.2, target 13.0 |
| In-app deletion path **plus a web page** that lets people request deletion without the app | Google account-deletion policy | D2, P3 |
| Data safety form + data deletion questions + deletion URL | Google Play Console | S2 |
| New apps must target API 36 (since 2026-08-31) | Google target API policy | A3 (verify) |
| Release must not be debug-signed | Google Play | A2 |
| Israel PPL **section 11 notice** (Amendment 13, in force 2025-08-14): at each collection point say: is it required, why, who controls it + contact, who receives it, right to access/correct | Israeli Privacy Protection Law | P1, U2 |

## Data map (the policy and both store forms come from this table, keep it in sync)

| Data | Where | Why | Linked to person | Shared with | Kept |
|---|---|---|---|---|---|
| Name, phone, delivery address | `orders.customer_*`, `profiles` | Make and deliver the order | Yes | Supabase (host) | Order: 7 years, but anonymized on deletion |
| Verified phone | `auth.users.phone` | Sign-in, rewards, one welcome deal per phone | Yes | Supabase, SMS provider (OTP) | Until deletion |
| Order history, amounts, VAT | `orders`, `order_items` | Service, receipts, tax law | Yes, until anonymized | Supabase | 7 years (tax) |
| Loyalty stamps, coupons, referral codes | `loyalty_*`, `coupons`, `coupon_redemptions` | Rewards | Yes (phone) | Supabase | Card deleted on account deletion; coupons kept dead under the HMAC hash, which is trimmed after 7 years |
| Meal-plan purchases / credits | `subscriptions`, `plan_sales`, `credit_*` | Prepaid meals | Yes | Supabase | Sales rows: 7 years (tax), anonymized |
| Usage events (6 fixed names) | `app_events` | Improve the app | Anonymous ID | Supabase | 90 days (cron) |
| Meal reflections | Device only (`shared_preferences`) | Mindful-satiety feature | Never leaves phone | None | Until app removed |
| Device motion | Device only (`sensors_plus`) | Plate parallax | Not stored | None | Not stored |
| Payment card | Payment provider (Cardcom, later) | Payment | Provider only, app never sees card number | Payment provider | Provider's policy |

No ads, no tracking across apps (`NSPrivacyTracking = false`), no third-party analytics SDKs. Fonts are bundled (`mawzoon_fonts.dart`), so no runtime call to Google Fonts.

## Items

## Items

All items are shipped, see the two "Shipped by" sections at the top. Only the spec of the pieces that still matter is kept here.

- **Pages**: `site/{ar,he,en}/{privacy,terms,delete-account,support}.html` + `site/index.html` + `site/assets/legal.css`. Rules: no external fonts or scripts, no cookies (the policy promises it). Unfilled values are `{{…}}` spans, filled by Ahmed.
- **App surfaces**: account sheet footer (Privacy · Terms, analytics switch, quiet "Delete my account"/"Delete my data"), verify-sheet and checkout notices, welcome-screen analytics line. All of it is gated on `AccountScope`, which only `lib/main.dart` builds.
- **Store forms**: `docs/store/`. The privacy manifest's collected types must match `apple-privacy-labels.md` exactly.
- **Check**: `tool/check_store_ready.sh` (exit 1 on any FAIL; placeholders only warn until launch).

## Edge cases

1. Anonymous guest (never verified a phone) deletes → only events + anon profile + any guest orders anonymized; new anon session after.
2. User with an order in progress → `active_order`; sheet says "Wait until your order is done" and keeps the button disabled.
3. User with unused meal-plan credits → shown with count (Arabic counted noun: `arabicCounted`), refund contact line, still allowed.
4. User with unused rewards/coupons → listed as lost.
5. Staff phone used on the customer app → `staff_account` → "Ask the owner to remove staff accounts".
6. Network fails mid-delete → transaction is all-or-nothing (atomic): nothing deleted; show retry. Never sign out locally unless the server says ok.
7. Double tap on "Delete forever" → button disables on first tap; RPC is safe to call twice (2nd call: not signed in → treat as done).
8. Deleted user re-installs and verifies the same phone → fresh account, 0 stamps, welcome deal **not** offered (hash), referral of self blocked as before.
9. Deleted user was a referrer → friends' existing coupons stay valid (they're the friends' data); `referrer_id` set null.
10. Coupon redemptions keyed on phone → replace phone with hash so per-phone limits still hold.
11. Audit log (`audit_log`) → already excludes phone/name per Module 15. Verify, no change expected.
12. Analytics switch off → no events queued and later flushed; the switch is checked at send time, not only at enqueue.
13. Language: app in Arabic → Arabic pages; English → English; Hebrew only via the site's language picker.
14. Pages host down / no browser → `launchUrl` returns false → small toast with the plain URL.
15. RTL: "Privacy · Terms" row and confirm sheet mirror correctly; phone numbers stay LTR (existing `Directionality.ltr` pattern).
16. Digits: English digits everywhere (e.g. "7 سنوات", "3 وجبات").
17. Kiosk/counter entrypoints share code: the delete flow and switch must not appear in `main_kiosk.dart` / `main_counter.dart` (no personal account there). Gate it on the customer entrypoint.
18. Reviewer uses the test phone and deletes it → test number must still work afterwards (Supabase test numbers recreate the user). Mention in S3.
19. Placeholders left in the live site → T4 flags them.

## Execution notes (for the implementing model)

- **N1 Don't touch the D1 migration** without re-running T2, the race script and the mutation list in "Shipped by Opus". Any new SQL that compares `customer_id` must be null-safe (`is distinct from`, or skip `erased_at is not null`). Orders can now have no customer.
- **N4** Deleting from `auth.users` in a SECURITY DEFINER function owned by `postgres` worked on the local Supabase image (v2.116 CLI). **It has not been tried on the hosted project yet.** The first deploy must run one real delete on a throwaway test account and confirm it worked.
- **N5** Event sink: `lib/services/supabase_event_sink.dart` sends to `app_events`. Put the switch check in the sink (or a wrapper sink) so the domain `event_log.dart` stays pure.
- **N6** Account sheet: `lib/features/account/presentation/account_sheet.dart`. Reuse `MawzoonText`, `TactileFeedbackWell`, `context.colors/space/type`, the `t(ar, en)` helper, and `arabicCounted`. Don't run `dart format` on existing lib files (memory: format only new files).
- **N10** Legal copy: Arabic counted nouns must agree. English digits only. Hebrew and Arabic pages need `dir="rtl"` and `lang`. Every page footer: "Last updated" + link to the other languages. Mark anything legal-judgement with `{{LAWYER: ...}}` rather than guessing.

## Build order (suggested separate commits, each green)

1. D1 + T2 + T5, P1–P3 (Opus).
2. P4–P5 + S1–S5 (docs/site only).
3. I1–I3, A1–A3 + T4 (include the `.gitignore` change and the now-tracked `ios/`, `android/`).
4. U1–U3, D2–D3, M1 + T1, T3.

## Acceptance

Done when: `flutter analyze` 0 errors; full test suite green via quiet wrapper; T2 passes and was shown failing with the anonymize step removed; T4 passes except placeholder warnings; the built iOS `.app` contains the privacy manifest; `com.example` appears nowhere in `ios/` or `android/`; `site/` pages render in all 3 languages on the Pages URL; the delete flow works end-to-end against the dev Supabase project.

Still open (need Ahmed or the hosted project): the Pages URL check, the end-to-end delete on the dev project (N4), and the real-device look at the delete flow.

## Ahmed must do (no code can do these)

1. Request a **D-U-N-S number** for the business (free, up to 30 days). Both store organization accounts need it.
1a. **Supabase region:** the project is in Seoul (`ap-northeast-2`). That's slow from Israel, and the policy must disclose a transfer abroad. Decide with the lawyer whether to move to Frankfurt (`eu-central-1`) before launch (a new project + data move; easy now, hard after launch). Then fill `{{SERVER_REGION}}`.
1b. Deploy migrations 12 → 16 in order to the dev project (only 11 is there today), then do one real `delete_my_account` on a throwaway account (N4).
2. Open **Apple Developer Program** (organization, $99/yr) and **Google Play Console** (organization, $25 once).
3. Fill in `{{LEGAL_ENTITY}}`, `{{BUSINESS_ID}}` (ח.פ / עוסק), `{{ADDRESS}}`, `{{CONTACT_EMAIL}}` in `site/`.
4. Send the privacy policy + terms (all `{{LAWYER}}` marks) to the lawyer already reviewing Amendment 13.
5. In GitHub repo settings → Pages → source "GitHub Actions". The repo or a separate public pages repo must be **public** for free Pages. Decide which.
6. Create an upload keystore (`keytool`), store it outside git + in a password manager, write `android/key.properties`.
7. In Supabase Auth → Phone: add a test phone number with a fixed OTP for reviewers.
7a. Give me the support email: set `LegalLinks.contactEmail` in `lib/core/config/legal_links.dart` (empty today) and `{{CONTACT_EMAIL}}` in `site/`.
7b. If the Pages URL is not `https://ahmedsarsour.github.io/Mawzoon`, change `LegalLinks.host` (one line).
8. Fill App Store Connect App Privacy + Play Data safety from `docs/store/` S1/S2.

## Later
- Purge orders older than 7 years (the policy says "at least 7 years" until this exists).
- Move `private.mark_key` into Supabase Vault (today it's a no-grant private table; database backups hold both the key and the hashes).
- Hebrew app UI (then link `/he/` pages from the app).
- Marketing SMS opt-in (separate consent, Communications Law 30A). Already noted in Module 15.
- Push notifications (would add a data row + a permission string).
- Cardcom: add the payment provider to the policy's processor list when it goes live.
