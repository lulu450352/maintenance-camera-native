# 維運相機 Pro V4.3.2 Native

原生 iPhone 相機更新包。以 V4.3.1 為基準，維持純本機照片及設定；網頁版 V3.2.0 不變動。

## 新功能
- 設定 → 拍照回饋 → 快門震動：關閉／輕／中（預設）／大。選取時試震；正式震動在 AVFoundation 的 willCapturePhotoFor 回呼觸發，螢幕快門與音量鍵共用。依 iPhone 硬體與系統觸覺設定而定。
- 拍攝頁上方「工作」：新增今日站點和作業類型，點選後同時套用站點及維運內容；可手動標記完成／復原，移除清單不會刪除相片。清單只在本機保存，跨日開始新清單。
- 固定直向介面座標：實際轉動手機時不重排整頁、不重建鏡頭。浮水印與必要圖示轉向，浮水印約 360ms 緩入緩出弧形動畫；定時文字刷新不打斷轉場，快速反轉從目前畫面位置接續，快門保持在充電孔一側。相片依拍攝當下方向輸出橫式或直式。設定、工作清單及相簿維持直向介面；橫式照片可完整預覽。
- 相簿內：左上「相機」、中央顯示日期＋站點＋作業類型、右上「所有相簿」。所有相簿列表標題「所有相簿」。移除重新整理及一鍵儲存整本相簿入口。保留選取、多選刪除及原圖。
- 三欄縮圖由舊到新；進入相簿直接定位至最下方最新照片，回到相簿保留目前查看位置，單張全圖預覽預設隱藏操作列，輕點照片顯示／隱藏編輯與儲存；保留返回入口。橫向慣性捲動及分頁吸附；預先載入相鄰照片，限制同時載入完整影像張數。編輯後重新載入照片。

- 相簿「選取」後可從一張照片往左右拖曳，連續選取跨列的照片；先短按住再滑也可啟動，直接上下滑仍保留正常捲動。拖到可見區上下緣會自動捲動。反向拖曳可縮小本次範圍，從已勾選照片開始可批次取消勾選。原有單點、全選及確認刪除保留；選取工具列固定在上方，進入相簿仍預設定位最新照片。

## 更新安裝（Windows）
1. 在手機舊版設定匯出完整備份。不要刪除手機 App。
2. GitHub Desktop 選 maintenance-camera-native / main → Fetch origin；如有 Pull origin 則先同步。
3. Repository → Show in Explorer。將解壓後此包的全部檔案（含 .github、scripts）覆蓋到專案根目錄，保留 .git。
4. Summary 填 CameraPro V4.3.2 Native → Commit to main → Push origin。
5. 檢查 https://github.com/lulu450352/maintenance-camera-native/blob/main/.github/workflows/build-ios.yml 內的產出名稱為 CameraPro-V4.3.2-IPA，再前往 https://github.com/lulu450352/maintenance-camera-native/actions/workflows/build-ios.yml → Run workflow → main → Run workflow。
6. 成功後在最新紀錄的 Artifacts 下載 CameraPro-V4.3.2-IPA，解壓取得 CameraPro-v4.3.2.ipa。
7. 使用相同 Apple 帳號及原本 Sideloadly 設定覆蓋安裝。確認設定顯示 V4.3.2 Native。

## 驗證範圍與限制
本版檢查 JavaScript、Swift 與 Shell 語法，並以程式測試驗證連續範圍勾選、反向縮小範圍、批次取消及保留既有選取。動畫、排序及相簿定位沿用 V4.3.1。未執行 Xcode 正式編譯，未在 iPhone 實機測試硬體震動、實際鏡頭方向、幀率及 WebKit 相簿滑動；流暢度仍須實測。保留原本 Bundle ID、UserDefaults 鍵值及照片資料夾。無照片上傳或 IP 功能。
