---
title: Overview
---
# Your Paperless documents, right in Finder

Paperless Finder adds your [Paperless-ngx](https://docs.paperless-ngx.com) library to the macOS Finder sidebar. Browse it like any other folder, open documents in any app, and drop files into **Inbox** to upload them.

<p><a class="button" href="https://github.com/svenwal/paperless-finder/releases/latest">Download for macOS</a></p>

macOS 13 Ventura or later · Developer ID signed and notarized · [Installation guide](install.md)

![Animation: browsing documents and dropping a PDF into Inbox](assets/demo.svg)

## What you get

| Folder | Contents |
|---|---|
| Correspondents | One folder per correspondent |
| Tags | One folder per tag; a document with several tags appears in each |
| Document types | One folder per document type |
| Years | Grouped by the document's created date |
| Inbox | Drop files here to upload them to Paperless |

- **Native.** Built on Apple's File Provider framework, so it works in Finder and in Open and Save dialogs.
- **Direct.** Your documents go only between your Mac and your Paperless server's REST API. No middleman, no sync service.
- **Safe.** Never renames, changes or deletes documents on the server. The only write is an upload.
- **Up to date.** Signed automatic updates via [Sparkle](https://sparkle-project.org); the update check fetches a feed from GitHub.
- **Private.** Server address and API token are stored in the macOS Keychain.

## Screenshots

<div class="shots">
<img src="assets/connected.png" alt="Settings window, connected, with all permissions granted">
<img src="assets/read-only-dark.png" alt="Settings window in dark mode explaining how to enable uploads">
</div>
