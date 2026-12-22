# POE2 原生覆蓋：階段 2 測試說明

這是 Mac 原生版的階段 2。這一階段加入內建資料、poe2scout、通貨交易所摘要、官方 trade2，以及交易市集登入。物品解析還沒做。

只支援 Apple Silicon Mac。介面是繁體中文。

階段 1 已確認的行為要維持：

- 模擬複製快速鍵可以複製物品。遊戲複製鍵維持 `Ctrl+C`。
- 滑鼠穿透可用。預設快速鍵是 `⌃⌥T`。
- 複製與穿透都不會把已隱藏的覆蓋視窗重新打開。

這次不要加「偵測使用者自己按的 Ctrl+C」。

---

## 1. 打開 App

1. 解壓縮 `POE2NativeOverlay.app.zip`。
2. 若 Gatekeeper 擋住 ad-hoc 簽名的 App，對 App 按右鍵後選打開，或執行：

```bash
xattr -dr com.apple.quarantine /path/to/POE2NativeOverlay.app
open /path/to/POE2NativeOverlay.app
```

版本應為 `0.3.0`。

---

## 2. 階段 1 行為

預設快速鍵：

| 快速鍵 | 作用 |
| --- | --- |
| `⌃⌥P` | 顯示 / 隱藏覆蓋視窗 |
| `⌃⌥C` | 模擬複製物品，送出 `Ctrl+C` |
| `⌃⌥T` | 切換滑鼠穿透 |
| `Esc` | 覆蓋視窗顯示時關閉它 |

請再確認複製與 `⌃⌥T` 仍可用。

---

## 3. 資料與網路檢查

1. 選單列按 **POE2**，選 **資料與網路檢查…**。
2. 按 **開始檢查**。
3. 應看到內建資料讀取成功，繁中標記是「物品種類: 」和「稀有度: 」。
4. poe2scout 聯盟、分類、價格、SnapshotPairs 應成功。
5. 通貨交易所摘要應成功，並顯示 market 筆數。
6. 若尚未登入，trade2 的 leagues、search、exchange 這次在測試環境是 HTTP 403 Forbidden。fetch 會因為 search 沒有結果而跳過。
7. 完整紀錄在：

```text
~/Library/Application Support/POE2NativeOverlay/phase2-network.json
```

也可以直接執行：

```bash
/path/to/POE2NativeOverlay.app/Contents/MacOS/POE2NativeOverlay --verify-network
```

---

## 4. 登入交易市集

1. 選單列選 **登入交易市集…**。
2. 若出現 Cloudflare 驗證，先完成驗證。
3. 用自己的 Path of Exile 帳號登入。
4. 按 **同步登入狀態**。登入頁在尚未登入時也可能已有 `POESESSID`，所以要以頁面是否離開登入表單為準。完成登入後，再回到資料與網路檢查，重跑一次。
5. 登入後應再確認 trade2 leagues、search、fetch、exchange 是否成功，以及回應裡有沒有流量限制標頭。

這個測試環境沒有帳號，所以登入後的搜尋結果還沒驗證。

---

## 5. 從原始碼建置

先同步資料，再建模：

```bash
python3 Scripts/sync-upstream-data.py
./Scripts/build-overlay.sh
```

產出：

```text
dist/POE2NativeOverlay.app
```

只建 arm64。接口實測紀錄見 [PHASE2-ENDPOINTS.md](PHASE2-ENDPOINTS.md)。
