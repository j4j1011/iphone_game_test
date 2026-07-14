---
description: "Task list for 貓抓老鼠 — 兩層房屋不對稱連線對戰"
---

# Tasks: 貓抓老鼠 — 兩層房屋不對稱連線對戰

**Input**: Design documents from `/specs/001-cat-mouse-house-battle/`

**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md), [data-model.md](./data-model.md), [contracts/](./contracts/)

**Tests**: 包含測試任務。理由：plan.md 的架構決策（`GameCore/` 與 SceneKit 解耦）與 research.md R7 明確要求以 XCTest 覆蓋規則層；`contracts/game-rules.md` 列出 9 條**必須被單元測試守護的不變量**。平衡參數會反覆調整，沒有這層測試就無法安全調參。

**Organization**: 依 user story 分組，每個 story 可獨立實作與驗證。

## Format: `[ID] [P?] [Story] Description`

- **[P]**: 可平行執行（不同檔案、無未完成的相依）
- **[Story]**: 對應 spec.md 的 user story

## Path Conventions

iOS 單一專案（無後端），路徑依 plan.md 的結構決策：

- 規則層（純 Swift，**不得 import SceneKit**）：`CatMouseHouse/CatMouseHouse/GameCore/`
- 網路層：`CatMouseHouse/CatMouseHouse/Networking/`
- 渲染層：`CatMouseHouse/CatMouseHouse/Scene/`
- 測試：`CatMouseHouse/CatMouseHouseTests/`

---

## Phase 1: Setup（專案初始化）

**Purpose**: 建立 Xcode 專案骨架與模組邊界

- [X] T001 建立 Xcode 專案 `CatMouseHouse/CatMouseHouse.xcodeproj`（iOS App，Swift 5.10+，最低版本需支援 Metal / iPhone 6s 以上）
- [X] T002 依 plan.md 建立資料夾結構：`CatMouseHouse/CatMouseHouse/` 下的 `App/`、`GameCore/`、`Networking/`、`Scene/`、`UI/`、`Persistence/`、`Resources/`
- [X] T003 建立測試 target 與資料夾 `CatMouseHouse/CatMouseHouseTests/`，含 `GameCoreTests/`、`NetworkingTests/`、`UITests/` 三個子目錄
- [X] T004 [P] 在 `CatMouseHouse/CatMouseHouse/Info.plist` 設定 MultipeerConnectivity 所需的權限：`NSLocalNetworkUsageDescription` 與 `NSBonjourServices`（缺這兩項連線會直接失敗）
- [X] T005 [P] 設定 SwiftLint 或等效的格式規範設定檔於專案根目錄

**⚠️ 架構守則（貫穿全程）**：`GameCore/` 中的任何檔案 **MUST NOT** `import SceneKit`、`import UIKit` 或 `import MultipeerConnectivity`。這是整個測試策略的前提。

---

## Phase 2: Foundational（阻塞性前置作業）

**Purpose**: 所有 user story 都依賴的核心基礎。完成前無法開始任何 story。

**⚠️ CRITICAL**: 此階段未完成前，不可開始任何 user story

### 規則層基礎型別

- [X] T006 [P] 建立 `GameCore/Models/Faction.swift`：`Faction`（`.cat` / `.mouse`）與 `Position`、`Transform`、`Vector2` 等基礎值型別（皆為 `Codable`）
- [X] T007 [P] 建立 `GameCore/Models/BalanceConfig.swift`：集中所有平衡參數（見 data-model.md 的參數表），含 `catSpeed`、`mouseBaseSpeed`、`mouseSpeedBonus`、`sprintSpeed`、`sprintCost`、`matchDuration`、`tidinessThreshold` 等
- [X] T008 建立 `GameCore/Models/MatchState.swift`：對局的權威狀態聚合根（`matchID`、`phase`、`remainingTime`、`tidiness`、陣營對應、`result`），`Codable`
- [X] T009 建立 `GameCore/Simulation/GameSimulation.swift`：定義 `contracts/game-rules.md` 的 `GameSimulation` 協定（`advance(by:)`、`apply(input:from:)`）與 `GameEvent`、`InputResult` 型別。此時僅需骨架，規則由各 story 填入
- [X] T010 [P] 建立 `GameCore/Models/BalanceConfig+Invariants.swift`：實作速度階層的驗證函式，供測試與啟動時的斷言使用

### 不變量測試（守護整個平衡骨架）

- [X] T011 [P] 在 `CatMouseHouseTests/GameCoreTests/BalanceInvariantTests.swift` 撰寫**不變量 I1** 測試：斷言 `mouseBaseSpeed + mouseSpeedBonus < catSpeed < sprintSpeed`。這一行不等式同時編碼 FR-015b、FR-018、FR-015d，是平衡的骨架——任何調參都不得違反

### 網路層基礎

- [X] T012 [P] 建立 `Networking/MessageCodec.swift`：依 `contracts/network-messages.md` 定義 `PlayerInput`、`WorldSnapshot`、`MatchEvent`、`LobbyMessage` 的 `Codable` 型別與編解碼
- [X] T013 建立 `Networking/PeerSession.swift`：封裝 MultipeerConnectivity（`MCSession`、`MCNearbyServiceAdvertiser`、`MCNearbyServiceBrowser`），提供連線／斷線／收送訊息的介面。傳輸模式依契約：`PlayerInput` 與 `WorldSnapshot` 用 `.unreliable`，`MatchEvent` 與 `LobbyMessage` 用 `.reliable`
- [X] T014 [P] 在 `CatMouseHouseTests/NetworkingTests/MessageCodecTests.swift` 撰寫訊息編解碼的往返測試（encode → decode 後內容不變）

### 渲染層基礎

- [X] T015 建立 `Scene/HouseScene.swift` 與 `Resources/Scenes/house.scn`：**兩層樓**房屋的 3D 場景骨架（一樓、二樓、樓梯、大門、房間隔間）。此階段只需可行走的幾何與碰撞，不需美術完稿
- [X] T016 建立 `Scene/CharacterNode.swift`：貓與老鼠的 3D 節點、移動與碰撞體（貓的體型明顯大於老鼠）
- [X] T017 建立 `Scene/CameraController.swift`：第三人稱跟隨鏡頭，**含防穿牆的碰撞偵測**（鏡頭遇牆自動拉近）。research.md R4 指出鏡頭穿牆會直接破壞後續的藏匿機制，必須在此處先解決

### 觸控操作層（FR-032）

> 放在 Foundational 而非 US1：US1 一開始就需要它，且貓鼠共用同一套輸入層。**沒有這層，遊戲規則再完備也無法操作。**

- [X] T017a [P] 建立 `UI/Controls/TouchInputLayer.swift`：虛擬搖桿（移動）＋ 視角／面朝控制。**面朝方向會影響視線判定（FR-033），不能只做移動**。需支援單手與雙手握持（FR-032）
- [X] T017b 建立 `UI/Controls/ActionButtons.swift`：情境式互動鈕（依站位自動切換：做家務／搗亂／吃起司／進通道／掙脫）＋ 陣營專屬鈕（貓：佈陷阱、丟出去；鼠：衝刺）
- [X] T017c 將觸控輸入映射為 `contracts/network-messages.md` 定義的 `PlayerInput`（`moveDirection`、`facing`、`action`），接上 `ClientSync` 與 `HostSimulation`

**Checkpoint**: 基礎完成——可開始並行實作各 user story

---

## Phase 3: User Story 1 - 一場完整的貓鼠對局（Priority: P1）🎯 MVP

**Goal**: 兩台 iPhone 連上同一場對局、一貓一鼠、計時倒數、老鼠弄亂物品、貓復原物品、計時歸零後依整潔度分出勝負。

**Independent Test**: 兩台實機進入同一場對局，跑完整局，雙方看到一致的結算結果（quickstart V1）。

### 規則層（含測試）

- [X] T018 [P] [US1] 建立 `GameCore/Models/MessableObject.swift`：可破壞物品（`id`、`position`、`isMessy`、`tidinessWeight`）
- [X] T019 [P] [US1] 建立 `GameCore/Models/Cheese.swift`：場上起司（`id`、`position`、`value`）與 `CheeseReserve`（單一資源池：`amount`、`maxAmount`，衍生 `passiveSpeed` 與 `availableSprints`）
- [X] T020 [US1] 實作 `GameCore/Rules/TidinessCalculator.swift`：整潔度計算（FR-008）——`1.0 - (凌亂權重總和 / 全部權重總和)`，範圍恆為 0.0–1.0
- [X] T020a [US1] 實作 `GameCore/Rules/MessRules.swift`：老鼠**搗亂**（FR-014）與貓**復原**（FR-020）的互動規則——互動距離判定、所需時間、`isMessy` 狀態切換。這是遊戲最核心的兩個動作，必須有獨立的規則層實作。host 端驗證，**不信任 client**
- [X] T020b [P] [US1] 在 `CatMouseHouseTests/GameCoreTests/MessRulesTests.swift` 測試：超出互動距離時請求被拒絕；搗亂使整潔度下降、復原使其回升
- [X] T021 [US1] 實作 `GameCore/Rules/CheeseRules.swift`：吃起司增加存量（FR-015a）、存量換算被動速度且**恆低於貓速**（FR-015b，不變量 I2）
- [X] T022 [US1] 實作 `GameCore/Rules/Settlement.swift`：結算（FR-010/012）——計時歸零時，`tidiness >= threshold` 且所有家務 `.done` → 貓勝，否則鼠勝。**起司不得提供任何即時勝利路徑**（不變量 I3）
- [X] T023 [US1] 實作 `GameCore/Simulation/HostSimulation.swift`：host 端的權威 tick 迴圈（`advance(by:)`），推進計時、套用輸入、產生事件
- [X] T024 [P] [US1] 在 `CatMouseHouseTests/GameCoreTests/TidinessTests.swift` 測試整潔度：弄亂使其下降、復原使其回升、恆在 0.0–1.0
- [X] T025 [P] [US1] 在 `CatMouseHouseTests/GameCoreTests/CheeseTests.swift` 測試**不變量 I2 與 I3**：存量拉滿時被動速度仍 < 貓速；吃完全部起司**不觸發**勝利
- [X] T026 [P] [US1] 在 `CatMouseHouseTests/GameCoreTests/SettlementTests.swift` 測試結算：整潔度達標＋家務全完成 → 貓勝；任一未達 → 鼠勝

### 網路層

- [X] T027 [US1] 實作 `Networking/HostSync.swift`：host 以 20–30Hz 廣播 `WorldSnapshot`，關鍵事件走 reliable 的 `MatchEvent`
- [X] T028 [US1] 實作 `Networking/ClientSync.swift`：client 以 30–60Hz 送 `PlayerInput`、接收快照；**本地預測**自身移動 ＋ 依 `lastProcessedInput` 做**平滑校正**；對方角色以插值呈現（research.md R2）
- [X] T029 [US1] 實作大廳配對於 `UI/Lobby/LobbyViewController.swift`：host 廣播服務、client 自動探索附近對局（**不需房間碼**，FR-006a）、陣營選擇（不得重複，FR-003）、雙方就緒後開局（FR-002）。**驗收：從開啟遊戲到進入同一場對局需在 30 秒內完成（SC-001）**
- [X] T030 [US1] 在 `UI/Lobby/` 加入找不到對局時的明確提示（FR-006b：提醒對方也需開啟遊戲、確認 Wi-Fi／藍牙已開啟）

### 呈現層

- [X] T031 [P] [US1] 在 `Scene/HouseScene.swift` 佈置可破壞物品與起司的擺放點，並實作搗亂／復原的視覺狀態切換
- [X] T032 [P] [US1] 實作 `UI/HUD/MatchHUD.swift`：倒數計時、整潔度、起司存量（FR-009、FR-015h——顯示數值但**不得洩漏老鼠位置**）
- [X] T033 [US1] 實作 `UI/Result/ResultViewController.swift`：結算畫面（勝負、最終整潔度、家務完成數、起司吃掉數、被抓次數，FR-012）
- [X] T034 [US1] 串接 `GameCore` ↔ `Networking` ↔ `Scene`：host 跑模擬並廣播，client 套用快照並渲染

### 新手引導（SC-004）

> 這款遊戲的規則（不對稱目標、起司資源池、衝刺取捨、情報提示）比表面看起來複雜得多。SC-004 要求新玩家**不看說明、一局之內**就能理解自己的目標——沒有引導，第一局大概率是茫然的。

- [X] T033a [US1] 建立 `UI/Onboarding/FactionBriefing.swift`：開局前的陣營說明卡（「你是貓：主人回家前把家整理好」／「你是老鼠：把家弄亂」＋ 各自的勝利條件）
- [X] T033b [US1] 在 `UI/HUD/MatchHUD.swift` 常駐顯示自己陣營的目標摘要，讓玩家隨時知道現在該做什麼
- [X] T033c [US1] 加入**情境式首次提示**：第一次被抓時說明「你的起司掉在原地了」；第一次存量見底時說明「衝刺需要起司」。複雜的規則在玩家第一次撞到時才教，而不是一次灌完

**Checkpoint**: US1 完成——遊戲已可完整對戰一局並分出勝負。**這就是 MVP。**

---

## Phase 4: User Story 2 - 貓的家務清單與老鼠的破壞（Priority: P2）

**Goal**: 貓完成家務（需持續互動）、老鼠破壞已完成的家務，形成拉鋸。

**Independent Test**: 貓完成一項家務 → 老鼠破壞它 → 貓重做，雙方進度一致（quickstart V2）。

- [ ] T035 [P] [US2] 建立 `GameCore/Models/Chore.swift`：家務（`kind`、`position`、`progress`、`state`：`.todo`/`.inProgress`/`.done`/`.ruined`）
- [ ] T036 [US2] 實作 `GameCore/Rules/ChoreRules.swift`：定點持續互動累積進度（FR-022）；**進度被打斷時保留已累積的部分**（FR-023，不變量 I8）；老鼠可破壞 `.done` 的家務使其變 `.ruined`（FR-016）
- [ ] T037 [US2] 將家務狀態納入整潔度計算（`GameCore/Rules/TidinessCalculator.swift`）：`.ruined` 的家務計入凌亂權重
- [ ] T038 [US2] 在 `GameCore/Simulation/HostSimulation.swift` 加入每局隨機指派家務目標（FR-021，至少含折被子、晒衣服類型）
- [ ] T039 [P] [US2] 在 `CatMouseHouseTests/GameCoreTests/ChoreTests.swift` 測試**不變量 I8**：進度被打斷後不歸零、可續做；破壞已完成的家務使整潔度下降
- [ ] T040 [P] [US2] 在 `Scene/HouseScene.swift` 佈置家務點與其視覺狀態（未完成／進行中／已完成／被破壞）
- [ ] T041 [US2] 在 `UI/HUD/MatchHUD.swift` 加入貓的家務清單與進度條（FR-021）

**Checkpoint**: US1 ＋ US2 皆可獨立運作

---

## Phase 5: User Story 6 - 自然遮擋的視線與情報提示（Priority: P2）

**Goal**: 牆壁、家具、樓板自然擋住視線（無人工黑暗）；貓在陷阱觸發／家務被破壞時收到**含地點的提示**。

**Independent Test**: 貓鼠分處不同房間互相看不見；老鼠破壞家務後貓收到地點提示（quickstart V6、V7）。

> **為何 P2 高於陷阱與街區**：這是「貓比老鼠快卻仍抓不到牠」的唯一解釋——**貓找不到老鼠**。沒有它，整個追逐張力不成立。

- [ ] T042 [US6] 實作 `Scene/VisibilitySystem.swift`：以 SceneKit 射線偵測（`hitTestWithSegment`）判定對方角色是否被牆／家具／樓板遮擋；被遮擋則 `isHidden = true`（FR-033/034）
- [ ] T043 [US6] 在 `Scene/VisibilitySystem.swift` 加入**遲滯處理**（hysteresis）：失去視線後延遲約 0.2 秒才隱藏，避免老鼠在遮蔽物邊緣進出時角色顯示快速閃爍（research.md R4）
- [ ] T044 [P] [US6] 在 `Resources/Scenes/house.scn` 佈置大型家具作為**遮蔽物**（FR-033b），並確認房屋格局有足夠的視線阻隔——**不得出現能一眼望穿整層樓的開放格局**（FR-033a）
- [ ] T045 [P] [US6] 確認樓板為實體幾何，能自然遮擋跨樓層的視線
- [ ] T046 [P] [US6] 建立 `GameCore/Models/Alert.swift`：情報提示（`kind`：`.trapTriggered` / `.choreRuined`、`position`、`timestamp`）
- [ ] T047 [US6] 在 `GameCore/Rules/AlertRules.swift` 實作提示產生規則：**只有**陷阱觸發與家務被破壞會產生 Alert（FR-035/036）；**老鼠的移動、吃起司、弄亂一般物品 MUST NOT 產生 Alert**（FR-037，不變量 I6）
- [ ] T048 [P] [US6] 在 `CatMouseHouseTests/GameCoreTests/AlertTests.swift` 測試**不變量 I6**：老鼠單純移動不產生任何 Alert。此測試若失守，老鼠的潛行機制就完全失去意義
- [ ] T049 [US6] 在 `UI/HUD/AlertOverlay.swift` 呈現含地點的提示給貓（可為方位指示或地圖標記），並處理短時間內連續觸發的去重／節流（避免洗版）
- [ ] T050 [US6] 確保 `WorldSnapshot` 雖含對方座標，但**呈現層必須經過遮擋過濾**（FR-004a）——座標傳輸與視覺可見性是兩回事
- [ ] T050a [US6] **HUD 洩漏審查**（FR-034a）：逐一檢查所有 HUD 元素，確認沒有任何常駐指示（小地圖標記、樓層指示器、方位箭頭）洩漏對方的**即時位置**。特別檢查 T049 的情報提示標記（只能顯示「事發地點」，不得追蹤老鼠當下的位置）與 T077 的「老鼠在屋外」顯示是否踩線
- [ ] T050b [P] [US6] 在 `CatMouseHouseTests/GameCoreTests/InfoLeakTests.swift` 加入 FR-034a 的守護測試：餵給 UI 的資料來源不得包含對方的即時座標

**Checkpoint**: 藏匿與情報戰成立，遊戲張力完整

---

## Phase 6: User Story 3 - 追捕、陷阱、衝刺與長跑回家（Priority: P3）

**Goal**: 貓碰觸即可抓住老鼠；老鼠靠衝刺（消耗起司存量）逃脫；被抓時存量掉落原地；貓可把老鼠丟出門。

**Independent Test**: 貓追上抓住 → 老鼠改用衝刺甩開 → 存量耗盡被陷阱困住並丟出屋外（quickstart V3、V4）。

### 老鼠狀態機與抓捕（規則層）

- [ ] T051 [US3] 實作 `GameCore/StateMachine/MouseStateMachine.swift`：老鼠狀態機（`.free` / `.sprinting` / `.trapped` / `.invulnerable` / `.caught` / `.banished`）與其轉移規則（見 data-model.md 的狀態圖）
- [ ] T052 [US3] 實作 `GameCore/Rules/CatchRules.swift`：貓**碰觸即可抓住** `.free` 與 `.trapped` 的老鼠（FR-025）；**MUST NOT** 抓住 `.sprinting` 或 `.invulnerable` 的老鼠（FR-025a，不變量 I4）
- [ ] T053 [US3] 在 `GameCore/Rules/CheeseRules.swift` 實作**緊急衝刺**：速度短暫**超過貓速**（FR-015d）；扣除存量（FR-015e）；因共用資源池，**衝刺後被動速度必然下降**（FR-015f，不變量 I2）；存量不足時拒絕發動（FR-015i）
- [ ] T054 [US3] 實作**被抓即掉落存量**於 `GameCore/Rules/CatchRules.swift`：老鼠進入 `.caught` 時存量歸零，並在被抓位置生成等量的 `DroppedCheese`（FR-027a，不變量 I5——掉落量必須等於歸零前的量，不得憑空消失）。邊界情況：老鼠二度被抓時，場上**可同時存在多堆**掉落物；貓**不可銷毀或撿走**掉落的起司，只能守著
- [ ] T055 [P] [US3] 建立 `GameCore/Models/DroppedCheese.swift`：掉落的存量包（`position`、`amount`、`expiresAt`），停留足夠時間讓老鼠有機會回來撿（FR-027b）
- [ ] T056 [US3] 實作 `GameCore/Rules/CheeseRespawn.swift`：起司被吃掉後延遲**於另一個位置重生**，維持場上總量恆定（FR-015j）；重生位置**不得與被吃掉的位置相同**（FR-015k，不變量 I9）。重生點需**排除貓當前位置附近**，避免老鼠實際上拿不到那份補給
- [ ] T056a [US3] 起司重生的**視聽提示**（FR-015l）：新起司出現時雙方都能察覺——老鼠才知道去補給，貓才知道去埋伏。沒有提示的話，重生機制等於半個隱形機制

### 陷阱與放逐

- [ ] T057 [P] [US3] 建立 `GameCore/Models/Trap.swift`：陷阱（`kind`、`position`、`isTriggered`）
- [ ] T058 [US3] 實作 `GameCore/Rules/TrapRules.swift`：貓佈置陷阱且**同時在場數量有上限**（FR-024）；老鼠踩中進入 `.trapped`（FR-026）；可掙脫，掙脫後獲得短暫無敵並消耗該陷阱（FR-027）
- [ ] T059 [US3] 實作 `GameCore/Rules/BanishRules.swift`：**僅負責「貓在大門丟出老鼠」**（FR-028）——老鼠進入 `.banished` 並決定街區的落點（FR-029）。街區內的移動與回家判定屬於 US5（T075），**不在此檔案中實作**

### 測試

- [ ] T060 [P] [US3] 在 `CatMouseHouseTests/GameCoreTests/CatchTests.swift` 測試**不變量 I4**：衝刺中與無敵中的老鼠**不可被抓**；`.free` 與 `.trapped` 的可被抓
- [ ] T061 [P] [US3] 在 `CatMouseHouseTests/GameCoreTests/SprintTests.swift` 測試衝刺：速度超過貓速；扣存量後**被動速度隨之下降**；存量不足時拒絕發動
- [ ] T062 [P] [US3] 在 `CatMouseHouseTests/GameCoreTests/DroppedCheeseTests.swift` 測試**不變量 I5**：被抓時存量歸零且掉落等量起司（守恆）
- [ ] T063 [P] [US3] 在 `CatMouseHouseTests/GameCoreTests/CheeseRespawnTests.swift` 測試**不變量 I9**：起司重生於**不同**位置、場上總量恆定
- [ ] T064 [P] [US3] 在 `CatMouseHouseTests/GameCoreTests/MouseStateMachineTests.swift` 測試狀態機的所有合法與非法轉移

### 呈現層

- [ ] T065 [US3] 在 `Scene/CharacterNode.swift` 實作抓捕的碰撞偵測與「被提著」的視覺表現
- [ ] T066 [P] [US3] 在 `UI/HUD/MatchHUD.swift` 加入衝刺按鈕與可用次數顯示（FR-015f）、掉落起司的位置標示（FR-027c，雙方皆可見）

**Checkpoint**: 核心對抗迴圈完整——追、逃、抓、丟

---

## Phase 7: User Story 4 - 老鼠專屬通道與兩層樓的垂直不對稱（Priority: P3）

**Goal**: 老鼠可鑽通道與跨樓層捷徑；貓被阻擋，只能走樓梯。

**Independent Test**: 老鼠從一樓鼠洞鑽入、二樓出來；貓進不去、只能繞樓梯（quickstart V5）。

- [ ] T067 [P] [US4] 建立 `GameCore/Models/MousePassage.swift`：通道（`entrance`、`exit`、`isCrossFloor`）
- [ ] T068 [US4] 實作 `GameCore/Rules/PassageRules.swift`：通行權限（不變量 I7）——樓梯貓鼠皆可；**老鼠通道、跨樓層捷徑、柵欄破口、屋外街區：貓一律不可通行**（FR-017、FR-019、FR-019a、FR-029d）
- [ ] T069 [US4] 在 `Scene/HouseScene.swift` 以**碰撞層（collision bitmask）** 實作阻擋：鼠洞觸發區只對老鼠的碰撞類別有反應；貓嘗試進入時給出「體型過大」的明確回饋（FR-019）
- [ ] T070 [US4] 實作通道移動於 `Scene/CharacterNode.swift`：老鼠進入後沿**預定路徑節點（waypoint）** 移動至出口，**保留通過時間**（research.md R5——不可做成瞬間傳送，否則貓失去在出口埋伏的機會，違反 US4 場景 5）
- [ ] T071 [P] [US4] 在 `Resources/Scenes/house.scn` 佈置鼠洞入口／出口與跨樓層捷徑（牆縫、水管，連通一樓與二樓）
- [ ] T072 [P] [US4] 在 `CatMouseHouseTests/GameCoreTests/PassageTests.swift` 測試**不變量 I7**：貓在所有老鼠專屬路徑上皆被拒絕

**Checkpoint**: 垂直不對稱成立——貓的速度優勢被老鼠的地形優勢抵銷

---

## Phase 8: User Story 5 - 圍牆外的街區與繞路回家（Priority: P3）

**Goal**: 老鼠被丟出後落在柵欄外的街區，自行操作找路回家（多條路徑，各有取捨）。

**Independent Test**: 老鼠從放逐點繞過柵欄回到屋內，全程可操作；貓看得到「老鼠仍在屋外」（quickstart V4 後半）。

- [ ] T073 [P] [US5] 建立 `Resources/Scenes/street.scn`：柵欄院子 ＋ 街區。規模明顯小於房子，只服務「找路回家」這一個用途
- [ ] T074 [US5] 在街區佈置**多於一條**回家路徑（FR-029b）：柵欄破口（近路，較難找）、水溝／排水管、繞遠路到大門。不同路徑**必須有不同的耗時或風險取捨**（FR-029c）
- [ ] T075 [US5] 實作 `GameCore/Rules/StreetNavigation.swift`（**新檔案，不動 T059 的 `BanishRules.swift`**）：街區內的移動、路徑選擇、回到屋內的判定。老鼠在街區**完整可操控**（不得是過場動畫或被動計時，FR-029a）；回到屋內後恢復完整能力並獲得短暫無敵
- [ ] T076 [US5] 確保**貓不得離開房子**進入街區（FR-029d）——街區為老鼠專屬區域
- [ ] T077 [P] [US5] 在 `UI/HUD/MatchHUD.swift` 顯示「老鼠仍在屋外」的狀態給貓（FR-029e），讓貓知道自己還有多少無干擾的工作時間
- [ ] T078 [US5] 調校 `banishReturnTime`：回家時間需落在單局時長的 **8–15%**（SC-006），且走破口應明顯快過繞大門

**Checkpoint**: 全部 user story 皆可獨立運作

---

## Phase 9: Polish & Cross-Cutting Concerns

### 韌性與斷線處理（FR-030/031）

- [ ] T079 實作重連寬限期於 `Networking/PeerSession.swift`：client 斷線時 host 暫停模擬並等待；逾時則結束對局並告知原因（**不得計為對手正常獲勝**，FR-030）
- [ ] T080 處理 **host 斷線**：權威狀態隨之消失，對局無法繼續 → 乾淨結束並告知 client
- [ ] T081 處理老鼠在 `.caught` 狀態時貓斷線的邊界情況：**老鼠不得永久卡在被抓狀態**（spec Edge Case）
- [ ] T082 實作背景／前景切換的重新同步（FR-031）：App 回到前景時向 host 索取完整 `WorldSnapshot`
- [ ] T083 [P] 實作連線品質不佳的明確提示（FR-005）——不得靜默失去同步
- [ ] T084 [P] 在 `CatMouseHouseTests/NetworkingTests/ResilienceTests.swift` 測試斷線與重連的狀態處理

### 儲存

- [ ] T085 [P] 實作 `Persistence/MatchHistoryStore.swift`：以 `JSONEncoder` 將對局紀錄（勝負、時長、整潔度、被抓次數）寫入 App 沙盒的 `.json` 檔；玩家偏好用 `UserDefaults`

### 反消極遊玩（spec Edge Cases）

- [ ] T086 處理老鼠躲在鼠洞或街區內消極拖時間的情況：評估是否需要驅趕機制或提示，避免貓因老鼠不現身而「免費獲勝」

### 平衡與效能

- [ ] T087 依 SC-005 調校平衡：雙方水準相當時，貓與鼠的勝率差距需在 **10 個百分點以內**。一併觀察 **host 玩家是否因零延遲而享有勝率優勢**；若差異顯著，考慮對 host 的輸入加入等量的人工延遲來拉平（research.md R3）
- [ ] T087a 於實機測試中量測 **SC-008**（雙方閒置時間佔比 < 10%）與 **SC-010**（貓收到情報提示後，50% 以上的機會能在老鼠離開前趕到並產生互動）。若不達標，調整家務密度與提示的即時性
- [ ] T088 依 SC-009 調校關卡格局：貓能看見老鼠的時間佔比應**低於 40%**。若過高，需調整隔間與家具配置（這是 3D 自然遮擋取代人工黑暗後，平衡的主要施力點）
- [ ] T089 依 SC-011 調校起司節奏：一局中老鼠平均耗盡並回補存量至少 2 次
- [ ] T090 [P] 效能驗證：以 Instruments 確認穩定 **60 FPS**，且一局（5–10 分鐘）不造成明顯發燙或耗電異常（SC-007）
- [ ] T091 [P] 量測 P2P 延遲並顯示於除錯 HUD。**注意**：< 30ms 是 Wi-Fi 下的目標值，**純藍牙達不到**（research.md R2）——實際驗收依 SC-003 的感知同步品質（不得出現物品跳回原位或角色瞬移）

### 最終驗證

- [ ] T092 在**兩台實體 iPhone** 上執行 `quickstart.md` 的全部 8 個驗證情境（V1–V8）。**模擬器不足以驗證連線功能**
- [ ] T092a **新手可用性測試**（SC-004）：找 5 位沒玩過的玩家各打一局，驗證至少 **80% 能在賽後正確說出自己陣營的勝利條件**。不達標則加強 T033a–c 的引導
- [ ] T093 [P] 執行完整測試套件並確認 `contracts/game-rules.md` 的 **9 條不變量**全數有測試守護且通過

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup（Phase 1）**：無相依，可立即開始
- **Foundational（Phase 2）**：依賴 Setup。**阻塞所有 user story**
- **US1（Phase 3）**：依賴 Foundational。**MVP，其他 story 的整合基礎**
- **US2（Phase 4）**、**US6（Phase 5）**：依賴 Foundational。可與 US1 平行開發，但需 US1 的對局迴圈才能端到端驗證
- **US3（Phase 6）**：依賴 Foundational ＋ US1（需要起司存量與對局迴圈）
- **US4（Phase 7）**：依賴 Foundational。**US3 完成後才能驗證「貓在通道出口埋伏抓老鼠」**
- **US5（Phase 8）**：**依賴 US3**——放逐流程是被抓之後才發生的，沒有抓捕就無從驗證
- **Polish（Phase 9）**：依賴所有欲交付的 story

### 關鍵相依鏈

```
Setup → Foundational → US1（MVP）
                        ├→ US2（家務拉鋸）
                        ├→ US6（視線與情報）← 讓追逐真正成立
                        └→ US3（追捕與衝刺）
                             ├→ US4（通道埋伏可驗證）
                             └→ US5（放逐與回家）← 必須先有抓捕
```

### Parallel Opportunities

- Phase 1 中 T004、T005 可平行
- Phase 2 中 T006、T007、T010、T011、T012、T014 可平行（不同檔案）
- Phase 2 完成後，US1／US2／US6 可由不同人平行開發
- 各 story 內標記 [P] 的測試與模型任務可平行
- 場景美術（`.scn` 檔）與規則層可全程平行——這是本專案最大的平行空間

---

## Parallel Example: User Story 1

```bash
# 模型可平行建立：
Task: "建立 GameCore/Models/MessableObject.swift"   # T018
Task: "建立 GameCore/Models/Cheese.swift"           # T019

# 規則實作完成後，測試可平行撰寫：
Task: "TidinessTests.swift"    # T024
Task: "CheeseTests.swift"      # T025
Task: "SettlementTests.swift"  # T026
```

---

## Implementation Strategy

### MVP First（僅 User Story 1）

1. Phase 1: Setup
2. Phase 2: Foundational（**關鍵——阻塞全部**）
3. Phase 3: User Story 1
4. **停下來驗證**：兩台實機跑完一整局，雙方結算一致（quickstart V1）
5. 此時已是一款**可玩、可對戰、能分勝負**的遊戲

### Incremental Delivery

1. Setup ＋ Foundational → 基礎就緒
2. ＋ US1 → **MVP**：完整對局迴圈
3. ＋ US2 → 家務拉鋸，貓不能只顧著追
4. ＋ US6 → **視線遮擋與情報提示**：遊戲從追逐變成捉迷藏（張力的核心）
5. ＋ US3 → 追捕、衝刺、陷阱：核心對抗完整
6. ＋ US4 → 垂直不對稱：老鼠的地形優勢
7. ＋ US5 → 街區找路回家：被抓的代價變成一段小關卡

### 建議的實作順序理由

雖然 US3（P3）在優先度上低於 US6（P2），但**US6 若沒有 US3 的抓捕，貓找到老鼠也無事可做**。若人力有限，建議依 `US1 → US6 → US3 → US2 → US4 → US5` 實作，讓核心的「找不到 → 找到 → 抓」迴圈最早成形。

---

## Notes

- **架構鐵則**：`GameCore/` 不得 import SceneKit／UIKit／MultipeerConnectivity。這是全部規則測試能快速執行的前提，也是未來若要從已棄用的 SceneKit 遷移至 RealityKit 時的保險
- **Host 為唯一權威**：client 不得自行裁決抓捕、整潔度或起司；一切以 host 的模擬為準
- **9 條不變量**（`contracts/game-rules.md`）是調平衡時的安全網。每次改 `BalanceConfig` 的數值，第一件事就是跑 `GameCoreTests`
- **連線功能必須用兩台實體 iPhone 驗證**——模擬器對 MultipeerConnectivity 的支援不可靠
- [P] 任務 = 不同檔案、無相依
- 可在任一 Checkpoint 停下來獨立驗證該 story

## 修訂紀錄

**2026-07-14（`/speckit-analyze` 後的補正）**：新增 12 個任務，修正 2 項衝突。

| 問題 | 處置 |
|------|------|
| **觸控操作完全沒有任務**（FR-032）——規則再完備也無法操作 | 新增 T017a–c 於 Foundational |
| **沒有新手引導**（SC-004）——規則複雜，新玩家第一局會茫然 | 新增 T033a–c（US1）與 T092a（可用性測試） |
| 搗亂／復原缺專屬規則任務（FR-014／FR-020） | 新增 T020a、T020b（US1） |
| T059 與 T075 **寫同一個檔案**，平行開發會衝突 | T059 只做「丟出門」；T075 改用新檔 `StreetNavigation.swift` |
| 起司重生無提示（FR-015l） | 新增 T056a |
| 無人守護「不得洩漏對方位置」（FR-034a） | 新增 T050a、T050b |
| SC-001／008／010 無驗證任務 | T029 補驗收；新增 T087a |
| host 零延遲的公平性未追蹤 | 併入 T087 |
| 三個邊界情況未指派 | 併入 T054、T056 的任務描述 |

**wallhack 決策已確認接受**（2026-07-14）：client 持有對手座標、由呈現層做遮擋隱藏。見 `contracts/network-messages.md`。

**2026-07-14（`/speckit-implement` Phase 1–3 完成）**：Setup、Foundational 與 US1（MVP）共 42 個任務已實作。兩項因開發環境（Linux，無 Xcode）的實作方式調整：

- **T001**：`.xcodeproj` 為複雜二進位格式，改以 **XcodeGen 的 `project.yml`** 定義專案（含 T004 的 Info.plist 權限鍵）。在 Mac 上執行 `brew install xcodegen && xcodegen generate` 即產出 `.xcodeproj`。
- **T015**：`.scn` 為二進位格式無法手寫，房屋幾何改為**從 `GameCore/Models/WorldLayout.swift` 程式化建構**——單一資料來源同時供規則層碰撞與 SceneKit 渲染使用，比美術檔更利於測試；美術可後續逐節點替換。

**程式碼尚未編譯驗證**（本環境無 Swift 工具鏈）。在 Mac 上的第一步：`xcodegen generate` → 跑 `GameCoreTests`。
