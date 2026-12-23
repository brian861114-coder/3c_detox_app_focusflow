# FocusFlow 修改紀錄 (Changelog)

---

## 2026-12-23 — 2.3.0

- 排程有自己的番茄鐘開關，預設關閉；排程開始時不再自動播音樂。
- 忘記密碼可等 24 小時後重設。
- 上鎖期間，改手機時間或時區不會提早解鎖。
- 排程開始前 10 分鐘和 1 分鐘各通知一次；無障礙被關閉時也會通知。
- 設定可備份成檔案並還原（不含密碼）。
- 封鎖畫面顯示是哪份名單或排程擋的，也能放一句給自己的話。
- 下拉快速設定可加「開始專注」和「整機鎖定」按鈕。
- 全天封鎖的名單可限制每日打開次數。
- 「隨時封鎖」改名「全天封鎖」並加上說明，避免和排程混淆。
- 內建中文字型，修正部分手機顯示成細明體。

---

## 2026-12-23 — 2.2.1

- 可以編輯既有排程：點排程卡片或「編輯」。正在執行的排程要先通過解鎖。

---

## 2026-12-23 — 2.2.0

- 新增「整機鎖定」：只能開允許的 App；電話、鬧鐘、桌面、輸入法永遠可用。專注與排程都能選。
- 新的小綠葉圖示（Codex 繪製，原始檔在 `assets/icon_source/`）。
- 移除統計頁，也不再記錄專注次數與分鐘；舊紀錄留在手機上，沒有刪除。

---

## 2026-12-23 — 2.1.0：Apple 風格介面

- 介面改為 iOS 樣式：分組卡片、大標題、系統色圖示、圓環計時、滾輪選時間；封鎖畫面同步更新。
- 顏色固定代表一個意思：藍＝時間、紅＝封鎖與刪除、靛＝上鎖、粉＝聲音、綠＝開啟、橘＝注意。
- 專注時間上限改為 23:59:59（滾輪的上限）。

---

## 2026-12-23 — 2.0.0：網站封鎖、多種解鎖方式、重構與新介面

**新增**
- 封鎖網站與網址關鍵字、成人網站開關、常用論壇快速加入。
- 名單可設為「隨時封鎖」，並設定每日可用分鐘數。
- 解鎖方式：隨時、等待、隨機文字、密碼、時間到才解鎖；專注、排程、名單各自設定。
- 上鎖時可防止關閉或移除 App（預設關閉）。
- 排程與專注改由 Android 端獨立判斷，App 沒開也會生效。

- `SIMULATOR.html`：在電腦上試用介面與封鎖規則。

**改變**
- 主畫面改為底部四個分頁；語言與權限移到「設定」。
- 專注時間可超過 99 分鐘。
- 編輯排程使用中的名單不再停用該排程，改為立即套用；刪除名單才會停用。
- 排程啟動的專注在休息時也要通過解鎖才能結束（原本可直接放棄，但會立刻重新開始）。
- 專注進行中加進名單的項目立即生效。
- 番茄鐘的休息時間算在排程時段內，排程準時結束（原本會往後延）。

**修正**
- 封鎖名單頁的標題與新增按鈕顯示翻譯代碼。

---

## 2026-03-12 — 排程功能大幅強化

### 一、排程頁面新增封鎖名單選擇功能

**修改檔案：**
- `lib/models/schedule.dart`
- `lib/providers/language_provider.dart`
- `lib/screens/schedule_screen.dart`

**修改內容：**
1. `FocusSchedule` 模型新增 `blockListId` 欄位（可選，nullable）  
   - 若為 `null`，代表使用當前活躍的封鎖名單（向後相容舊資料）
2. 排程建立表單底部新增「封鎖名單」下拉選單  
   - 可選擇「預設（當前使用中）」或任何已建立的封鎖名單
3. 排程列表中，每筆排程下方顯示所關聯的封鎖名單名稱（帶 🚫 圖示）
4. 新增翻譯 key：`block_list`、`default_list`（支援 EN / 中文 / 日文）

---

### 二、排程啟用/停用開關

**修改檔案：**
- `lib/models/schedule.dart`
- `lib/providers/schedule_provider.dart`
- `lib/screens/schedule_screen.dart`

**修改內容：**
1. `FocusSchedule` 模型新增 `isEnabled` 欄位（預設 `true`）和 `blockListChanged` 欄位（預設 `false`）
2. 新增 `copyWith()` 方法，方便更新不可變物件的個別欄位
3. `ScheduleProvider` 新增方法：
   - `toggleScheduleEnabled(id)` — 切換排程啟用/停用
   - `clearBlockListChangedFlag(id)` — 清除封鎖名單變動警告
4. Schedule 頁面每筆排程右側加入 **Switch 開關**
   - 停用的排程：文字變淡、加刪除線、顯示「已停用」標籤
   - 重新啟用時自動清除警告標記
5. `isCurrentlyInScheduledFocus()` 加入 `isEnabled` 判斷，停用的排程不會觸發專注模式

---

### 三、刪除/修改封鎖名單時的保護機制

**修改檔案：**
- `lib/providers/schedule_provider.dart`
- `lib/providers/language_provider.dart`
- `lib/screens/block_list_db_screen.dart`
- `lib/screens/schedule_screen.dart`

**修改內容：**
1. `ScheduleProvider` 新增方法：
   - `getSchedulesUsingBlockList(blockListId)` — 查詢使用特定封鎖名單的排程
   - `onBlockListChanged(blockListId)` — 自動停用受影響的排程並標記 `blockListChanged = true`
2. `BlockListDbScreen` 新增 `_confirmBlockListAction()` 方法：
   - 刪除、編輯、點擊進入編輯三個入口都有保護
   - 跳出紅色警告對話框，列出所有受影響的排程時間
   - 使用者必須點擊「確認」才能繼續
   - 確認後自動停用相關排程
3. Schedule 頁面：
   - 當排程的封鎖名單被刪除/修改後，名稱變紅、旁邊出現 **紅色驚嘆號** ⚠️
   - 排程卡片邊框變紅色
4. 封鎖名單管理頁面：被排程使用中的名單旁顯示小日曆圖示 📅
5. 新增翻譯 key：`blocklist_in_use_warning`、`blocklist_in_use_desc`、`schedule_disabled`、`blocklist_changed_hint`（三語支援）

---

### 四、排程觸發邏輯優化：自動套用指定封鎖名單

**修改檔案：**
- `lib/providers/schedule_provider.dart`
- `lib/providers/focus_provider.dart`
- `lib/main.dart`

**修改內容：**
1. `ScheduleProvider` 新增 `getCurrentActiveSchedule()` 方法
   - 回傳當前時段匹配的完整 `FocusSchedule` 物件（而不只是 `bool`）
   - `isCurrentlyInScheduledFocus()` 改為呼叫此方法判斷
2. `FocusProvider` 新增：
   - `getBlockListApps(blockListId)` — 取得指定封鎖名單的 apps
   - `startScheduledFocus({durationSeconds, blockListId})` — 以排程指定的時長和封鎖名單啟動專注
3. `main.dart` 排程定時器邏輯更新：
   - 取得觸發排程的完整物件
   - **計算排程剩餘秒數**（非使用者設定的固定時長）
   - 使用 `startScheduledFocus()` 傳入正確的封鎖名單 ID 和持續時間

---

### 五、UI 細節修正

**修改檔案：**
- `lib/screens/schedule_screen.dart`

**修改內容：**
- 「新增排程」按鈕文字顏色改為**白色粗體**（原本因預設主題色太暗導致不易閱讀）
- 設定 `foregroundColor: Colors.white` 及 `TextStyle(color: Colors.white, fontWeight: FontWeight.bold)`

---

### 本次修改涉及的所有檔案一覽

| 檔案 | 修改類型 |
|------|---------|
| `lib/models/schedule.dart` | 新增 `blockListId`、`isEnabled`、`blockListChanged` 欄位，新增 `copyWith()` |
| `lib/providers/schedule_provider.dart` | 新增排程管理方法、排程觸發回傳完整物件 |
| `lib/providers/focus_provider.dart` | 新增 `startScheduledFocus()`、`getBlockListApps()` |
| `lib/providers/language_provider.dart` | 新增 6 個翻譯 key（EN/中文/日文） |
| `lib/screens/schedule_screen.dart` | 全面重構 UI：封鎖名單選擇、開關、警告提示 |
| `lib/screens/block_list_db_screen.dart` | 新增刪除/編輯前警告對話框 |
| `lib/main.dart` | 排程觸發邏輯支援指定封鎖名單和正確時長 |
