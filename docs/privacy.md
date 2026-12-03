# Mailroom privacy policy

Last updated: [DATE OF PUBLISHING]

Mailroom is a Mac app that reads your Gmail and sorts it to people you create in an office on your screen. This policy explains what Mailroom reads, where it is kept, what leaves your Mac, and how to remove it.

Contact: [CONTACT EMAIL]

## What Mailroom reads from Google

Mailroom asks Google for one permission: **read your email messages and settings** (`gmail.readonly`). It cannot send, change, label or delete anything in Gmail.

For each email, Mailroom reads the sender, recipients, subject, date, Gmail's short preview, whether it has an unsubscribe link, and the text of the message. It does not download attachments.

## Where it is kept

Everything Mailroom reads is kept **on your Mac only**:

- Email details and up to 4,000 characters of each email's text are saved in a database in your user folder (`~/Library/Application Support/Mailroom`). Only your user account can open that folder.
- Your Google sign-in is saved in the macOS Keychain.
- The people you create, where each email was sorted, and any summaries are saved in the same database.

There is no Mailroom server. The developer of Mailroom never receives your email, your sign-in or anything about how you use the app.

## What leaves your Mac

Nothing leaves your Mac unless you turn on one of these features with your own key:

| Feature | Sent to | What is sent | When |
|---|---|---|---|
| Sorting with Jev | TypeSafe (api.typesafe.ai) | Sender, recipients, subject, date sent, whether there is an unsubscribe link, and up to 2,000 characters of text, for each email. Also the name and description of each desk you created, so Jev knows where mail can go. | When new mail arrives. Mail that was already in your inbox is sent only after you agree. |
| Summaries by Claude | Anthropic (api.anthropic.com), using Claude Haiku | Sender, subject, date and up to 4,000 characters of text, for each email at a desk you open. Briefs send each email's sender, subject, date and one-line summary, plus the desk's description, not whole emails. | When you open a desk |

Summaries made **on this Mac** use Apple's on-device model and send nothing.

**Security mail is never sent**, even with these features on. Emails that look like a sign-in code, sign-in link or password reset stay on your Mac: they wait with the manager instead of being sorted, and they are not summarized by Claude. A brief only says that one is there.

These requests go straight from your Mac to the service, under your own account with that service, and are covered by its terms:

- TypeSafe: https://docs.typesafe.ai/legal
- Anthropic: https://www.anthropic.com/legal/commercial-terms

You can turn either feature off in Settings at any time. Mail already sorted or summarized stays on your Mac.

## Google API Services User Data Policy

Mailroom's use and transfer of information received from Google APIs adheres to the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the Limited Use requirements. In particular:

- Gmail data is used only to show, sort and summarize your mail inside Mailroom.
- It is sent to TypeSafe or Anthropic only when you turn on a feature that needs it, and only to provide that feature to you.
- It is never sold, never used for advertising, and never used to train general AI models by Mailroom.
- No person reads your email, except you.

## Removing your data

- **Disconnect and erase:** in Mailroom, open Settings, click **Disconnect…** under Gmail, then **Erase mail from this Mac**. Mailroom tells Google to cancel its access, deletes the sign-in from Keychain, and deletes the stored mail.
- **Remove everything:** quit Mailroom and delete `~/Library/Application Support/Mailroom`.
- **Cancel access from Google:** visit https://myaccount.google.com/connections and remove Mailroom.

Data you sent to TypeSafe or Anthropic is handled under their policies, linked above.

## Children

Mailroom is not meant for children under 13.

## Changes

If this policy changes, the new version is posted here with a new date. A change that sends more of your data anywhere will be shown in the app before it takes effect.
