# Contributing

English | [繁體中文](CONTRIBUTING.zh-Hant.md)

Thank you for helping with ExileLens. Please follow the [code of conduct](CODE_OF_CONDUCT.md).

## Branches

- `develop` is the development branch. Open pull requests against `develop`.
- `main` is the stable branch. After a version on `develop` is confirmed, it is merged into `main`.
- Release versions are marked with tags on `main`, for example `v0.4.15`.

Develop builds use the prerelease scheme in [VERSIONS.md](VERSIONS.md), for example `0.4.17-dev.27`.

## What a contribution should include

1. Describe the change: what changed, and why.
2. Build the app with `./Scripts/build-overlay.sh`.
3. Run the existing parser and price checks:

```bash
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-parser
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-price
```

`--verify-parser` prints JSON and writes `~/Library/Application Support/POE2NativeOverlay/phase3-parser.json`.

`--verify-price` writes `~/Library/Application Support/POE2NativeOverlay/price-check.json`.

Read the `"ok"` field in those reports. A failed check currently does not change the process exit status.

If the change affects the copy-then-price flow, also run:

```bash
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-copy-price
```

That check writes `~/Library/Application Support/POE2NativeOverlay/copy-price-check.json`.

## Other notes

- Keep the app Apple Silicon only, with bundle identifier `local.poe2.nativeoverlay`.
- Keep the Traditional Chinese and English interface unless a change is specifically about language support.
- Do not commit secrets, including the Sparkle update signing private key and the ExileLens Develop Signing private key. The public develop certificate is `Signing/exilelens-develop.crt`.
- Contributions are accepted under the project license, GPL-3.0-or-later.
