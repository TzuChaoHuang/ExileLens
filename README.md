# POE2 Copy Probe

階段 0 測試 App：在 Apple Silicon Mac 上確認 Path of Exile 2 複製物品用的是 `Cmd+C` 還是 `Ctrl+C`，並把剪貼簿文字存下來，方便和 Windows 物品文字格式比對。

這是測試工具，不是正式 overlay。它只做兩件事：

- 用 `CGEvent` 對目前前景 App 送出模擬按鍵
- 讀取 `NSPasteboard`

不讀遊戲記憶體、不掛鉤、不注入。

## 需求

- Apple Silicon Mac
- macOS 13 或更新
- 模擬按鍵需要「輔助使用」權限

## 建置

```bash
./Scripts/build-app.sh
```

產出：

- `dist/POE2CopyProbe.app`（arm64，ad-hoc 簽名）

## 使用

見 [TEST-GUIDE.md](TEST-GUIDE.md)。

存檔預設在：

```text
~/Documents/POE2CopyProbe/captures/
```

## 快速鍵

| 快速鍵 | 作用 |
| --- | --- |
| `⌃⌥P` | 顯示 / 隱藏面板 |
| `⌃⌥1` | 模擬 `Cmd+C` 並讀剪貼簿 |
| `⌃⌥2` | 模擬 `Ctrl+C` 並讀剪貼簿 |
| `⌃⌥3` | 讀取目前剪貼簿 |
