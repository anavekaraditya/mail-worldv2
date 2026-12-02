# Mailroom

Mailroom is a Mac app that turns your Gmail inbox into a small office. You create people, and each one looks after one kind of mail: bills, travel, school, work. New mail is delivered to their desk, and a lit desk means something is waiting.

![The opening, stepping into the office](docs/brand/opening.gif)

It reads Gmail and never changes it. Your mail is kept on your Mac.

## What it does

- **Sorts mail to people you make.** Each person has a name, a look and a description of the mail they handle. Mail with no clear desk goes to the manager, and anything you move by hand stays where you put it.
- **Shows what matters.** Each desk has a short "What matters" brief. Each point links to the emails it came from. Summaries are written on your Mac, or by Claude if you add your own Anthropic key. Security mail, such as sign-in codes, is always summarised on the Mac.
- **Flags mail that needs you.** Filters for New, Needs reply and Urgent. A red lamp lights on any desk with urgent mail.
- **Hands off to Gmail to reply.** Mailroom only reads, so **Reply in Gmail** opens the email there.
- **Tells you when mail arrives.** It shows a Dock badge, a count in the menu bar, and one notification per person when new mail lands while Mailroom is in the background.
- **Works from the keyboard.** While reading, **j**/**k** move through the list and **e** marks the email done. The same actions are in the Go menu with ⌘. **⌘1–9** open a desk, and **⌘[** / **⌘]** move between people.

There is demo mail to try everything before you connect an account.

## Run it

You need macOS 14 or later and Xcode 15 or later (for Swift 5.9).

```bash
cd MailroomMac
./package-mailroom.sh
open dist/Mailroom.app
```

That builds `dist/Mailroom.app` with the icon and font inside. To read your own inbox, follow [Connecting Gmail](MailroomMac/GMAIL_SETUP.md) once. It takes about 10 minutes.

For quick changes, `swift run Mailroom` starts the app without packaging it. Notifications need the packaged app.

### Optional services

Both are off until you add your own key in **Settings**.

| Service | What it does | What it receives |
|---|---|---|
| Jev (TypeSafe) | Sorts mail more accurately than the built-in keyword match | Sender, subject and an excerpt of each email |
| Claude (Anthropic) | Writes clearer summaries than the on-device model | The emails being summarised, except security mail |

[docs/privacy.md](docs/privacy.md) sets out exactly what leaves the Mac.

## Check a change

Run these from `MailroomMac/`.

| Command | What it checks |
|---|---|
| `swift test` | Sorting rules, Gmail parsing, storage, Jev and summaries |
| `"$(swift build --show-bin-path)/Mailroom" --selftest` | Drives the real window: opening, desks, reader, settings. Ends with `ALL PASSED`. |
| `./snapshot.sh check` | Renders every screen offscreen and compares it with the references in `Snapshots/` |
| `./snapshot.sh update` | Replaces the references after an intended visual change |
| `./snapshot.sh <folder>` | Renders every screen into a folder to look at, plus `opening.gif` |

## Repository

```
MailroomMac/
  Sources/MailroomCore/   Gmail, sorting, storage and summaries. No UI.
  Sources/Mailroom/       The app: office scene, drawer, reader, settings
  Tests/                  Unit tests for MailroomCore
  Snapshots/              Reference renders for ./snapshot.sh check
  package-mailroom.sh     Builds dist/Mailroom.app
  release.sh              Signed, notarised release build
docs/
  decisions/              Why the app works the way it does
  privacy.md              Privacy policy, ready to publish
  brand/                  Icon and opening
archive/                  Earlier versions, kept for reference and not built
```

## Further reading

- [Connecting Gmail](MailroomMac/GMAIL_SETUP.md): set up the Google client.
- [Releasing](MailroomMac/RELEASE.md): Google verification, Apple notarization and the release checklist.
- [Design decisions](docs/decisions/README.md): including why Gmail stays read-only.
