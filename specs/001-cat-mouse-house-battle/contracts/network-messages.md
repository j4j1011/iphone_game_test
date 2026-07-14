# Contract: P2P 訊息協定（MultipeerConnectivity）

**Date**: 2026-07-14 | **Plan**: [../plan.md](../plan.md)

## 架構前提：Host-Authoritative

- **Host**（建立房間的裝置）執行**唯一權威**的遊戲模擬。所有規則判定——抓捕、整潔度、起司存量、家務進度、陷阱觸發、勝負——**只在 host 上發生**。
- **Client**（加入房間的裝置）只做兩件事：**送出輸入**、**呈現收到的狀態**。
- Host 身分與陣營（貓／鼠）**無關**。host 可能是貓，也可能是鼠。

**不變量**：client **MUST NOT** 自行裁決任何具爭議性的結果（是否被抓、整潔度變化、起司是否吃到）。client 對自己的角色所做的移動預測，一律以 host 的權威狀態為準做校正。

---

## 傳輸模式

| 訊息類型 | 傳輸模式 | 理由 |
|---------|---------|------|
| `PlayerInput`（client → host） | `.unreliable` | 高頻、可丟；下一個封包即覆蓋舊值 |
| `WorldSnapshot`（host → client） | `.unreliable` | 高頻狀態同步；丟包由插值吸收 |
| `MatchEvent`（關鍵事件） | `.reliable` | 對局開始、抓捕確認、結算——絕不可丟失 |
| `LobbyMessage`（配對階段） | `.reliable` | 低頻、必達 |

---

## Client → Host

### `PlayerInput`

以固定頻率送出（建議 30–60Hz）。

| 欄位 | 型別 | 說明 |
|------|------|------|
| `sequence` | `UInt32` | 遞增序號，用於 host 校正時的對帳 |
| `timestamp` | `TimeInterval` | client 的送出時間 |
| `moveDirection` | `Vector2` | 移動方向（已正規化） |
| `facing` | `Float` | 面朝角度（影響視線判定） |
| `action` | `PlayerAction?` | 見下表 |

### `PlayerAction`

| 動作 | 可用陣營 | 對應規格 |
|------|---------|---------|
| `.interact` | 貓／鼠 | 通用互動：做家務、搗亂、吃起司、破壞家務、進出通道 |
| `.sprint` | 鼠 | 緊急衝刺（消耗起司存量）FR-015d |
| `.placeTrap(kind)` | 貓 | 佈置陷阱 FR-024 |
| `.throwOut` | 貓 | 在大門把老鼠丟出去 FR-028 |
| `.struggle` | 鼠 | 掙脫陷阱 FR-027 |

**注意**：client 送出 `.interact` 只是**請求**。是否成立（是否在互動範圍內、是否有足夠存量）由 host 判定。

---

## Host → Client

### `WorldSnapshot`

以固定頻率廣播（建議 20–30Hz）。

| 欄位 | 型別 | 說明 |
|------|------|------|
| `tick` | `UInt32` | host 的模擬幀序號 |
| `lastProcessedInput` | `UInt32` | 已處理的 client 輸入序號（供 client 做 reconciliation） |
| `remainingTime` | `TimeInterval` | 倒數計時 FR-007 |
| `tidiness` | `Double` | 整潔度 FR-008 |
| `catTransform` | `Transform` | 貓的位置與朝向 |
| `mouseTransform` | `Transform` | 老鼠的位置與朝向 |
| `mouseState` | `MouseState` | 自由／衝刺／受困／被抓／無敵／屋外 |
| `cheeseReserve` | `Double` | 老鼠目前的起司存量 FR-015h |
| `cheeseOnMap` | `[CheeseSnapshot]` | 場上起司（含重生的） |
| `droppedCheese` | `[DroppedCheeseSnapshot]` | 掉落的存量包 FR-027c |
| `chores` | `[ChoreSnapshot]` | 家務進度與狀態 |
| `traps` | `[TrapSnapshot]` | 已佈置的陷阱 |
| `messyObjects` | `[ObjectID]` | 目前凌亂的物品 |

**重要：視線遮擋在「呈現層」而非「傳輸層」實施（FR-004a / FR-033）**

`WorldSnapshot` **會**包含對方角色的完整座標——因為 client 需要它做插值與遮擋判定。**看不看得到對方，由 client 端的射線偵測決定**：被牆、家具或樓板擋住時，該角色節點 `isHidden = true`，不會被畫出來。

> **權衡與已知限制**：這代表對手的座標確實存在於 client 的記憶體中，理論上可被改造的 App 讀出（wallhack）。
>
> **✅ 已於 2026-07-14 確認接受此權衡。** 對「兩人在同一個房間裡近距離對戰」的情境，wallhack 風險可忽略，而此設計大幅簡化了插值與預測。
>
> **未來的重新評估點**：若日後要支援**遠端線上對戰**，此決策必須重新評估——屆時需改為由 host 對每個 client 做視線判定後**過濾掉不可見的座標**再傳送，並額外處理對方角色重新進入視線時缺乏插值資料的突兀感。

### `MatchEvent`（reliable）

| 事件 | 內容 | 對應規格 |
|------|------|---------|
| `.matchStarted` | 初始世界狀態、陣營分配 | FR-002/003 |
| `.mouseCaught` | 抓捕位置、掉落的起司量 | FR-025, FR-027a |
| `.mouseBanished` | 老鼠在街區的落點 | FR-029 |
| `.mouseReturned` | 老鼠重新進入屋內 | US5 |
| `.alert` | **給貓的地點提示**：陷阱觸發／家務被破壞 | FR-035, FR-036 |
| `.cheeseRespawned` | 新起司的位置（雙方皆可察覺） | FR-015l |
| `.matchEnded` | 勝負、最終整潔度、家務完成數、被抓次數 | FR-012 |

**`.alert` 的關鍵約束（FR-037）**：老鼠單純移動 **MUST NOT** 產生 `.alert`。只有「陷阱被觸發」與「已完成的家務被破壞」兩種來源。

---

## 配對階段（Lobby）

| 訊息 | 方向 | 說明 |
|------|------|------|
| 服務廣播 | host → 附近 | 透過 `MCNearbyServiceAdvertiser` 廣播，讓附近玩家的房間列表自動出現該局（FR-006a：不需房間碼） |
| 探索 | client | 透過 `MCNearbyServiceBrowser` 尋找附近的對局 |
| `.joinRequest` / `.joinAccepted` | 雙向 | 建立 session |
| `.factionSelected` | 雙向 | 陣營選擇，雙方不得重複（FR-003） |
| `.ready` | 雙向 | 雙方就緒後 host 才開始對局（FR-002） |

**找不到對局時**（FR-006b）：需提示使用者確認對方也已開啟遊戲、且裝置的 Wi-Fi／藍牙已開啟。

---

## 斷線與韌性

| 情境 | 行為 | 對應規格 |
|------|------|---------|
| Client 斷線 | Host 暫停模擬，等待 `reconnectGracePeriod`；逾時則結束對局並告知原因（**不計為對手正常獲勝**） | FR-030 |
| **Host 斷線** | 權威狀態隨之消失，對局**無法繼續**，直接結束並告知 client | FR-030 |
| App 進入背景後返回 | 該端重新向 host 索取完整 `WorldSnapshot` 並重新同步畫面 | FR-031 |
| 老鼠在 `.caught` 狀態時貓斷線 | Host 若為貓：對局結束。Host 若為鼠：host 必須將老鼠狀態從 `.caught` 解除，避免永久卡死 | Edge Case |
| 連線品質不佳 | 對玩家顯示明確提示，不得靜默失去同步 | FR-005 |

---

## 延遲處理

1. **Client 預測**：client 收到自己的輸入後立即套用於本地角色，不等 host 回應——玩家感受到的自身操作延遲趨近 0。
2. **Host 校正（reconciliation）**：收到 `WorldSnapshot` 後，client 以 `lastProcessedInput` 對帳，若本地預測與權威狀態有偏差則平滑修正（而非硬拉，避免視覺跳動）。
3. **對方角色插值**：以最近兩筆快照做插值呈現，避免瞬移抖動。
4. **驗收標準對齊 SC-003**：玩家不應看到物品「跳回原位」等明顯不同步。實際延遲數字（目標 < 30ms，Wi-Fi 下）為參考值而非硬性門檻——**純藍牙連線下不可能達成 30ms**（見 research.md R2）。
