---
title: Install
---
# Install

## Requirements
- macOS 13 Ventura or later
- A Paperless-ngx server reachable over **HTTPS**
- An API token for a Paperless user

## Steps
1. Download `PaperlessFinder-<version>.dmg` from the [latest release](https://github.com/svenwal/paperless-finder/releases/latest).
2. Open it and drag **Paperless Finder** to **Applications**.
3. Start the app from Applications.
4. In Paperless, open **My Profile** and copy the **API Auth Token**.
5. Enter the server address and the token, then click **Connect**.

![First start](assets/setup.png){: width="420"}

**Paperless** now appears in the Finder sidebar under *Locations*.

## Permissions
The app shows what the token's user may do.

| Paperless permission | Needed for |
|---|---|
| View Document | Browsing and opening documents (required) |
| Add Document | Uploading through Inbox |
| View Tag | The Tags folder |
| View Correspondent | The Correspondents folder |
| View Document Type | The Document types folder |

Grant missing ones in Paperless under **Settings → Users & Groups**, then click **Re-check permissions**. No new token is needed.

## Update
From 1.1.0 on the app updates itself. On the second start it asks whether to check automatically; you can also choose **Paperless Finder → Check for Updates…** at any time. Updates are downloaded from GitHub and only installed if their signature is valid.

Coming from 1.0.0? Update once by hand: quit the app and drag the new version over the old one in Applications.

## Uninstall
Click **Disconnect** (removes the Finder location and the stored credentials), quit the app and move it to the Trash.
