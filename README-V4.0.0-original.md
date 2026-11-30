# 維運相機 Pro V4.0.0 — Swift 原生相機工程測試版

此 ZIP 是完整 iOS 原始專案，不是已簽署的 IPA。需先在 macOS（Codemagic 雲端）編譯，再由 AltStore Classic/AltServer 使用自己的 Apple 帳號簽署安裝。最低 iOS 18.0、iPhone 專用。無第三方套件、無 Firebase 依賴。

## 1. 本次架構

- `CameraPro/CameraEngine.swift`：AVFoundation 原生相機工作階段、原生即時預覽、靜態 JPEG 拍照、點按/連續對焦、手動焦距、鏡頭變焦、微距鏡頭選擇、閃光/補光、幀率目標及關閉相機。
- `CameraPro/App.swift`：UIKit App、WKWebView 本機介面橋接、AVKit 實體快門事件、方向感應、背景停機、原生權限與分享備份。
- `CameraPro/PhotoStore.swift`：Application Support 本機檔案、縮圖、照片成對儲存、PhotoKit 寫入照片庫、保留拍攝時間。
- `CameraPro/Resources/index.html`：以原 V3.0.0 完整介面為基礎，保留 287 筆站點字庫、搜尋/收藏/自訂內容、工程師管理、浮水印快捷操作及樣式、4:3/16:9、直橫拍配置、原圖與浮水印相簿、預覽/左右切換、編輯、選取刪除、備份/匯入。相機 API 與資料庫已橋接至 Swift；浮水印仍由原 Canvas 程式合成一次，而非全部重寫成 SwiftUI。原生相機不使用瀏覽器 getUserMedia，原生預覽也不持續複製至 Canvas。
- `CameraPro.xcodeproj`：完整 Xcode 專案與共享 Scheme。`project.yml` 是可選的 XcodeGen 重建規格。
- `codemagic.yaml`：個人免費 macOS M2 雲端編譯 workflow。
- `scripts/build-unsigned.sh`：編譯 arm64 真機 app、包裝 Payload/CameraPro.app 為 unsigned IPA；不需要 Apple 開發者會員/API key/簽署憑證。未簽署 IPA 仍必須經 AltStore 簽署才能安裝。

## 2. 先備份 V3.0.0

1. 開啟原本的網頁版/描述檔 App，齒輪 → 資料與備份 → 完整照片備份；將 JSON 儲存至 iPhone 檔案或私人電腦。
2. 確認重要照片也另存至手機相簿。不要刪除原 App 或 Safari 資料。
3. 本專案不會直接讀取原網頁的 IndexedDB。V4 安裝後，齒輪 → 資料與備份 → 匯入完整備份，選擇上述 JSON。保留舊資料、相同 ID 略過，設定會匯入。此遷移相容性已依 V3 格式編寫，但仍須實機驗證，建議先測少量資料。非常大的備份在匯入時可能佔用大量記憶體。

## 3. Windows 上傳 GitHub（第一次）

1. 在 Windows 解壓縮 `camera-pro-v4.0.0-native.zip`，開啟包含 `codemagic.yaml` 的資料夾。
2. 登入 https://github.com/new ，Repository name 填 `maintenance-camera-native`，選 **Private**。專案內包含工作站點名稱，請先確認公司同意使用外部私人程式庫；不要選 Public，不要上傳照片備份、帳密或工作機密。
3. 建立空的 repository（不勾 README 也可以）。空庫頁面選擇 uploading an existing file，或已有檔案時 Add file > Upload files。
4. 把解壓縮資料夾裡面的 `CameraPro`、`CameraPro.xcodeproj`、`scripts` 資料夾及 `codemagic.yaml`、`project.yml`、README.md 等檔案拖進上傳頁。不要只上傳 ZIP，也不要將整層解壓縮資料夾再包一層。
5. Commit changes，回到根目錄確認能直接看到 codemagic.yaml 與 CameraPro.xcodeproj；進入 CameraPro/Resources 確認 index.html 存在。
6. 如網頁無法拖入資料夾，可使用 GitHub Desktop（https://desktop.github.com/）或 Git CLI。Git CLI：在解壓縮資料夾開啟 CMD，執行 git init -b main、git add .、git commit -m "CameraPro V4"、git remote add origin https://github.com/你的帳號/maintenance-camera-native.git、git push -u origin main。先安裝 Git for Windows（https://git-scm.com/download/win）並依登入提示授權；若未設定 commit 身分，依 Git 提示設定 name/email。已建立非空 repository 時請勿 force push，改用 GitHub Desktop 或網頁上傳。

## 4. Codemagic 雲端編譯（第一次）

1. 開啟 https://codemagic.io/ 或 https://app.codemagic.io/ ，以 GitHub 註冊/登入，使用個人帳號方案。官方個人免費方案目前每月 500 分鐘 M2 編譯額度；請確認計費及剩餘額度，不升級、不加入付費團隊。
2. Applications > Add application > GitHub。安裝 Codemagic CI/CD GitHub App 時選 Only select repositories，授權 maintenance-camera-native。
3. 選取 repository，專案類型選 Native iOS（或 Other，使用 codemagic.yaml），完成新增。不要選 Flutter，不要設定 App Store Connect / iOS code signing，不需要 Apple 帳密或 .p8 金鑰。
4. 按 Start new build，branch 選 main，workflow 選 `CameraPro V4 - unsigned iOS IPA for AltStore`（ID: camera-native-unsigned）。
5. 編譯成功後，在 Artifacts 下載 `CameraPro-v4.0.0-unsigned.ipa`。這個檔才是給 AltStore 的檔，不要把原始碼 ZIP 改副檔名為 IPA。
6. 若編譯失敗，展開 build log，找第一個 `error:` 及其附近行；記錄完整訊息。不要反覆啟用付費簽署。此版本在 Linux 完成語法檢查、模擬橋接測試，但尚未在 macOS/iOS SDK 進行實際編譯，因此首次 CI 可能需要修正相容性錯誤。

官方說明：https://docs.codemagic.io/getting-started/adding-apps/ 、https://docs.codemagic.io/yaml-basic-configuration/yaml-getting-started/ 、https://docs.codemagic.io/billing/pricing/

## 5. Windows 安裝 AltStore Classic（第一次）

1. 官方 Windows 指南：https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows 。依該指南安裝 Apple 官網版 iTunes 與 iCloud（不是 Microsoft Store 版），以及 https://altstore.io/ 的 Windows AltServer。若官方新版要求不同依賴，以官方當前指南為準。
2. USB 連接 iPhone 至電腦、解鎖，允許「信任這部電腦」。iTunes 裝置頁面可啟用透過 Wi-Fi 同步，供以後續簽。
3. Windows 啟動 AltServer，在右下角通知區點 AltServer 圖示 > Install AltStore > 選 iPhone，依官方畫面登入自己的 Apple 帳號。Apple 密碼只在官方 AltStore 流程輸入，不要給 ChatGPT、GitHub 或 Codemagic。
4. iPhone 設定 > 一般 > VPN 與裝置管理，若出現開發者 App，核對為自己的 Apple 帳號，再信任。設定 > 隱私權與安全性 > 開發者模式，開啟、重新啟動並確認。若無開發者模式選項，先安裝 AltStore，再依官方指南確認。
5. 開啟 AltStore Classic，登入用來安裝的同一個 Apple 帳號，保持 AltServer 在 Windows 上執行，iPhone USB 連接或同一 Wi-Fi。

## 6. 安裝 V4 IPA

1. 將 Codemagic 下載的 `CameraPro-v4.0.0-unsigned.ipa` 儲存至 iPhone 檔案 App（可用 Safari 登入 Codemagic 下載，或透過自己的 iCloud Drive 移轉）。不需要解壓 IPA。
2. 開啟 AltStore → My Apps（我的 App）→ 左上角＋（或新版介面的安裝入口）→ 選取 IPA。保持 iPhone 與 AltServer 連線。
3. AltStore 會使用免費 Apple 帳號重新簽署安裝。安裝成功後主畫面顯示「維運相機 V4」。如果不成功，截圖錯誤；未簽署、簽署不相容、帳號限制或 iOS 版本都可能影響成功率，不保證每個裝置一次安裝成功。
4. 開啟 App，允許相機。第一次自動儲存照片時，允許「加入照片」。只允許新增即可，不要求讀取全部照片以進行自動保存。若需要匯入，依系統照片/文件選取器授權。
5. 建議先空白測試站點拍照，確認自動存入 iPhone 內建照片，確認原圖與浮水印相簿都存在，再匯入 V3 備份。

## 7. 每 7 天續簽與未來更新

免費 Apple 帳號的佈建描述檔到期約 7 天，並有 App 數量/App ID 限制（AltStore 本身也佔一個名額）。請在到期前保持 Windows AltServer 開啟、手機同一 Wi-Fi 或 USB 連線，AltStore → My Apps → Refresh All。自動背景續簽不保證成功。到期不能開 App，但先不要刪除，嘗試重新簽署/安裝相同 App；刪除 App 可能使原生本機相簿永久遺失。保持相同 Apple 帳號與原本 Bundle Identifier，更新前備份。

更新新版：以新版原始碼替換 GitHub repository 中的對應檔案並 commit → Codemagic Start new build → 下載新版 IPA → AltStore 安裝/更新。這不是 Firebase 網頁更新。原生版不需要 firebase deploy、Cloud Shell 或新 Rules；網頁版、換電站回報系統均保留原樣。

## 8. 驗收與限制

- 已實作但未真機驗證：原生高解析度 JPEG 靜態拍照、原生焦點、物理鏡頭變焦、微距選擇、實體按鍵、PhotoKit 自動儲存、休眠、方向感應、原生檔案儲存。實際 API 支援與鏡頭限制依 iPhone 型號。最大變焦 10x 仍可能是數位變焦，不能保證細字可辨識。
- 微距開關選超廣角；若該鏡頭不支援近距離自動對焦，不能保證清晰。先用 1x，近拍對焦不行再開微距。高畫質模式較耗電。
- 拍照以 AVCapturePhotoOutput 取得靜態 JPEG，再依所選比例裁切、套浮水印，現有合成流程長邊最多 4096px；不是 RAW 或完整 48MP 輸出。
- 補光的「自動」在此版改為原生自動閃光（按下快門才依測光閃光），打開則持續補光；此取捨旨在省電。
- 鏡頭深度休眠後，實體按鍵事件不保證仍由 App 接收；點畫面可喚醒。Apple Camera Control/音量鍵在 App 前景且相機就緒時使用 AVCaptureEventInteraction，非鎖屏啟動相機功能。
- 內建相簿分日期/站點/作業內容；PhotoKit 直接加入 iPhone 照片庫，不另建系統分類相簿。原圖和浮水印在 App 內成對保存，刪除不影響已另存手機照片。
- 依實際拍攝日期寫入 PhotoKit 與 JPEG EXIF；第三方 LINE/BAND 仍可自行重排。原生 App 不啟動錄影，iOS 相機使用提示不可隱藏。
- iPhone 測試清單：直拍/左右橫拍；4:3/16:9；點按對焦及微距；1x/0.5x/2x；音量鍵及 Camera Control；省電待機、喚醒；相機前後切換；自動存手機/原圖選項；原圖/浮水印預覽、編輯、刪除；V3 備份匯入；飛航模式；關閉重開確認資料仍存在。

目前驗證：Swift 語法解析（Linux，不包含 iOS SDK 型別檢查）、JavaScript 語法、Xcode plist/PBX 專案格式、YAML、Shell 語法；使用瀏覽器注入模擬 Swift 橋接測試啟動、拍攝、auto-save 呼叫、焦點、倍率、相簿、編輯、刪除。未在 Codemagic 執行，未產生實際 IPA、未完成簽署、未在 iPhone 實機驗證。
