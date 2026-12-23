# 專案結構

## 運作方式

```
Flutter 畫面 ─改設定→ providers ─存檔→ SharedPreferences
                          │
             BlockingCoordinator 把規則整理成 JSON
                          ↓ MethodChannel: syncRules
Android  BlockStore（保存規則）→ BlockerService 每秒判斷 → BlockedActivity 蓋住畫面
```

封鎖由 Android 端獨立判斷，Flutter App 沒開著時，排程、全天封鎖和進行中的專注都照常生效。

## lib/

| 路徑 | 負責什麼 |
| :--- | :--- |
| `main.dart`、`app.dart` | 進入點；組裝 providers、主題與語言 |
| `models/` | 資料與規則：`focus_session`（計時與番茄鐘）、`schedule`、`block_list`、`lock_mode`、`site_rule`（網址正規化）、`block_presets`（論壇與成人網站清單） |
| `providers/` | 狀態，各管一件事：`focus`（專注）、`block_list`、`schedule`、`lock`（解鎖設定）、`music`、`language` |
| `services/` | `native_bridge`（呼叫 Android）、`block_rules`（產生規則 JSON）、`alarm` |
| `screens/` | 畫面：`app_shell` 底部三個分頁，加上名單編輯、設定、音樂清單 |
| `widgets/` | 共用元件；`unlock` 是所有解鎖流程的唯一入口，`blocking_coordinator` 負責同步規則與啟動排程 |
| `theme/` | iOS 樣式。`app_theme` 是顏色與字級；`app_icons` 是圖示與每個顏色的意義 |
| `l10n/app_strings.dart` | 中英日文字，三種語言的 key 必須一致（有測試） |

## android/app/src/main/kotlin/com/example/focus_flow/

| 檔案 | 負責什麼 |
| :--- | :--- |
| `BlockRules.kt` | 判斷是否該封鎖，不依賴 Android，可單元測試。格式要和 `block_rules.dart` 同步 |
| `BlockerService.kt` | 無障礙服務：讀取畫面上的 App 與網址、計算每日用量 |
| `BlockClock.kt` | 上鎖期間使用的可信時間；Dart 端由 `services/app_clock.dart` 跟隨 |
| `Reminders.kt` | 排程開始前與封鎖失效的通知 |
| `LaunchTiles.kt` | 下拉快速設定按鈕 |
| `LockableApps.kt` | 整機鎖定時哪些 App 可以擋；電話、桌面、輸入法與沒有圖示的系統元件永遠不擋 |
| `BlockedActivity.kt` | 封鎖畫面 |
| `BlockStore.kt` | 保存規則與今日用量 |
| `FocusService.kt` | 專注倒數通知；沒開無障礙時的備用 App 封鎖 |
| `MainActivity.kt` | MethodChannel 入口與權限頁 |

## 修改時注意

- 任何會「放寬」封鎖的操作都要先呼叫 `requestUnlock`。
- `SharedPreferences` 的 key 沿用 1.0.1，改名會讓舊資料消失。
