# Releasing Mailroom

Two things stand between Mailroom and other people's Macs:

1. **Apple:** the app must be signed with a Developer ID and notarized, or macOS blocks it.
2. **Google:** Gmail's read permission is a *restricted* scope. Who can sign in depends on which path below you choose.

Steps marked **You** need your own accounts and can't be automated. `release.sh` does the rest.

## 1. Choose a Google path

| Path | Who can sign in | Google review | Warning at sign-in |
|---|---|---|---|
| **A. Just you, or under 100 people you know personally** | Up to 100 accounts | None | Yes, "Google hasn't verified this app". People click **Advanced**, then **Go to Mailroom**. |
| **B. Anyone** | Unlimited | Restricted-scope verification, possibly a paid security assessment (CASA) | No |

Start with **A**. Move to **B** only when people you don't know want it.

### Path A: stop the weekly sign-in (do this now)

While the Google project is in **Testing**, Google ends every Gmail sign-in after 7 days. To fix it:

1. **You:** open [Google Auth Platform → Audience](https://console.cloud.google.com/auth/audience) for the Mailroom project.
2. **You:** under Publishing status, click **Publish app**, then confirm. Don't submit for verification.
3. Sign in to Mailroom again once. After that, the sign-in lasts until you disconnect, or until it goes unused for 6 months.

Google allows this unverified for apps used by fewer than 100 people who all know you personally. Everyone sees the warning screen above.

### Path B: verification for anyone

**You** submit in Google Auth Platform → **Verification Center**. Google asks for the following.

- **A homepage and a privacy policy on a domain you own**, verified in [Search Console](https://search.google.com/search-console). The policy is ready in [docs/privacy.md](../docs/privacy.md). Fill in the date and contact email, then publish it, for example with GitHub Pages on your domain.
- **App name and logo** matching the app. The logo is `AppIcon-v3.png`.
- **Scope justification.** You can paste this:

  > Mailroom is a Mac app that sorts a person's Gmail inbox to people they create, each responsible for one kind of mail, and shows which of those people have new mail. It needs gmail.readonly to read each email's sender, subject, date and text so it can sort and summarize it. It never changes Gmail, so no write scope is requested. Email data is stored only on the user's Mac. It is sent to a third-party sorting or summarizing service only if the user turns that feature on with their own key, and only to provide that feature.

- **A demo video** (unlisted YouTube). Show, in this order:
  1. The app's name in the Google consent screen, with the address bar showing the OAuth client ID.
  2. Granting access.
  3. New mail arriving and being sorted to a person's desk, then opening the desk to read it.
  4. Settings, showing what leaves the Mac and how to disconnect and erase.
- **Security assessment (CASA).** Google requires one when restricted data is stored on or sent through servers. Mailroom has no server of its own. Google says local apps that only send data off the device when the user sets it up *may* be exempt. Sorting with Jev and summaries by Claude are both features the user turns on with their own key, so say this plainly in the submission. If Google still asks for an assessment, a self-serve CASA Tier 2 lab typically costs several hundred dollars a year.

Google's review usually takes several weeks.

## 2. Apple: Developer ID and notarization (one time)

1. **You:** join the [Apple Developer Program](https://developer.apple.com/programs/) (paid, yearly). Your current certificate is *Apple Development*, which only runs on your own Mac.
2. **You:** create a **Developer ID Application** certificate at [Certificates](https://developer.apple.com/account/resources/certificates) and install it in Keychain.
3. **You:** create an [app-specific password](https://account.apple.com) for notarization, then save it for the script:

   ```bash
   xcrun notarytool store-credentials mailroom-notary --apple-id YOUR_APPLE_ID --team-id YOUR_TEAM_ID
   ```

## 3. Build a release

```bash
cd /Users/adityaanavekar/Projects/mail-worldv2/MailroomMac && VERSION=0.3.0 BUILD=3 ./release.sh
```

`BUILD` must go up with every release. The script:

- stops early if the certificate, notary profile or `google-client.json` is missing
- builds with your Google client inside, signs with the hardened runtime, and makes `dist/Mailroom-VERSION.dmg`
- sends it to Apple, waits for approval, attaches the ticket, and checks that Gatekeeper accepts it

`google-client.json` ends up inside the app. Google treats a desktop app's client secret as not secret, so that's expected. Keep the file out of git anyway.

## Before every release

- [ ] `swift test` passes
- [ ] `"$(swift build --show-bin-path)/Mailroom" --selftest` ends with ALL PASSED
- [ ] The privacy policy still matches what leaves the Mac. If a release sends more data anywhere, update the policy and tell users in the app first.
