---
title: Development
---
# Development

## Layout

| Path | Contents |
|---|---|
| `App/` | SwiftUI settings app |
| `Extension/` | File Provider extension |
| `PaperlessKit/` | REST client and folder tree, with tests |
| `Shared/` | Keychain-backed settings used by app and extension |
| `project.yml` | XcodeGen project definition |

## Build
Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

1. Set `DEVELOPMENT_TEAM` in `project.yml` to your Apple team ID.
2. Run `xcodegen generate && open PaperlessFinder.xcodeproj`.
3. Run the *PaperlessFinder* scheme.

## Test
```sh
cd PaperlessKit && swift test
```

## Release
Needs a *Developer ID Application* certificate. Store notary credentials once:

```sh
xcrun notarytool store-credentials paperless-finder --apple-id <apple-id> --team-id <team-id>
```

Updates are signed with a Sparkle EdDSA key kept in the Keychain under the account `paperless-finder`. Back it up with `generate_keys --account paperless-finder -x <file>` and keep that file out of the repository. A fork needs its own key (`SUPublicEDKey`) and feed (`SUFeedURL`).

Then bump `MARKETING_VERSION` **and** `CURRENT_PROJECT_VERSION` in `project.yml`, write `release-notes/<version>.md`, commit, push and run:

```sh
scripts/release.sh
```

It builds, signs, notarizes and staples the app and the DMG, then publishes a GitHub release and the update feed `docs/appcast.xml`.
