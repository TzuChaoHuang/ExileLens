# ExileLens versions

English | [繁體中文](VERSIONS.zh-Hant.md)

## Branches

Documented project rule:

- `develop` is the development branch. Contributor pull requests target `develop`.
- `main` is the stable branch. After a version on `develop` is confirmed, it is merged into `main`.
- Release versions are marked with tags on `main`, for example `v0.4.15`.

Current repository state for this versioning setup:

- `develop` holds ongoing development. The current develop build is `0.4.17-dev.28` build `28`.
- `main` holds the confirmed stable version `0.4.17` build `29`.
- A branch named `release` still exists from an earlier setup. The documented project rule is `develop` plus `main`.

## Version scheme

Confirmed versions use a plain version and an integer build. Current stable release:

- Display version (`CFBundleShortVersionString`): `0.4.17`
- Build (`CFBundleVersion`): `29`
- Git tag on `main`: `v0.4.17`
- GitHub release: stable
- Zip name: `ExileLens-0.4.17.app.zip`

Develop builds use a prerelease suffix plus the build number:

- Display version: `0.4.17-dev.28`
- Build: `28`
- Git tag and GitHub prerelease: `v0.4.17-dev.28`
- Zip name: `ExileLens-0.4.17-dev.28.app.zip`

`-dev.28` marks the build as a develop prerelease. `CFBundleVersion` increases for every published develop or release build so Sparkle can compare updates. Stable build `29` is newer than develop build `28`. Develop builds keep reading the develop appcast.

Develop and stable builds are signed with the ExileLens Develop Signing certificate. The public certificate is `Signing/exilelens-develop.crt`, SHA-256 `31:D3:90:3D:08:BE:F9:9A:50:CF:FD:27:CA:DA:B5:31:7E:A3:3C:1C:59:5C:0E:C7:C1:6C:16:80:2D:24:4F:16`. The matching private key is not stored in this repository. A stable build fails if that certificate identity is unavailable, so a published stable build is not ad-hoc.

## Update channels

- Develop builds read the develop appcast.
- Release builds read the release appcast.
- Sparkle checks on launch and about once a day, shows release notes, and installs only after the user chooses to update.
- The update archive signature is verified before the app is replaced.
- Settings, hotkeys, and history stay in the existing app support and defaults locations because the bundle identifier does not change.

The repository is public. An unauthenticated app can download the appcast and the zip. Do not embed a GitHub token in the app.

Sparkle public EdDSA key (`SUPublicEDKey`): `ZGpQiCItY11+4btPWmfEf+Kyj0PFQGn0vFzhIVWEpck=`

The matching private key is not stored in this repository. Keep it offline and use it only to sign update archives.

Sparkle 2.11.1 is vendored at `Vendor/Sparkle.framework` because this environment could not finish Swift Package Manager's Sparkle download. The framework license is `Vendor/Sparkle-LICENSE.txt`. The distributed app includes that full license text at `ExileLens.app/Contents/Resources/Sparkle-LICENSE.txt`.

The current stable release on `main` is `0.4.17` build `29`. Stable builds read the release appcast at `https://github.com/TzuChaoHuang/ExileLens/releases/download/appcast-release/appcast.xml`.
