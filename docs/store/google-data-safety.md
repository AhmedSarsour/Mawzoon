# Google Play: Data safety form answers

Same data as `apple-privacy-labels.md`, in Google's words. Policy URL and deletion URL come from the Pages site (see `listing.md`).

**Does your app collect or share any of the required user data types?** Yes collect. **Share:** No. Google does not count a hosting provider or processor that works only for us as "sharing".
**Is all user data encrypted in transit?** Yes (HTTPS/TLS only).
**Do you provide a way for users to request that their data is deleted?** Yes.
- In app: Account → Delete my account.
- Web: `https://<pages-host>/en/delete-account.html` (email path; the manager erase tool serves it).

| Google category → type | Collected | Shared | Optional? | Purpose |
|---|---|---|---|---|
| Personal info → Name | Yes | No | Yes | App functionality |
| Personal info → Phone number | Yes | No | Yes (needed for delivery and rewards) | App functionality, account management |
| Personal info → Address | Yes | No | Yes (delivery only) | App functionality |
| Financial info → Purchase history | Yes | No | No | App functionality |
| App activity → In-app actions | Yes (6 fixed events) | No | **Yes**, the user can turn it off | Analytics |
| Device or other IDs → User ID | Yes | No | No | App functionality, account management |

Not collected: location, contacts, photos/videos, audio, files, calendar, health, web browsing, app performance/crash logs, advertising ID, payment card numbers.

Security practices: encrypted in transit = yes; users can request deletion = yes; "independent security review" = no.
Ads: the app contains no ads.
Target audience: 13+ (not designed for children). Anyone can still order; the policy says so.
