# Paperless Finder

Shows your Paperless-ngx documents in the macOS Finder sidebar (File Provider extension, talks directly to the Paperless REST API).

Folders: Correspondents, Tags, Document types, Years (read-only) and Inbox (drop files to upload).

## Build
1. Set `DEVELOPMENT_TEAM` in `project.yml` to your Apple team ID (currently set).
2. `xcodegen generate && open PaperlessFinder.xcodeproj`, run the *PaperlessFinder* scheme.
3. Enter server URL + API token, click **Connect**. "Paperless" appears in the Finder sidebar.

## Permissions
The app checks what the token's user may do and tells you what to change in Paperless
(Settings → Users & Groups) if e.g. *Add Document* is missing. Click **Re-check permissions** afterwards – no new token needed.

## Tests
`cd PaperlessKit && swift test`
