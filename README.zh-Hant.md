# ExileLens

[English](README.md) | 繁體中文

ExileLens 是 Mac 原生、開放原始碼的 Path of Exile 2 查價覆蓋工具。它讀取複製出來的物品文字，顯示解析結果並查價。它不讀遊戲記憶體，也不掛鉤遊戲。

## 需求

- Apple Silicon Mac
- macOS 13 或更新版本
- 介面語言：繁體中文與英文

## 預設快速鍵

以下是目前的預設值。可在設定中更改。

| 快速鍵 | 作用 |
| --- | --- |
| Control+Option+P | 顯示或隱藏覆蓋視窗 |
| Control+Option+C | 模擬複製物品。預設遊戲複製鍵是 Ctrl+C |
| Control+Option+T | 切換滑鼠穿透 |
| Control+Option+F | 開啟物品搜尋 |
| Esc | 覆蓋視窗顯示時關閉它 |

模擬複製需要輔助使用權限。

## 下載

目前的穩定版發佈在 GitHub：

- 發行頁：https://github.com/TzuChaoHuang/ExileLens/releases
- 目前的穩定版：https://github.com/TzuChaoHuang/ExileLens/releases/tag/v0.4.17
- 目前的穩定版壓縮檔：`ExileLens-0.4.17.app.zip`

develop 建置會發佈成 GitHub 預發行：

- 目前的 develop 預發行：https://github.com/TzuChaoHuang/ExileLens/releases/tag/v0.4.17-dev.28
- 目前的 develop 壓縮檔：`ExileLens-0.4.17-dev.28.app.zip`

這個儲存庫是公開的。下載發行檔不需要登入 GitHub。

develop 與穩定版建置都使用 ExileLens Develop Signing 憑證簽名，之後同一通道的更新會維持同一個程式身分，輔助使用權限可以保留。公開憑證在 `Signing/exilelens-develop.crt`。穩定版建置在找不到該憑證身分時會失敗。兩個通道都沒有經過 Apple 公證。若 Gatekeeper 擋住，對 App 按右鍵後選打開，或清除隔離屬性：

```bash
xattr -dr com.apple.quarantine /path/to/ExileLens.app
open /path/to/ExileLens.app
```

## 建置

在裝有 Xcode 與 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 的 Apple Silicon Mac 上：

```bash
./Scripts/build-overlay.sh
```

這個腳本會產生 `ExileLens.xcodeproj`，建置 Release arm64 App，並寫出 `dist/ExileLens.app`。

內建的 overlay 與 Exiled Exchange 2 資料已放在 `Resources/UpstreamData`。若要依固定的上游 commit 重新同步：

```bash
python3 Scripts/sync-upstream-data.py
```

同步腳本需要 Python 3 與 Node。

較早的階段 0 測試 App 仍留在儲存庫中：

```bash
./Scripts/build-app.sh
```

## 分支

- `develop` 是開發分支。貢獻者的 pull request 以 `develop` 為目標。
- `main` 是穩定分支。`develop` 上的版本確認後，再合併進 `main`。
- 正式版本以 `main` 上的標籤標示，例如 `v0.4.15`。

develop 建置使用預發行版本，例如 `0.4.17-dev.28`。見 [VERSIONS.zh-Hant.md](VERSIONS.zh-Hant.md)。

`./Scripts/build-overlay.sh` 在 keychain 已有 ExileLens Develop Signing 身分，或 `EXILELENS_DEVELOP_SIGNING_KEY` 指向儲存庫以外的私鑰時，會用該憑證簽署 develop 或穩定版建置。私鑰不存放在這個儲存庫。沒有私鑰時，本機 develop 建置會改用 ad-hoc 簽名並說明這件事。穩定版建置則會失敗，不會改用 ad-hoc。

## 檢查

建置完成後：

```bash
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-parser
./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-price
```

`--verify-parser` 會印出 JSON 報告，並寫入 `~/Library/Application Support/POE2NativeOverlay/phase3-parser.json`。

`--verify-price` 會寫入 `~/Library/Application Support/POE2NativeOverlay/price-check.json`。

兩份報告都使用 `"ok"` 欄位。目前這些驗證啟動在檢查失敗時不會改變行程結束狀態，所以請讀報告。

## 文件

- [English README](README.md)
- [貢獻指南](CONTRIBUTING.zh-Hant.md) / [Contributing](CONTRIBUTING.md)
- [行為準則](CODE_OF_CONDUCT.zh-Hant.md) / [Code of conduct](CODE_OF_CONDUCT.md)
- [版本說明](VERSIONS.zh-Hant.md) / [Versions](VERSIONS.md)
- [第三方聲明](THIRD_PARTY_NOTICES.zh-Hant.md) / [Third-party notices](THIRD_PARTY_NOTICES.md)
- [授權](LICENSE)

較早的階段說明仍留在儲存庫中：[TEST-GUIDE.md](TEST-GUIDE.md)、[PHASE1-TEST-GUIDE.md](PHASE1-TEST-GUIDE.md)、[PHASE2-TEST-GUIDE.md](PHASE2-TEST-GUIDE.md)、[PHASE2-ENDPOINTS.md](PHASE2-ENDPOINTS.md)、[PHASE3-TEST-GUIDE.md](PHASE3-TEST-GUIDE.md)、[PHASE3-PARSER-COMPARE.md](PHASE3-PARSER-COMPARE.md)。這些說明描述的是較早的建置。

## 授權

ExileLens 採用 GNU 通用公共授權第 3 版或更新版本。見 [LICENSE](LICENSE)。

物品解析重寫參考 Exiled Exchange 2。這部分解析資料仍採用 MIT License，Copyright (c) 2020 Alexander Drozdov。授權全文在 [Resources/UpstreamData/ee2/LICENSE](Resources/UpstreamData/ee2/LICENSE)。

Sparkle 放在 `Vendor/Sparkle.framework`。授權全文在 [Vendor/Sparkle-LICENSE.txt](Vendor/Sparkle-LICENSE.txt)。發佈的 App 會把這份完整授權全文放在 `ExileLens.app/Contents/Resources/Sparkle-LICENSE.txt`。

更多歸屬說明見 [THIRD_PARTY_NOTICES.zh-Hant.md](THIRD_PARTY_NOTICES.zh-Hant.md)。

ExileLens 與 Grinding Gear Games 沒有隸屬關係。
