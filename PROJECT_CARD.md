---
id: 3c-detox
name: FocusFlow（3c_detox）
summary: Android 版 Cold Turkey：封鎖 App 與網站，多種解鎖方式、排程與每日額度
state: archived
locations:
  - host: nitro
    path: C:\Users\brian\Downloads\10_projects\19_archive\3c_detox
    role: source
status_source: README.md
snapshot: summary
related: []
card_reviewed: 2026-12-23
---

## 用途
手機封鎖工具：擋住會讓人分心的 App 與網站，並提高反悔的難度。無帳號、資料在本機。目標平台是 Android。目錄仍在 `19_archive`，2026-12-23 起重新開發（2.0.0）。

## 功能
- 封鎖 App、網址、關鍵字、成人網站；常用論壇快速加入
- 整機鎖定（只留電話、鬧鐘與允許的 App）
- 專注（番茄鐘）、每週排程、全天封鎖＋每日可用分鐘數與打開次數、設定備份、開始前提醒
- 解鎖方式：隨時／等待／隨機文字／密碼／時間到
- 音樂、鬧鐘、中英日介面
- iOS／Windows／Web 目錄在，封鎖僅 Android 有效

## 結構與入口
- 見 `PROJECT_STRUCTURE.md`。`lib/` Flutter UI 與規則；`android/` 無障礙封鎖服務；`test/` 與 `android/app/src/test/` 測試
- 電腦上試操作：`SIMULATOR.html`（手寫模擬，非 App 本體）
- 安裝檔：`flutter build apk --release`
- `PROJECT_GUIDE.html`、`focus_flow_full_context.*` 描述的是 1.0.1，尚未更新

## 外部依賴
- 無後端、無網路（release 無 INTERNET 權限）；使用系統字型（2026-09-24 移除 google_fonts）
- 發布簽章設定檔不在 repo；若出現勿讀

## 禁區
- `build/`、`.dart_tool/`：編譯產物
- 任何簽章設定檔（目前根目錄未見）：只列路徑不開

## 給 AI 的注意事項
- 先讀 `README.md`、`PROJECT_STRUCTURE.md`
- `block_rules.dart` 與 `BlockRules.kt` 的 JSON 格式要一起改；放寬封鎖的操作都要經過 `requestUnlock`
- 不要把 Web／iOS 寫成已能封鎖；改原生攔截前確認權限契約
