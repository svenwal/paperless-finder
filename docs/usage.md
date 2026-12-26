---
title: Usage
---
# Usage

![Browsing and uploading](assets/demo.svg)

## Browsing
Documents are named `<created date> <title> (#<id>).<extension>`, for example `2026-01-14 Annual statement (#112).pdf`. A file is downloaded when you open it, and you get the **original** file, not Paperless' archived version.

## Uploading
Drag or save a file into **Inbox**. Paperless then processes it like any other new document. The entry in Inbox is only a placeholder and disappears on a later refresh; the document shows up in the other folders once Paperless has consumed it.

Paperless accepts PDFs, images and plain text. Office files need Tika and Gotenberg on the server. Folders can't be created in Inbox.

## Read-only everywhere else
Renaming, moving, editing and deleting documents is refused. Make those changes in Paperless.

## Refreshing
While the app is running, Finder is asked to look for changes every 60 seconds. Keep it running to see new documents promptly.
