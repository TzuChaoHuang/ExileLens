# POE2 原生覆蓋

Mac 原生版 Path of Exile 2 覆蓋工具。這個儲存庫目前包含：

- 階段 0 測試 App：`POE2 Copy Probe`
- 階段 1 正式骨架：`POE2NativeOverlay`
- 階段 2 資料層與網路層：內建 overlay / EE2 資料、poe2scout、通貨交易所摘要、trade2 與登入
- 階段 3 物品解析：Swift 重寫 Exiled Exchange 2 解析器，支援英文與繁體中文

只支援 Apple Silicon。介面使用繁體中文。不讀遊戲記憶體、不掛鉤。

## 階段 3 建置

```bash
python3 Scripts/sync-upstream-data.py
./Scripts/build-overlay.sh
```

產出：

- `dist/POE2NativeOverlay.app`（arm64，ad-hoc 簽名）
- Xcode 專案：`POE2NativeOverlay.xcodeproj`

使用說明見 [PHASE3-TEST-GUIDE.md](PHASE3-TEST-GUIDE.md)。解析比對見 [PHASE3-PARSER-COMPARE.md](PHASE3-PARSER-COMPARE.md)。階段 2 說明仍在 [PHASE2-TEST-GUIDE.md](PHASE2-TEST-GUIDE.md)。

物品解析參考 Exiled Exchange 2。MIT License，Copyright (c) 2020 Alexander Drozdov。授權全文在 `Resources/UpstreamData/ee2/LICENSE`。

## 階段 0 測試 App

```bash
./Scripts/build-app.sh
```

見 [TEST-GUIDE.md](TEST-GUIDE.md)。

## 預設快速鍵

| 快速鍵 | 作用 |
| --- | --- |
| `⌃⌥P` | 顯示 / 隱藏覆蓋視窗 |
| `⌃⌥C` | 模擬複製物品，預設送出 `Ctrl+C` |
| `⌃⌥T` | 切換滑鼠穿透 |
| `Esc` | 覆蓋視窗顯示時關閉它 |
