# ExileLens 版本

[English](VERSIONS.md) | 繁體中文

## 分支

文件記載的專案規則：

- `develop` 是開發分支。貢獻者的 pull request 以 `develop` 為目標。
- `main` 是穩定分支。`develop` 上的版本確認後，再合併進 `main`。
- 正式版本以 `main` 上的標籤標示，例如 `v0.4.15`。

這次版本設定的目前儲存庫狀態：

- `develop` 放持續開發。目前的 develop 建置是 `0.4.17-dev.28` build `28`。
- `main` 放已確認的穩定版 `0.4.17` build `29`。
- 名為 `release` 的分支仍因先前設定而存在。文件記載的專案規則是 `develop` 加 `main`。

## 版本規則

已確認的版本使用單純版本號與整數 build。目前的穩定版：

- 顯示版本（`CFBundleShortVersionString`）：`0.4.17`
- Build（`CFBundleVersion`）：`29`
- `main` 上的 Git 標籤：`v0.4.17`
- GitHub 發行：穩定版
- 壓縮檔名：`ExileLens-0.4.17.app.zip`

develop 建置使用預發行後綴加上 build 號：

- 顯示版本：`0.4.17-dev.28`
- Build：`28`
- Git 標籤與 GitHub 預發行：`v0.4.17-dev.28`
- 壓縮檔名：`ExileLens-0.4.17-dev.28.app.zip`

`-dev.28` 表示這是 develop 預發行。每次發佈的 develop 或正式建置都會增加 `CFBundleVersion`，讓 Sparkle 能比較更新。穩定版 build `29` 比 develop build `28` 新。develop 建置繼續讀取 develop appcast。

develop 與穩定版建置都使用 ExileLens Develop Signing 憑證簽名。公開憑證是 `Signing/exilelens-develop.crt`，SHA-256 為 `31:D3:90:3D:08:BE:F9:9A:50:CF:FD:27:CA:DA:B5:31:7E:A3:3C:1C:59:5C:0E:C7:C1:6C:16:80:2D:24:4F:16`。對應的私鑰不存放在這個儲存庫。穩定版建置在找不到該憑證身分時會失敗，因此發佈的穩定版不會使用 ad-hoc 簽名。

## 更新通道

- develop 建置讀取 develop appcast。
- 正式建置讀取 release appcast。
- Sparkle 在啟動時與大約每天檢查一次，顯示更新說明，並在使用者選擇更新後才安裝。
- 替換 App 前會驗證更新檔簽章。
- 設定、快速鍵與歷史紀錄留在原本的位置，因為 bundle identifier 不變。

儲存庫是公開的。未登入的 App 可以下載 appcast 與壓縮檔。不要把 GitHub token 放進 App。

Sparkle 公鑰（`SUPublicEDKey`）：`ZGpQiCItY11+4btPWmfEf+Kyj0PFQGn0vFzhIVWEpck=`

對應的私鑰不存放在這個儲存庫。請離線保存，只拿來簽署更新檔。

Sparkle 2.11.1 放在 `Vendor/Sparkle.framework`。授權全文在 `Vendor/Sparkle-LICENSE.txt`。發佈的 App 會把這份完整授權全文放在 `ExileLens.app/Contents/Resources/Sparkle-LICENSE.txt`。

`main` 上目前的穩定版是 `0.4.17` build `29`。穩定版建置讀取 release appcast：`https://github.com/TzuChaoHuang/ExileLens/releases/download/appcast-release/appcast.xml`。
