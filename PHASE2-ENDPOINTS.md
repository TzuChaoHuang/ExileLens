# 階段 2 接口實測紀錄

實測時間：2026-12-22。沒有登入 Path of Exile 帳號。下列內容只記錄實際收到的回應。

## 資料上游

| 來源 | 版本 |
| --- | --- |
| `POE2-VibeTools/poe2-currency-overlay` | 3.0.7，commit `20ea30ad1205f489a382ac2a879f2a8dd3ae6d9b` |
| `Kvan7/Exiled-Exchange-2` | commit `a025aebee21c7cda8076186806df482bba791204`（2026-12-17，`Merge pull request #1131 from Kvan7/dev`） |

同步腳本：`Scripts/sync-upstream-data.py`。結果寫在 `Resources/UpstreamData/UPSTREAM.json`。

已放入 App 的 overlay 資料：

- `cx-catalog.json`
- `cx-map.json`
- `mod-ranges.json`
- `desecration-pool.json`
- `bonded-rune-ids.js` → `bonded-rune-ids.json`
- `pools-data.js` → `pools-data.json`
- `trade-map.js` → `trade-map.json`

EE2 已放入 `en` 與 `cmn-Hant`：

- `items.ndjson`
- `stats.ndjson`
- `client_strings.js` → `client_strings.json`
- `app_i18n.json`
- 同步時產生的行號索引：`items-name.index.json`、`items-ref.index.json`、`stats-ref.index.json`、`stats-matcher.index.json`

`cmn-Hant` 的 `client_strings.json` 含有 `ITEM_CLASS: 物品種類: ` 與 `RARITY: 稀有度: `。索引可查到 `ITEM::知識卷軸`。

EE2 上游沒有附 `*.index.bin`。overlay 會用 `scripts/gen-ee2-index.mjs` 重建。那個二進位索引存的是 FNV-1a 雜湊，以及 JavaScript 字串的 UTF-16 位移，不是位元組位移。階段 3 會用 Swift 解析，所以同步時改寫成行號 JSON 索引，並保留原始 ndjson。Swift 解析器不在這一階段實作。

## poe2scout

聯盟：`Conquerors of Wraeclast`。

| 接口 | 結果 | 觀察到的格式 |
| --- | --- | --- |
| `GET https://api.poe2scout.com/poe2/Leagues` | HTTP 200，14 筆 | 陣列。欄位含 `Value`、`ShortName`、`IsCurrent`、`DivinePrice`、`BaseCurrencyApiId` 等。目前聯盟含 `Conquerors of Wraeclast` 與 `HC Conquerors of Wraeclast`。 |
| `GET https://api.poe2scout.com/Realms` | HTTP 200，4 筆 | `poe2/poe2` 的 `TradeApiPath` 是 `trade2`，預設聯盟是 `Conquerors of Wraeclast`。 |
| `GET /poe2/Leagues/Conquerors of Wraeclast/Items/Categories` | HTTP 200 | 頂層鍵是 `UniqueCategories`、`CurrencyCategories`。 |
| `GET /poe2/Leagues/Conquerors of Wraeclast/Currencies/ByCategory?category=currency&perPage=250&dataPoints=7` | HTTP 200 | 頂層鍵是 `CurrentPage`、`Pages`、`Total`、`Items`。`currency` 分類 `Total` 為 38。 |
| `GET /poe2/Leagues/Conquerors of Wraeclast/SnapshotPairs` | HTTP 200，3299 筆 | 陣列。欄位含 `CurrencyOne`、`CurrencyTwo`、`Volume`、`BaseCurrencyApiId`。 |

這些成功回應的頂層形狀和 overlay 3.0.7 使用的欄位一致。這次沒有看到 1.0 之後的格式中斷。

## 通貨交易所摘要

| 接口 | 結果 | 觀察到的格式 |
| --- | --- | --- |
| `GET https://web.poecdn.com/api/currency-exchange/poe2/1797951600` | HTTP 200，4563 筆 market | 頂層鍵是 `next_change_id`、`markets`。 |
| App 稍後再取 `GET https://web.poecdn.com/api/currency-exchange/poe2/1797955200` | HTTP 200，4630 筆 market | 頂層鍵仍是 `next_change_id`、`markets`。`next_change_id` 為 `1797958800`。 |

market 物件含 `league`、`market_id`、`market_pair`、`volume_traded`、`lowest_stock`、`highest_stock`、`lowest_ratio`、`highest_ratio`。這次沒有看到 1.0 之後的格式中斷。

## 官方 trade2

未登入時，下列呼叫都沒有成功，因此看不到成功回應的格式，也沒有收到 `X-Rate-Limit-*` 標頭。

| 接口 | 結果 |
| --- | --- |
| `GET https://www.pathofexile.com/api/trade2/data/leagues` | HTTP 403，`{"error":{"code":6,"message":"Forbidden"}}` |
| `POST https://www.pathofexile.com/api/trade2/search/poe2/Conquerors of Wraeclast` | HTTP 403，同樣的 Forbidden JSON |
| `POST https://www.pathofexile.com/api/trade2/exchange/poe2/Conquerors of Wraeclast` | HTTP 403，同樣的 Forbidden JSON |
| `GET /api/trade2/fetch/{ids}?query={id}` | 沒有呼叫。search 沒有回傳 query id 與 listing id。 |

補充觀察：

- `curl` 直接打 HTML 頁 `https://www.pathofexile.com/trade2` 與 `https://www.pathofexile.com/login` 時，HTTP 403，並帶 `cf-mitigated: challenge`。
- App 的 `URLSession` 與 `WKWebView` 打 trade2 API 時，也是 HTTP 403 Forbidden。`WKWebView` 停在 Cloudflare「Just a moment...」頁。
- 一般 Chrome 完成 Cloudflare「Verify you are human」後，`/trade2` 顯示「You must sign in to your Path of Exile account to access this page」。
- 同一個已通過 Cloudflare、但尚未登入的 Chrome 工作階段裡，用頁面 `fetch` 呼叫 leagues、search、exchange，仍是 HTTP 403 與 error code 6。
- 通過 Cloudflare 後，登入頁可以打開，看得到 Email、Epic Games、Xbox Live、PlayStation Network 等登入選項。

overlay 3.0.7 的說明是未登入也能 search，只有加權搜尋會被拒。這次實測時，未登入的 trade2 頁面要求登入，API 也回 Forbidden。成功回應在 1.0 之後有沒有改格式，這次無法確認。

App 內的流量限制器已依 overlay 做法實作：先用 4/10 秒、12/60 秒、25/300 秒，再從 `X-Rate-Limit-Policy`、`X-Rate-Limit-Ip`、`X-Rate-Limit-Ip-State` 學習；429 時看 `Retry-After`。因為成功的 trade2 回應沒有出現，這次沒有學到現場規則。

## 登入

- 選單列有「登入交易市集…」。
- `WKWebView` 打開 `https://www.pathofexile.com/login`。
- 登入後把 `WKWebsiteDataStore` 的 cookie 同步到 `HTTPCookieStorage`，之後的 `URLSession` 請求會帶上。
- App 會同步 `POESESSID` 與 `cf_clearance`，但不會把 cookie 值寫進紀錄。
- 實測時，還沒登入的登入頁就已經有 `POESESSID` 與 `cf_clearance`。所以單靠 `POESESSID` 不能判斷已登入。登入視窗改看頁面是否仍停在登入表單。
- 這次沒有可用的帳號，所以沒有完成登入，也沒有驗證登入後的 search / fetch。
