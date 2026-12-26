# ExileLens

English | [繁體中文](README.zh-Hant.md)

ExileLens is a Mac-native, open-source Path of Exile 2 price-check overlay. It reads copied item text, shows the parsed item, and checks prices. It does not read game memory or hook the game.

## Requirements

- Apple Silicon Mac
- macOS 13 or later
- Interface languages: Traditional Chinese and English

## Default hotkeys

These are the current defaults. They can be changed in Settings.

| Hotkey | Action |
| --- | --- |
| Control+Option+P | Show or hide the overlay |
| Control+Option+C | Simulate an item copy. The default game copy shortcut is Ctrl+C |
| Control+Option+T | Toggle click-through |
| Control+Option+F | Open item search |
| Esc | Close the overlay while it is visible |

Simulated copy needs Accessibility permission.

## Download

The current stable release is published on GitHub:

- Releases: https://github.com/TzuChaoHuang/ExileLens/releases
- Current stable release: https://github.com/TzuChaoHuang/ExileLens/releases/tag/v0.4.17
- Current stable zip: `ExileLens-0.4.17.app.zip`

Develop builds are published as GitHub prereleases:

- Current develop prerelease: https://github.com/TzuChaoHuang/ExileLens/releases/tag/v0.4.17-dev.28
- Current develop zip: `ExileLens-0.4.17-dev.28.app.zip`

The repository is public. Downloading a release does not require signing in to GitHub.

Develop and stable builds are signed with the ExileLens Develop Signing certificate, so a later update on the same channel keeps the same code identity and can keep Accessibility permission. The public certificate is `Signing/exilelens-develop.crt`. A stable build fails if that certificate identity is unavailable. Neither channel is notarized. If Gatekeeper blocks the app, right-click it and choose Open, or clear the quarantine attribute:

```bash
xattr -dr com.apple.quarantine /path/to/ExileLens.app
open /path/to/ExileLens.app
```

## Build

On an Apple Silicon Mac with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
./Scripts/build-overlay.sh
```

The script generates `ExileLens.xcodeproj`, builds a Release arm64 app, and writes `dist/ExileLens.app`.

Bundled overlay and Exiled Exchange 2 data already live in `Resources/UpstreamData`. To refresh that data from the pinned upstream commits:

```bash
python3 Scripts/sync-upstream-data.py
```

That sync script needs Python 3 and Node.

The older phase 0 probe app is still in the repository:

```bash
./Scripts/build-app.sh
```

## Branches

- `develop` is the development branch. Contributor pull requests target `develop`.
- `main` is the stable branch. After a version on `develop` is confirmed, it is merged into `main`.
- Release versions are marked with tags on `main`, for example `v0.4.15`.

Develop builds use a prerelease version such as `0.4.17-dev.28`. See [VERSIONS.md](VERSIONS.md).

`./Scripts/build-overlay.sh` signs a develop or stable build with ExileLens Develop Signing when that identity is already in the keychain, or when `EXILELENS_DEVELOP_SIGNING_KEY` points at the private key outside this repository. The private key is not stored here. Without the key, a local develop build falls back to ad-hoc signing and says so. A stable build fails instead of falling back to ad-hoc.

## Checks

After building:

```bash
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-parser
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-price
```

`--verify-parser` prints a JSON report and writes `~/Library/Application Support/POE2NativeOverlay/phase3-parser.json`.

`--verify-price` writes `~/Library/Application Support/POE2NativeOverlay/price-check.json`.

Both reports use an `"ok"` field. The app currently ends these verification launches without changing the process exit status for a failed check, so read the report.

## Documents

- [Traditional Chinese README](README.zh-Hant.md)
- [Contributing](CONTRIBUTING.md) / [貢獻指南](CONTRIBUTING.zh-Hant.md)
- [Code of conduct](CODE_OF_CONDUCT.md) / [行為準則](CODE_OF_CONDUCT.zh-Hant.md)
- [Versions](VERSIONS.md) / [版本說明](VERSIONS.zh-Hant.md)
- [Third-party notices](THIRD_PARTY_NOTICES.md) / [第三方聲明](THIRD_PARTY_NOTICES.zh-Hant.md)
- [License](LICENSE)

Older phase notes remain in the repository: [TEST-GUIDE.md](TEST-GUIDE.md), [PHASE1-TEST-GUIDE.md](PHASE1-TEST-GUIDE.md), [PHASE2-TEST-GUIDE.md](PHASE2-TEST-GUIDE.md), [PHASE2-ENDPOINTS.md](PHASE2-ENDPOINTS.md), [PHASE3-TEST-GUIDE.md](PHASE3-TEST-GUIDE.md), and [PHASE3-PARSER-COMPARE.md](PHASE3-PARSER-COMPARE.md). Those notes describe earlier builds.

## License

ExileLens is licensed under the GNU General Public License version 3 or later. See [LICENSE](LICENSE).

The item parser rewrite follows Exiled Exchange 2. That parser material remains under the MIT License, Copyright (c) 2020 Alexander Drozdov. The license text is [Resources/UpstreamData/ee2/LICENSE](Resources/UpstreamData/ee2/LICENSE).

Sparkle is vendored at `Vendor/Sparkle.framework`. Its license is [Vendor/Sparkle-LICENSE.txt](Vendor/Sparkle-LICENSE.txt). The distributed app includes that full license text at `ExileLens.app/Contents/Resources/Sparkle-LICENSE.txt`.

More attribution is in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

ExileLens is not affiliated with Grinding Gear Games.
