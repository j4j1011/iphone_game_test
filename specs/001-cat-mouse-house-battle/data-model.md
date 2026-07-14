# Phase 1 Data Model: 貓抓老鼠連線對戰

**Date**: 2026-07-14 | **Plan**: [plan.md](./plan.md) | **Spec**: [spec.md](./spec.md)

所有型別皆為 **純 Swift，不引用 SceneKit**（見 plan.md 的結構決策）。這使規則層可用 XCTest 直接驗證。所有需要跨網路傳輸的型別皆為 `Codable`。

---

## 核心狀態

### Match（對局）

權威狀態的根節點，只存在於 host；client 持有其快照。

| 欄位 | 型別 | 說明 | 來源 |
|------|------|------|------|
| `matchID` | `UUID` | 對局識別碼 | — |
| `phase` | `MatchPhase` | 等待中／進行中／已結束 | FR-002 |
| `remainingTime` | `TimeInterval` | 主人外出的剩餘倒數 | FR-007 |
| `tidiness` | `Double` | 房屋整潔度（0.0–1.0） | FR-008 |
| `catPlayerID` / `mousePlayerID` | `PeerID` | 陣營對應的玩家 | FR-003 |
| `result` | `MatchResult?` | 結算結果，僅在 `.finished` 時有值 | FR-012 |

`MatchPhase`: `.lobby` → `.playing` → `.finished`

**勝負規則（FR-010, FR-011）**：計時歸零時，若 `tidiness >= tidinessThreshold` **且** 所有 `Chore` 皆為 `.done` → 貓勝；否則鼠勝。起司**不提供**即時勝利路徑。

---

### MouseState（老鼠狀態機）

老鼠的行為由狀態機驅動。這是規則層最容易出錯的部分，需完整單元測試覆蓋。

```
.free ──踩中陷阱──> .trapped ──掙脫成功──> .invulnerable ──逾時──> .free
  │                     │
  │                     └──貓接觸──> .caught
  │
  ├──發動衝刺（存量足夠）──> .sprinting ──逾時──> .free
  │
  └──貓接觸（非衝刺、非無敵）──> .caught
                                    │
                                    └──貓丟出門──> .banished（屋外）
                                                      │
                                                      └──跑回屋內──> .invulnerable ──> .free
```

| 狀態 | 可被抓？ | 可移動？ | 說明 | 來源 |
|------|---------|---------|------|------|
| `.free` | ✅ | ✅ | 正常行動 | FR-025 |
| `.sprinting` | ❌ | ✅（速度 > 貓速） | 消耗起司存量 | FR-015d, FR-025a |
| `.trapped` | ✅ | ❌ | 掙脫進度累積中 | FR-026 |
| `.invulnerable` | ❌ | ✅ | 掙脫後／回家後的短暫緩衝 | FR-027, FR-025a |
| `.caught` | — | ❌ | 被貓提著 | FR-025 |
| `.banished` | ❌ | ✅ | 在屋外街區找路回家 | FR-029 |

**關鍵不變量**：`.sprinting` 與 `.invulnerable` 期間，貓的接觸 MUST NOT 造成抓捕（FR-025a）。

---

### CheeseReserve（起司存量）

**單一資源池**——這是本作最核心的機制，被動速度與衝刺共用同一個數值（FR-015e/f）。

| 欄位 | 型別 | 說明 |
|------|------|------|
| `amount` | `Double` | 目前存量（0 至 `maxAmount`） |
| `maxAmount` | `Double` | 存量上限（平衡參數） |

**衍生值（不另存，由 `amount` 計算）**：

- `passiveSpeed = mouseBaseSpeed + (amount / maxAmount) * mouseSpeedBonus`
  - **不變量（FR-015b）**：`mouseBaseSpeed + mouseSpeedBonus < catSpeed`。存量拉滿時老鼠仍慢於貓。此不變量必須有單元測試守護。
- `availableSprints = floor(amount / sprintCost)`

**變動規則**：

| 事件 | 對 `amount` 的影響 | 來源 |
|------|-------------------|------|
| 吃下起司 | `+= cheeseValue`（上限截斷） | FR-015a |
| 發動衝刺 | `-= sprintCost`（不足則拒絕發動） | FR-015e, FR-015i |
| **被貓抓住** | **歸零**，全部化為 `DroppedCheese` 掉在被抓位置 | FR-027a |

**連帶效果**：因為共用資源池，衝刺會同時降低被動速度——老鼠越常衝刺就跑得越慢，必須冒險回頭補給（FR-015f/g）。

---

### Cheese / DroppedCheese（起司）

| 型別 | 說明 | 來源 |
|------|------|------|
| `Cheese` | 場上的起司。屬性：`id`、`position`、`value`。被吃掉後從場上移除，並在**延遲後於另一個位置重生**，維持場上總量恆定 | FR-015j/k/l |
| `DroppedCheese` | 老鼠被抓時掉落的整包存量。屬性：`id`、`position`、`amount`、`expiresAt`。停留一段時間供老鼠回收；位置對雙方標示 | FR-027a/b/c |

**重生規則（FR-015k）**：重生位置必須與被吃掉的位置**不同**，從候選點中挑選，避免貓永久蹲守單一定點。

---

### Chore（家務目標）

| 欄位 | 型別 | 說明 |
|------|------|------|
| `id` | `UUID` | — |
| `kind` | `ChoreKind` | `.foldBlanket` / `.hangLaundry` / `.washDishes` … |
| `position` | `Position` | 定點位置 |
| `progress` | `Double` | 0.0–1.0 |
| `state` | `ChoreState` | `.todo` / `.inProgress` / `.done` / `.ruined` |

**規則**：

- 貓需在定點持續互動，`progress` 才會累積（FR-022）。
- 進度被打斷時**保留已累積的進度**，不歸零（FR-023）。
- 老鼠可破壞 `.done` 的家務 → 回到 `.ruined`（等同未完成），整潔度下降，**並觸發給貓的地點提示**（FR-016, FR-036）。

---

### Trap（陷阱）

| 欄位 | 型別 | 說明 |
|------|------|------|
| `id` / `position` | — | 貓佈置的位置 |
| `kind` | `TrapKind` | 捕鼠器等 |
| `isTriggered` | `Bool` | 觸發後消耗 |

**規則**：同時在場的陷阱數量有上限（FR-024）。觸發時老鼠進入 `.trapped`，**並觸發給貓的地點提示**（FR-035）。

---

### MessableObject（可破壞物品）

| 欄位 | 型別 | 說明 |
|------|------|------|
| `id` / `position` | — | — |
| `isMessy` | `Bool` | 是否被弄亂 |
| `tidinessWeight` | `Double` | 對整潔度的權重 |

**整潔度計算（FR-008）**：`tidiness = 1.0 - (Σ 凌亂物品的 weight / Σ 全部物品的 weight)`，並將 `.ruined` 的家務計入。老鼠搗亂使其下降，貓復原使其回升。

---

### Alert（情報提示）

發給**貓**的事件通知，**含地點**。這是貓在看不見老鼠時的唯一情報來源。

| 欄位 | 型別 | 說明 |
|------|------|------|
| `kind` | `AlertKind` | `.trapTriggered` / `.choreRuined` |
| `position` | `Position` | 事發地點 |
| `timestamp` | `TimeInterval` | 用於提示的淡出與去重 |

**關鍵規則（FR-037）**：老鼠若只是移動而未破壞任何東西，**MUST NOT** 產生任何 Alert。安靜潛行是老鼠的隱蔽手段；搗亂必然暴露位置。

---

### 地圖實體（唯讀，由場景檔定義）

| 型別 | 說明 | 來源 |
|------|------|------|
| `House` | 兩層樓。房間、樓梯（貓唯一的垂直通路）、大門 | FR-013, FR-019a |
| `MousePassage` | 老鼠專屬通道。屬性：入口、出口、`isCrossFloor`。**貓不可通行** | FR-017, FR-013a, FR-019 |
| `Cover` | 可供老鼠藏身的大型家具。阻斷視線 | FR-033b |
| `Yard` / `Fence` | 院子與柵欄。柵欄上有僅老鼠可過的破口 | FR-029b |
| `StreetBlock` | 柵欄外的可玩區域。放逐落點 ＋ 多條回家路徑（各有耗時／風險取捨）。**貓不可進入** | FR-029a/c/d |

---

## 平衡參數（集中管理）

所有數值集中於單一 `BalanceConfig`，方便調校與測試，不散落在程式各處。

| 參數 | 對應規格 | 約束 |
|------|---------|------|
| `matchDuration` | SC-002 | 5–10 分鐘 |
| `tidinessThreshold` | FR-010 | 貓的過關門檻 |
| `catSpeed` / `mouseBaseSpeed` / `mouseSpeedBonus` | FR-018, FR-015b | **`mouseBaseSpeed + mouseSpeedBonus < catSpeed`（硬性不變量）** |
| `sprintSpeed` | FR-015d | **> `catSpeed`**（衝刺時才甩得開） |
| `sprintCost` / `sprintDuration` | FR-015e | — |
| `cheeseRespawnDelay` / `cheeseCountOnMap` | FR-015j | 場上總量恆定 |
| `droppedCheeseLifetime` | FR-027b | 需夠長，讓老鼠有機會跑回來撿 |
| `maxActiveTraps` | FR-024 | — |
| `trapEscapeDuration` | FR-026 | — |
| `invulnerabilityDuration` | FR-027 | — |
| `banishReturnTime` | SC-006 | 應為單局時長的 8–15% |
| `reconnectGracePeriod` | FR-030 | — |

**必測的不變量**：`mouseBaseSpeed + mouseSpeedBonus < catSpeed < sprintSpeed`。這一行不等式同時編碼了三條規格需求（FR-015b、FR-018、FR-015d），是整個平衡的骨架——用單元測試守住它。
