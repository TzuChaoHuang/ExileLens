# 貢獻指南

[English](CONTRIBUTING.md) | 繁體中文

謝謝你協助 ExileLens。請遵守 [行為準則](CODE_OF_CONDUCT.zh-Hant.md)。

## 分支

- `develop` 是開發分支。請對 `develop` 開 pull request。
- `main` 是穩定分支。`develop` 上的版本確認後，再合併進 `main`。
- 正式版本以 `main` 上的標籤標示，例如 `v0.4.15`。

develop 建置使用 [VERSIONS.zh-Hant.md](VERSIONS.zh-Hant.md) 的預發行規則，例如 `0.4.17-dev.28`。

## 貢獻應包含的內容

1. 說明這次變更：改了什麼，以及為什麼。
2. 用 `./Scripts/build-overlay.sh` 建置 App。
3. 執行現有的解析與查價檢查：

```bash
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-parser
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-price
```

`--verify-parser` 會印出 JSON，並寫入 `~/Library/Application Support/POE2NativeOverlay/phase3-parser.json`。

`--verify-price` 會寫入 `~/Library/Application Support/POE2NativeOverlay/price-check.json`。

請讀這些報告裡的 `"ok"` 欄位。目前檢查失敗不會改變行程結束狀態。

若變更影響「複製後查價」流程，也請執行：

```bash
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-copy-price
```

這項檢查會寫入 `~/Library/Application Support/POE2NativeOverlay/copy-price-check.json`。

## 其他說明

- 維持只支援 Apple Silicon，bundle identifier 維持 `local.poe2.nativeoverlay`。
- 除非變更本身就是語言支援，否則維持繁體中文與英文介面。
- 不要提交秘密資料，包括 Sparkle 更新簽署用的私鑰，以及 ExileLens Develop Signing 的私鑰。develop 公開憑證在 `Signing/exilelens-develop.crt`。
- 貢獻依專案授權 GPL-3.0-or-later 接受。
