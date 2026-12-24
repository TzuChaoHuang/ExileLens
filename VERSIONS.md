# ExileLens versions

English | [繁體中文](VERSIONS.zh-Hant.md)

## Branches

Documented project rule:

- `develop` is the development branch. Contributor pull requests target `develop`.
- `main` is the stable branch. After a version on `develop` is confirmed, it is merged into `main`.
- Release versions are marked with tags on `main`, for example `v0.4.15`.

Current repository state for this versioning setup:

- `develop` holds ongoing development.
- `main` has not yet received those confirmed versions.
- A branch named `release` still exists from an earlier setup. The documented project rule is `develop` plus `main`.

## Version scheme

Confirmed versions use a plain version and an integer build. Example:

- Display version (`CFBundleShortVersionString`): `0.4.15`
- Build (`CFBundleVersion`): `20`
- Git tag on `main`: `v0.4.15`
- GitHub release: stable. No stable release has been published on `main` yet.

The current `main` commit in this repository is still 0.4.1 build 6.

Develop builds use a prerelease suffix plus the build number:

- Display version: `0.4.16-dev.21`
- Build: `21`
- Git tag and GitHub prerelease: `v0.4.16-dev.21`
- Zip name: `ExileLens-0.4.16-dev.21.app.zip`

`0.4.16` is the next intended release line. `-dev.21` marks the build as a develop prerelease, not a confirmed release. `CFBundleVersion` increases for every published develop or release build so Sparkle can compare updates.

## Update channels

- Develop builds read the develop appcast.
- Release builds read the release appcast.
- Sparkle checks on launch and about once a day, shows release notes, and installs only after the user chooses to update.
- The update archive signature is verified before the app is replaced.
- Settings, hotkeys, and history stay in the existing app support and defaults locations because the bundle identifier does not change.

The repository is private, so an unauthenticated app cannot download the appcast or the zip. Do not embed a GitHub token in the app. In-app updates need a public feed and public download URLs later.

Sparkle public EdDSA key (`SUPublicEDKey`): `ZGpQiCItY11+4btPWmfEf+Kyj0PFQGn0vFzhIVWEpck=`

The matching private key is not stored in this repository. Keep it offline and use it only to sign update archives.

Sparkle 2.11.1 is vendored at `Vendor/Sparkle.framework` because this environment could not finish Swift Package Manager's Sparkle download. The framework license is `Vendor/Sparkle-LICENSE.txt`.

No stable release has been published on `main` yet.
