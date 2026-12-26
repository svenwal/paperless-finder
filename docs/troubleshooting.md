---
title: Troubleshooting
---
# Troubleshooting

| Symptom | What to do |
|---|---|
| "Token invalid or revoked" | Create a new token under **My Profile** in Paperless, paste it and click **Connect**. |
| A category folder is missing | The user lacks that view permission. See [Permissions](install.md#permissions). |
| Upload is refused | Grant **Add Document**, then **Re-check permissions**. |
| Paperless rejected the file | The file type isn't supported by your server. |
| New documents don't appear | Make sure the app is running; allow a minute or two. |
| "Paperless" is not in the sidebar | Start the app and click **Connect**. Check Finder → Settings → Sidebar. |
| Server not reachable | Check the address. Plain `http://` is blocked by macOS; use HTTPS with a trusted certificate. |

## Logs
```sh
log stream --predicate 'subsystem == "world.walther.paperlessfinder"'
```
A diagnostics file is written to `~/Library/Group Containers/group.world.walther.paperlessfinder/diagnostics.log`. It contains your server address (not the token), so remove that before attaching it to an [issue](https://github.com/svenwal/paperless-finder/issues).
