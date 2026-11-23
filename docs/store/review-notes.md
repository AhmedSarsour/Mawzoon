# Reviewer notes (paste into App Store Connect "App Review Information" and Play "App access")

**What it is:** a restaurant ordering app. The customer app only. Kitchen, counter, kiosk and manager apps are separate builds and are **not** part of this submission.

**Payments (Apple 3.1.3(e)):** the app sells prepared food, a physical good consumed outside the app, so it uses card/Apple Pay and not in-app purchase. No digital goods or subscriptions are sold through Apple. "Meal plans" are prepaid food credits redeemed for physical meals.

**Sign in:** optional. A guest can browse and order with no account. To test the account features, use the review number:
- Phone: `{{REVIEW_PHONE}}`
- SMS code: `{{REVIEW_CODE}}`
(Supabase Auth → Phone → Test phone numbers. The code never changes and no SMS is sent. If the reviewer deletes this account, signing in again with the same number simply creates a fresh one.)

**Account deletion:** tap the account icon at the top of the home screen → scroll to the bottom → **Delete my account** → **Delete forever**. A guest with no phone sees **Delete my data**. If an order is still being prepared the app asks to wait until it's done. Web page: `https://<pages-host>/en/delete-account.html`.

**Analytics:** six anonymous events, on by default, off in Account → Help improve Mawzoon. No tracking, no ads.

**Permissions:** none requested except local notifications (only if the customer asks for "tell me when it's ready").

**Sign in with Apple (4.8):** not offered. Sign-in is by phone SMS code, which is not a third-party social login.
