# Contract: 遊戲規則層（GameCore）公開介面

**Date**: 2026-07-14 | **Plan**: [../plan.md](../plan.md)

## 設計約束

`GameCore` **MUST NOT** 引用 SceneKit、UIKit 或 MultipeerConnectivity 的任何型別。它是一個純 Swift 的、可獨立測試的規則引擎。

**理由**：規則是最容易出錯、也最需要反覆調平衡的部分。把它與渲染／網路隔離，就能用快速的單元測試覆蓋，不必啟動模擬器或 3D 場景。這也讓未來若要從（已棄用的）SceneKit 遷移至 RealityKit，**不需改動任何規則程式碼**。

---

## 主要介面

### `GameSimulation`（host 端的權威模擬）

```
protocol GameSimulation {
    var state: MatchState { get }

    /// 推進模擬一個時間步。host 每幀呼叫。
    /// 回傳這個 tick 內發生的事件（供廣播）。
    mutating func advance(by delta: TimeInterval) -> [GameEvent]

    /// 套用一名玩家的輸入。回傳該輸入是否被接受。
    /// 拒絕的原因例如：不在互動範圍內、起司存量不足以衝刺、陷阱已達上限。
    mutating func apply(input: PlayerInput, from faction: Faction) -> InputResult
}
```

**契約**：

- `advance` 是**確定性**的：相同的 `state` ＋ 相同的 `delta` ＋ 相同的輸入序列 → 相同的結果。這讓規則可被精確測試。
- `apply` **絕不信任 client**。所有前置條件（距離、存量、上限）都在此驗證。

### `MatchState`

`data-model.md` 中所有實體的聚合根。`Codable`，可完整序列化為 `WorldSnapshot`。

---

## 必須被守護的規則不變量

以下每一條都應有對應的單元測試。它們是規格中最容易在實作或調平衡時被不小心破壞的部分。

### I1. 速度階層（FR-015b, FR-018, FR-015d）

```
mouseBaseSpeed + mouseSpeedBonus < catSpeed < sprintSpeed
```

- 老鼠**無論吃多少起司**，被動速度永遠低於貓。
- 只有**衝刺**時老鼠才快過貓，而衝刺要花錢（存量）。
- **這一行不等式是整個平衡的骨架。** 任何調參都不得違反它。

### I2. 起司是單一資源池（FR-015e/f）

- 被動速度與衝刺次數**都**由 `CheeseReserve.amount` 推導。
- 衝刺扣除存量 → **被動速度必然隨之下降**。不得出現「衝刺不影響被動速度」的實作。

### I3. 起司不是勝利條件（FR-011）

- 吃完場上所有起司 **MUST NOT** 觸發任何形式的勝利或對局結束。
- 勝負只在計時歸零時，依整潔度與家務完成度判定。

### I4. 抓捕的合法性（FR-025, FR-025a）

- 貓的接觸可抓住 `.free` 與 `.trapped` 狀態的老鼠。
- 貓的接觸 **MUST NOT** 抓住 `.sprinting` 或 `.invulnerable` 狀態的老鼠。
- 貓 **MUST NOT** 在老鼠處於 `.banished`（屋外）時抓到牠——貓不能出門（FR-029d）。

### I5. 被抓即掉落全部存量（FR-027a）

- 老鼠進入 `.caught` 時，`CheeseReserve.amount` **歸零**，且必須在被抓位置生成一個等量的 `DroppedCheese`。
- 存量不得憑空消失（掉落的量 == 歸零前的量）。

### I6. 情報提示的來源限制（FR-037）

- `Alert` **只能**由兩種事件產生：陷阱被觸發、已完成的家務被破壞。
- 老鼠的移動、吃起司、弄亂一般物品 **MUST NOT** 產生 `Alert`。
- **這條若被破壞，老鼠的潛行機制就沒有意義了。**

### I7. 通行權限（FR-017, FR-019, FR-019a, FR-029d）

| 路徑 | 貓 | 鼠 |
|------|----|----|
| 樓梯 | ✅ | ✅ |
| 老鼠通道（同層） | ❌ | ✅ |
| 跨樓層捷徑 | ❌ | ✅ |
| 柵欄破口 | ❌ | ✅ |
| 屋外街區 | ❌ | ✅ |

### I8. 家務進度不歸零（FR-023）

- 貓的家務進度被打斷時，**保留已累積的進度**。不得重置為 0。

### I9. 起司總量恆定（FR-015j/k）

- 起司被吃掉後，經過延遲必在**另一個位置**重生，使場上起司數維持 `cheeseCountOnMap`。
- 重生位置 **MUST NOT** 與剛被吃掉的位置相同。

---

## 整潔度計算（FR-008）

```
tidiness = 1.0 - (Σ 凌亂物品的 tidinessWeight + Σ .ruined 家務的 weight)
                 / (Σ 全部物品的 tidinessWeight + Σ 全部家務的 weight)
```

- 範圍恆為 0.0–1.0。
- 老鼠搗亂／破壞家務 → 下降。貓復原物品／完成家務 → 回升。
- 貓的勝利門檻為 `tidiness >= tidinessThreshold` **且** 所有家務為 `.done`（FR-010）。

---

## 結算（FR-010, FR-012）

```
func settle(state: MatchState) -> MatchResult
```

計時歸零時呼叫。回傳勝方與統計數據：最終整潔度、家務完成數、起司吃掉數、老鼠被抓次數。

**規則**：`tidiness >= threshold` **且** 所有家務 `.done` → 貓勝；否則 → 鼠勝。

**邊界情況（來自 spec Edge Cases）**：計時歸零時老鼠仍在屋外（`.banished`）— 照常結算，老鼠人在哪裡不影響勝負判定（房子的狀態才是唯一依據）。
