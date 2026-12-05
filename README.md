# 維運相機 Pro V4.4.2 Native — 操作簡化版

基於 V4.4.1 完整原生專案，保留 Bundle ID `tw.maintenance.camerapro.native`、既有本機資料格式與相簿、設定鍵、固定實體鏡頭、智慧雙畫質、平滑變焦及固定預覽目標幀率。網頁版不更新。這是原始程式包，非已編譯 IPA。

## 本次變更
- 移除手動曝光滑桿與實體相機控制鍵的曝光調節項目；保留自動曝光、點按對焦及原有長按 AE/AF 鎖定。
- 拍攝頁移除作業站點及閃光燈快捷按鈕；保留設定、快門、相簿、倍率與原有浮水印點按修改。作業站點與補光模式由設定進入。
- 設定與浮水印站點選擇頁均優先顯示搜尋欄。空白搜尋不渲染全部站點，點「全部站點」可瀏覽完整列表。新增站點移至底部小型收合按鈕，需展開並明確輸入名稱，避免將搜尋字串誤當新站點。保留收藏與最近使用功能。
- 作業站點取消批次貼上及重複新增按鈕；保留清單、單站新增、下一站、完成與移除。點站名套用站名及維運內容後直接返回拍攝，不清空既有清單。
- 單張照片在原始顯示倍率可上滑或下滑退出，照片跟隨手指移動縮小，背景相簿逐漸顯現；短滑回彈、退出後回原縮圖。放大時單指拖曳仍為查看局部，縮回原尺寸才能滑動退出；保留左右換頁、雙指縮放及雙擊放大。
- 不修改 V4.4.1 變焦核心、畫質或儲存結構；無後台上傳。

## Windows 更新
1. 先備份 App 照片及設定（最近刪除的照片若要備份請先復原），勿刪除原 App。
2. GitHub Desktop 選 maintenance-camera-native / main → Fetch origin（有 Pull origin 就先點）→ Show in Explorer。
3. 解壓 ZIP，將內容（含 .github、CameraPro、CameraPro.xcodeproj、scripts 等）覆蓋專案根目錄；保留 .git。舊 CameraPro/Resources 如仍存在且為舊網頁資源目錄，確認新版 CameraWeb 存在後移除舊目錄。
4. Summary: CameraPro V4.4.2 Native → Commit to main → Push origin。
5. https://github.com/lulu450352/maintenance-camera-native/blob/main/.github/workflows/build-ios.yml 確認新版本。
6. https://github.com/lulu450352/maintenance-camera-native/actions/workflows/build-ios.yml → Run workflow → main（不要重跑舊版紀錄）。
7. 成功後下載 CameraPro-V4.4.2-IPA artifact，解壓 CameraPro-v4.4.2.ipa，使用相同 Apple 帳號與 Sideloadly 設定覆蓋安裝。

## 驗證與限制
- Chromium 模擬原生橋接及手機觸控測試：主頁快捷鍵移除、站名搜尋／瀏覽全部／新增收合、作業站點選定回拍攝、浮水印站點搜尋、上下滑退出、短滑回彈、左右換頁、雙指縮放及放大後拖曳，均通過，無 JavaScript 頁面例外。模擬照片使用測試資料，非 iPhone 原生影像解碼。
- Node JavaScript 語法與 Swift frontend 語法解析通過。未使用 iOS SDK 正式編譯，尚未在 iPhone 驗證動畫手感及硬體曝光／變焦行為。未部署到 GitHub。
