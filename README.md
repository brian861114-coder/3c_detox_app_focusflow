# FocusFlow（3c_detox）

Android 自我管理 App：封鎖會讓自己分心的 App 和網站，並讓「反悔」變得困難。做法參考電腦上的 Cold Turkey。手機上顯示的名稱是 `focus_on`。

## 功能

| 類別 | 內容 |
| :--- | :--- |
| 封鎖對象 | App、網址（含子網域，可限定路徑如 `youtube.com/shorts`）、網址關鍵字、成人網站 |
| 快速加入 | X、PTT、NGA、巴哈姆特、Dcard、Reddit 等，一次加入網址與手機上對應的 App |
| 整機鎖定 | 只留電話、鬧鐘和允許的 App，其他有圖示的 App 都打不開；專注與排程都能選 |
| 提醒 | 排程開始前 10 分鐘和 1 分鐘；無障礙被關閉時 |
| 每日額度 | 全天封鎖的名單可開放每日分鐘數、打開次數 |
| 備份 | 名單、排程與設定存成一個檔案，可在另一支手機還原 |
| 快速設定 | 下拉選單的「開始專注」「整機鎖定」按鈕 |
| 封鎖時間 | 手動專注（可搭配番茄鐘）、每週排程、全天封鎖（可設每日可用分鐘數與次數） |
| 解鎖方式 | 隨時、等待一段時間、輸入隨機文字、密碼、時間到才解鎖 |
| 防止繞過 | 上鎖時放寬名單要先解鎖；可另外開啟「上鎖時防止關閉或移除」 |
| 其他 | 背景音樂、結束鬧鐘、中英日介面 |

支援的瀏覽器：Chrome、Samsung Internet、Edge、Brave、Firefox、Opera、Vivaldi、DuckDuckGo；其他瀏覽器會嘗試自動找網址列。App 內建的網頁（例如 LINE 內開連結）讀不到網址，無法封鎖。

## 安裝到手機

1. `flutter build apk --release`，產出 `build/app/outputs/flutter-apk/app-release.apk`。
2. 傳到手機安裝，或接上 USB 後執行 `adb install -r <apk>`。
3. 開啟 App，依畫面開啟四項權限。封鎖網站一定要有「無障礙」。
4. Android 13 以上若無障礙開關是灰色：應用程式資訊 → 右上角 ⋮ → 允許受限制的設定。

沒有 `android/key.properties` 時會用本機的 debug 金鑰簽章，自用可以；換電腦建置的版本無法直接覆蓋安裝。

## 在電腦上試操作

雙擊 `SIMULATOR.html`。它是照 App 重寫的示範，只模擬操作與封鎖規則，不能證明手機上的實際封鎖效果；改 App 的介面或規則時要一起更新。

## 開發

- 結構說明：[PROJECT_STRUCTURE.md](PROJECT_STRUCTURE.md)
- 測試：`flutter test`，以及 `cd android && ./gradlew :app:testReleaseUnitTest`
- 沒有後端，也沒有網路權限；資料只存在手機。
