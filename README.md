<p align="center"><img src="docs/assets/icon.png" width="128" alt=""></p>
<h1 align="center">Paperless Finder</h1>
<p align="center">Your <a href="https://docs.paperless-ngx.com">Paperless-ngx</a> documents in the macOS Finder sidebar.</p>
<p align="center">
  <a href="https://github.com/svenwal/paperless-finder/releases/latest"><b>Download</b></a> ·
  <a href="https://svenwal.github.io/paperless-finder/"><b>Documentation</b></a>
</p>

![Animation: browsing documents and dropping a PDF into Inbox](docs/assets/demo.svg)

## Features
- Browse by **Correspondents**, **Tags**, **Document types** and **Years**
- Open documents in any app; files are downloaded on demand
- Upload by dropping files into **Inbox**
- Never renames, changes or deletes documents on the server
- Checks your token's permissions and tells you what to fix
- Server address and token are kept in the macOS Keychain
- Native File Provider extension, talking directly to the Paperless REST API
- Signed automatic updates via [Sparkle](https://sparkle-project.org) (the update check fetches a feed from GitHub)

## Install
Requires macOS 13 or later and a Paperless-ngx server reachable over HTTPS.

1. Download the DMG from the [latest release](https://github.com/svenwal/paperless-finder/releases/latest) and drag the app to Applications.
2. Start it, enter your server address and API token (Paperless → **My Profile**), and click **Connect**.
3. **Paperless** appears in the Finder sidebar.

## Screenshots
<p>
  <img src="docs/assets/connected.png" width="49%" alt="Connected, all permissions granted">
  <img src="docs/assets/read-only-dark.png" width="49%" alt="Dark mode, explaining how to enable uploads">
</p>

## Documentation
- [Install and permissions](docs/install.md)
- [Usage](docs/usage.md)
- [Troubleshooting](docs/troubleshooting.md)
- [Building, testing and releasing](docs/development.md)

## License
[MIT](LICENSE). Bundled third-party software: [THIRD-PARTY-LICENSES](THIRD-PARTY-LICENSES).

---
Independent project, not affiliated with Paperless-ngx.
