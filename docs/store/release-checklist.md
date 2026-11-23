# Release checklist (owner steps)

Run `tool/check_store_ready.sh` first. It must show no failures. Placeholder warnings must be zero by the end.

## Accounts and legal
1. Request a D-U-N-S number for the business (free, up to 30 days). Both organization accounts need it.
2. Open Apple Developer Program (organization, $99/yr) and Google Play Console (organization, $25 once).
3. Fill the `{{…}}` placeholders in `site/` (`LEGAL_ENTITY`, `BUSINESS_ID`, `ADDRESS`, `CONTACT_EMAIL`, `HOURS`, `EFFECTIVE_DATE`, `SERVER_REGION`, `SMS_PROVIDER`, `JURISDICTION_CITY`).
4. Send the privacy policy and terms (every `{{LAWYER: …}}` mark) to the lawyer. Replace each mark with the answer.
5. Decide the Supabase region (Seoul today, Frankfurt is closer). Move before launch if you move at all. Then fill `SERVER_REGION`.

## Hosting the pages
6. Decide: public repo, or a separate public pages repo. Free GitHub Pages needs a public repo.
7. Repo Settings → Pages → Source: **GitHub Actions**. Push to `main`; the `Pages` workflow publishes `site/`.
8. Open the three privacy URLs, support and delete-account in a browser. Put the base URL into `lib/core/config/legal_links.dart` if it differs, and into `listing.md`.

## Backend
9. Deploy migrations 12 to 16 in order to the dev project (only 11 is there today).
10. Do one real `delete_my_account` on a throwaway test account and confirm the user is gone (plan note N4: untested on hosted).
11. Supabase Auth → Phone → add a test number with a fixed code. Put both in `review-notes.md`.

## Android
12. Create the upload keystore: `keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`. Store it outside git and in a password manager.
13. Write `android/key.properties` (`storePassword`, `keyPassword`, `keyAlias`, `storeFile`). It is git-ignored.
14. `flutter build appbundle --release` (customer app, `lib/main.dart`). Check the log does not say "debug signing".

## iOS
15. In Xcode, set the Team on the Runner target. Bundle ID is `com.mawzoon.app`.
16. `flutter build ipa --release`. Upload with Transporter or Xcode.

## Store forms
17. App Store Connect → App Privacy: copy from `apple-privacy-labels.md`.
18. Play Console → Data safety: copy from `google-data-safety.md`. Add the deletion URL.
19. Paste the text from `listing.md` and `review-notes.md`. Add screenshots (real food photos, not placeholders).
20. Submit for review.
