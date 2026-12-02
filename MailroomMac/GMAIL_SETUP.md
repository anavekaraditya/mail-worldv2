# Connecting Gmail

You do this once, as the person who builds Mailroom. Afterwards, anyone using your build only clicks **Connect Gmail**.

It takes about 10 minutes. Google renames its menus often, so if a label differs, look for the closest match.

## Part 1: Google Cloud

1. **Create a project.** Open [console.cloud.google.com/projectcreate](https://console.cloud.google.com/projectcreate), name it `Mailroom`, and click **Create**. Check that the project picker at the top shows Mailroom before you continue.
2. **Turn on the Gmail API.** Open the [Gmail API page](https://console.cloud.google.com/apis/library/gmail.googleapis.com) and click **Enable**.
3. **Describe the app.** Open [Google Auth Platform](https://console.cloud.google.com/auth/overview) and click **Get started**.
   - App name: `Mailroom`. Support email: your address.
   - Audience: **External**.
   - Contact email: your address.
   - Agree to the user data policy, then click **Create**.
4. **Add yourself as a tester.** Go to **Audience**, then **Test users**, then **Add users**. Enter the Gmail address you want to sort, and save. While the app is in testing, only addresses on this list can sign in.
5. **Declare the permission (recommended).** Go to **Data Access**, then **Add or remove scopes**. Find `.../auth/gmail.readonly` ("View your email messages and settings"), tick it, click **Update**, then **Save**. Mailroom asks for nothing else.
6. **Create the client.** Go to **Clients**, then **Create client**.
   - Application type: **Desktop app**. Name: `Mailroom Mac`.
   - Click **Create**, then **Download JSON** in the window that appears. Google may show the secret only at this moment, so download it now.

## Part 2: Build it into Mailroom

7. Move the downloaded file into the project and give it this exact name. Replace the first path if your file landed elsewhere:

   ```bash
   mv ~/Downloads/client_secret_*.json /Users/adityaanavekar/Projects/mail-worldv2/MailroomMac/google-client.json
   ```

   Git ignores this file, so it won't be committed. Don't paste its contents into chat or share it.

8. Quit Mailroom (**⌘Q**), then rebuild:

   ```bash
   /Users/adityaanavekar/Projects/mail-worldv2/MailroomMac/package-mailroom.sh
   ```

   The output should include **Built in Google client**. If it says **No google-client.json** instead, the file is in the wrong place or has the wrong name.

9. Open Mailroom:

   ```bash
   open /Users/adityaanavekar/Projects/mail-worldv2/MailroomMac/dist/Mailroom.app
   ```

## Part 3: Sign in

10. Click **Connect Gmail** in the top bar. Your browser opens Google's sign-in.
11. Choose the address from step 4.
12. Google says it **hasn't verified this app**. Check that the name shown is your project, then click **Continue**. The warning appears because the app is your own and hasn't been through Google's review.
13. Tick the permission to view your email if it isn't already ticked, then click **Continue**.
14. When the page says you can close the tab, return to Mailroom. Your real office opens with your demo people, and unread mail starts arriving.

Older unread mail waits on your Mac until you click **Sort them** or **Give to Mara**. If Jev is connected, new mail is sent to TypeSafe as it arrives.

## Weekly sign-in

While the project is in **Testing**, Google ends the sign-in after 7 days. Mailroom then shows **Sign in again**, which repeats steps 11 to 13.

To stop that, go to **Audience** and click **Publish app**. The unverified warning stays, and Google limits unverified apps to about 100 users. This hasn't been tested with Mailroom. After publishing, sign in once more. To let people you don't know sign in, see [RELEASE.md](RELEASE.md).

## If something goes wrong

| What you see | Likely cause | Fix |
|---|---|---|
| "Access blocked" or "has not completed the Google verification process" | The address isn't a test user | Step 4 |
| `redirect_uri_mismatch` or "That is not a Google client file for a Desktop app" | The client isn't the Desktop app type | Step 6, choosing Desktop app |
| "The Gmail API is turned off" | The API isn't enabled in this project | Step 2 |
| "Mailroom needs permission to view your email" | The box in step 13 was unticked | Sign in again and tick it |
| "This office belongs to …" | You signed in with a different address | Use the first address, or disconnect and erase first |
| The browser never returns to Mailroom | The sign-in took over 5 minutes, or was cancelled | Click **Connect Gmail** again |

## Removing access

In Mailroom, open Settings with **⌘,**, then choose **Disconnect…**. This revokes access at Google. To double-check, look at [myaccount.google.com/connections](https://myaccount.google.com/connections).
