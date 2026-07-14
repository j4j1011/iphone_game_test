# Implementation Plan: 貓抓老鼠 — 兩層房屋不對稱連線對戰

**Branch**: `001-cat-mouse-house-battle` | **Date**: 2026-07-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-cat-mouse-house-battle/spec.md`

## Summary

一款 iPhone 上的 1v1 不對稱即時對戰遊戲：貓要在主人回家前完成家務並維持整潔，老鼠要搗亂、破壞家務、吃起司加速。兩台 iPhone 透過 **MultipeerConnectivity** 在同一 Wi-Fi／藍牙範圍內直接配對（無伺服器、無帳號），其中一台擔任 **host（權威模擬）**，另一台為 client（送出輸入、接收狀態）。3D 場景與角色以 **SceneKit** 呈現；藏匿機制完全依賴場景幾何的自然遮擋（無人工黑暗）。本機以 JSON 檔保存對局紀錄與設定。

技術路線的核心決策是 **host-authoritative 狀態同步**：所有遊戲規則（抓捕判定、整潔度、起司存量、家務進度）只在 host 上運算，client 只送輸入並對本地角色做預測性移動。這是唯一能保證 FR-004（雙方世界狀態一致）與避免抓捕判定爭議（Edge Case：「網路延遲高時以哪一端為準」）的作法。

## Technical Context

**Language/Version**: Swift 5.10+（或當前最新穩定版）

**Primary Dependencies**: SceneKit（3D 渲染與物理）、MultipeerConnectivity（區域網路 P2P 連線）、GameplayKit（狀態機，選用）。無第三方套件。

**Storage**: 本機 JSON 檔（`JSONEncoder` → App 沙盒 Documents），存對局紀錄與玩家設定；輕量偏好值用 `UserDefaults`。無伺服器、無雲端。

**Testing**: XCTest（單元測試 ＋ UI 測試）

**Target Platform**: iOS（需支援 Metal，iPhone 6s 以上）

**Project Type**: Mobile app（單一 iOS 專案，無後端）

**Performance Goals**: 穩定 60 FPS；P2P 狀態同步的單程延遲目標 < 30ms（Wi-Fi 同網段下的目標值，見下方風險）

**Constraints**:

- 僅限同一 Wi-Fi 網段或藍牙範圍（約 10 公尺）內對戰
- 裝置需支援 Metal
- 無網際網路依賴、無伺服器、無使用者帳號
- 一局 5–10 分鐘（SC-002），過程中不得明顯發燙或耗電異常（SC-007）

**Scale/Scope**: 2 人區域網路即時對戰（1 貓 1 鼠）。範圍：一組 3D 場景（兩層樓房屋 ＋ 柵欄院子 ＋ 街區）、角色移動與狀態同步、抓捕碰撞偵測、家務／搗亂／起司／陷阱系統、視線遮擋、情報提示、計時與結算。

### 已知技術風險（需在 Phase 0 驗證）

| 風險 | 說明 | 處置 |
|------|------|------|
| **SceneKit 已被 Apple 棄用** | Apple 自 WWDC 2025 起將 SceneKit 標記為 deprecated，建議新專案改用 RealityKit。SceneKit 目前仍可運作，但不再獲得新功能，長期維護有風險。 | 已在 research.md 記錄。**依使用者指定仍採用 SceneKit**；若日後要長期維護，需評估遷移 RealityKit 的成本。 |
| **< 30ms 延遲目標偏樂觀** | MultipeerConnectivity 在同一 Wi-Fi 下典型單程延遲約 10–50ms；純藍牙傳輸通常 > 50ms，達不到 30ms。 | 以 Wi-Fi 為主要連線方式；藍牙作為降級選項並放寬延遲預期。透過 client 端預測 ＋ host 校正吸收延遲，讓「感知延遲」而非「實際延遲」成為驗收標準（對應 SC-003）。 |
| **視線遮擋的正確性** | 藏匿機制完全依賴幾何遮擋（FR-033/034）。若鏡頭穿牆或未做遮擋判定，整個機制失效。 | Phase 0 研究 SceneKit 的可見性判定（射線偵測 ＋ 鏡頭碰撞），列為必測項目。 |

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

**狀態：不適用（NON-BLOCKING）**

`.specify/memory/constitution.md` 仍為未填寫的樣板（所有原則皆為 `[PRINCIPLE_N_NAME]` 佔位符），因此沒有可執行的專案層級閘門。

**建議**：若要為此專案建立實質的工程準則（例如「規則邏輯必須與 SceneKit 解耦以便單元測試」），可執行 `/speckit-constitution`。在那之前，本計畫自行採用以下自律原則，並在 Phase 1 設計中落實：

1. **遊戲規則與渲染解耦** — 所有規則邏輯（整潔度、起司存量、抓捕判定、家務進度）放在不依賴 SceneKit 的純 Swift 模型層，才能用 XCTest 直接測試。
2. **Host 為唯一權威** — 規則只在 host 運算，避免雙端各自判定造成分歧。
3. **可測試的驗收條件** — 每條 FR 都應對應到可自動化或可手動重現的驗證步驟。

Post-Phase 1 re-check：見文末「Post-Design Constitution Re-Check」。

## Project Structure

### Documentation (this feature)

```text
specs/001-cat-mouse-house-battle/
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── network-messages.md   # P2P 訊息協定
│   └── game-rules.md         # 規則層的公開介面契約
├── checklists/
│   └── requirements.md  # 規格品質檢查清單
└── tasks.md             # Phase 2 output (/speckit-tasks 產生，非本指令)
```

### Source Code (repository root)

```text
CatMouseHouse/                       # Xcode 專案根目錄
├── CatMouseHouse.xcodeproj
├── CatMouseHouse/
│   ├── App/
│   │   ├── AppDelegate.swift
│   │   └── SceneDelegate.swift
│   ├── GameCore/                    # 純 Swift，不依賴 SceneKit（可單元測試）
│   │   ├── Models/                  # Match, Player, CheeseReserve, Chore, Trap...
│   │   ├── Rules/                   # 整潔度、抓捕判定、勝負結算、起司重生
│   │   ├── StateMachine/            # 老鼠狀態：自由／衝刺／受困／被抓／屋外
│   │   └── Simulation/              # host 端的權威 tick 迴圈
│   ├── Networking/
│   │   ├── PeerSession.swift        # MultipeerConnectivity 封裝
│   │   ├── MessageCodec.swift       # 訊息編碼／解碼
│   │   ├── HostSync.swift           # host：廣播權威狀態
│   │   └── ClientSync.swift         # client：送輸入、收狀態、本地預測與校正
│   ├── Scene/                       # SceneKit 呈現層
│   │   ├── HouseScene.swift         # 兩層樓房屋 ＋ 院子 ＋ 街區
│   │   ├── CharacterNode.swift      # 貓／鼠的 3D 節點與動畫
│   │   ├── VisibilitySystem.swift   # 視線遮擋判定（射線偵測）
│   │   └── CameraController.swift   # 鏡頭跟隨、防穿牆
│   ├── UI/
│   │   ├── Lobby/                   # 附近對局探索、陣營選擇
│   │   ├── HUD/                     # 計時、整潔度、起司存量、情報提示
│   │   └── Result/                  # 結算畫面
│   ├── Persistence/
│   │   └── MatchHistoryStore.swift  # JSON 檔存取
│   └── Resources/
│       ├── Assets.xcassets
│       └── Scenes/                  # .scn 場景檔、模型、貼圖
└── CatMouseHouseTests/
    ├── GameCoreTests/               # 規則層單元測試（不需模擬器 3D）
    ├── NetworkingTests/             # 訊息編解碼、斷線重連
    └── UITests/                     # XCUITest：大廳流程、一局完整流程
```

**Structure Decision**: 單一 iOS 專案（無後端）。關鍵切分是 **`GameCore/` 與 SceneKit 完全解耦**——所有遊戲規則寫成純 Swift，使規則能在 XCTest 中直接驗證，不必啟動 3D 場景。`Scene/` 只負責把 `GameCore` 的狀態畫出來，`Networking/` 只負責搬運狀態。這個切分同時服務於「host 為唯一權威」：host 跑的是 `GameCore/Simulation` 的 tick 迴圈，client 跑的是同一份 `GameCore` 程式碼做本地預測，兩邊規則保證一致。

## Complexity Tracking

> 憲章未定義閘門，故無違規需要辯護。以下記錄兩項刻意接受的技術債，供日後決策參考。

| 決策 | 為何接受 | 被否決的替代方案 |
|------|----------|------------------|
| 採用已棄用的 SceneKit | 使用者明確指定；SceneKit 目前仍可運作，且 API 較 RealityKit 簡單、學習曲線低，適合此規模的專案 | RealityKit（Apple 現行建議）：長期支援較佳，但 API 較新、對純遊戲式的 3D 場景控制較繞路。**若專案要長期維護，建議重新評估。** |
| Host-authoritative 而非 lockstep | 抓捕、陷阱、起司這類判定需要單一裁決者，避免雙端分歧；host 權威實作簡單且容錯性高 | Lockstep 確定性模擬：頻寬更省，但要求兩端浮點運算完全一致，在 SceneKit 物理引擎下難以保證，且斷線恢復複雜 |

## Post-Design Constitution Re-Check

Phase 1 設計完成後複查三項自律原則：

- ✅ **規則與渲染解耦** — `data-model.md` 中的所有實體與規則皆定義為純 Swift 型別，`contracts/game-rules.md` 定義的介面不引用任何 SceneKit 型別。
- ✅ **Host 為唯一權威** — `contracts/network-messages.md` 明確區分 client → host 的 `PlayerInput` 與 host → client 的 `WorldSnapshot`；client 不得自行裁決抓捕或整潔度。
- ✅ **可測試的驗收條件** — `quickstart.md` 為每個 user story 提供可重現的驗證流程。

無違規。可進入 `/speckit-tasks`。
