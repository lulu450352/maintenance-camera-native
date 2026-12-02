# 維運相機 Pro V4.2.5 Native — 原生軟件效能更新

此包是 Xcode 原始程式與 GitHub Actions 更新包，不是可直接安裝的 IPA。基準為 V4.1.0 專案及已成功安裝的 R4 CameraWeb 封裝流程。網頁版 V3.1.9 不變動。

## Windows 更新步驟
1. 在手機舊原生 App 的設定內匯出完整照片備份，保留在「檔案」或電腦；不要刪除 App。若照片在 Web 主畫面捷徑內，需從 Web 另外備份，兩者資料不自動共享。
2. 在 GitHub Desktop 選擇 maintenance-camera-native，按 Fetch origin，若顯示 Pull origin 就先拉取最新 main。
3. Repository → Show in Explorer。解壓縮本包，把包內檔案、資料夾複製到該專案根目錄（與原 CameraPro.xcodeproj 同層），選擇取代同名檔案。保留 .git 隱藏資料夾。
4. 舊版 CameraPro/Resources、cloudflare、firebase 資料夾若仍在專案，可刪除這三個舊資料夾；新版使用 CameraPro/CameraWeb，且不需要雲端上傳模組。只刪除本機 GitHub 專案中的舊程式檔，不能刪除手機 App 或照片。確認 .github/workflows/build-ios.yml 已被新版取代（舊 R4 工作流程不能繼續使用，因為已直接改好 CameraWeb 路徑）。
5. GitHub Desktop 的 Changes 應顯示更新。Summary 填 CameraPro V4.2.5 Native，Commit to main，再 Push origin。
6. https://github.com/lulu450352/maintenance-camera-native/actions → Build CameraPro IPA → Run workflow → main → Run workflow。勿重跑舊 R4。
7. 綠勾後下載 Artifacts：CameraPro-V4.2.5-IPA。解壓取得 CameraPro-v4.2.5.ipa。
8. 用 Sideloadly 選擇新 IPA，維持先前的 Apple ID、裝置與簽署設定，直接 Start 覆蓋安裝。不要先刪舊 App。簽署後確認 App 設定顯示 V4.2.5 Native。

## 更新範圍
- 原生 AVCaptureSession 預覽與靜態 JPEG；正常啟動無自製啟動圖或確認按鈕。首次 Apple 相機、照片權限仍必要；拒絕時提供重試與 iPhone 設定。
- UIKit 介面方向為唯一旋轉來源，取消 JS 二次感應旋轉與轉向時設定重寫，合併幾何重繪。旋轉鎖定時不強制翻轉整個介面；需實機確認橫向與實際照片方向。
- 後置虛擬鏡頭優先，真實倍率依 AVFoundation 能力；目標 0.5×～20×，不支援時限制在硬體能力內。縮放只呼叫原生 zoom bridge，不呼叫前後切換或重建 session。前後切換僅設定內，微距僅設定內。
- 平衡／高畫質 30 fps 目標，省電 15 fps 目標（依 format 支援）；待機停止串流，喚醒重用輸入輸出；背景停止相機。可能因 30fps 提高耗電，需比較實機。
- 浮水印位置、顏色、字級、時間、自訂時間、287 站點、工程師、維運內容、廠商（預設益能科技）與快速選擇；固定右下角為預設，保留手動位置。單一浮水印相簿、縮圖、全圖預覽、重新編輯、批次存入照片及刪除、備份／還原保留。
- 原圖是裁切至選定 4:3/16:9、長邊日常最多 2048px、細節最多 4096px 的未加浮水印 JPEG，不是 RAW 或未裁切感光元件檔。手機照片順序由實際拍攝時間寫入，LINE/BAND 的外部排序仍由外部 App 決定。
- 原生雲端 HTTP 橋接、Firebase 匿名登入、上傳佇列、IP 記錄及同步 UI 全部移除；清理舊的本機同步狀態，不刪照片。不會刪除以前伺服器上的照片或 IP。舊版本仍可能連線，若需停用服務須另外操作。
- 保留 Bundle ID tw.maintenance.camerapro.native、UserDefaults key camera-pro-native-v4-settings、相簿根目錄 MaintenanceCameraV4。資料是否成功遷移仍需同簽署身分覆蓋安裝驗證。
- SideStore、App 內線上版本發布暫未加入；仍使用 Sideloadly，免費憑證有效期限與之前相同。

## 驗證狀態
已通過 JS 語法、Swift 語法解析（非 iOS SDK 編譯）、bash 語法、ZIP 結構與模擬 native bridge UI 測試：開啟、單倍率鈕、0.5/20/1、直橫式切換不重新呼叫 start、設定切鏡、廠商載入、背景恢復、進出相簿。尚未完成 macOS Xcode build、Sideloadly 簽署、實際相機/照片權限、拍照、實體按鍵、實機效能及相簿覆蓋更新測試。

## V4.2.1 實體快門（沿用）
- 音量鍵及 Camera Control 使用原生 AVCaptureEventInteraction 的 ended 事件；支援依 iOS 與裝置能力。
- 取消 350ms 硬體狀態輪詢，設定／相簿／前景狀態變動時同步啟用。
- 一次拍攝與最多一張待拍；超出待拍容量的連按合併，不保證逐張高速連拍。
- 平衡模式對焦等待由 350ms 改為 80ms，省電模式不額外等待，細字高畫質改為依實際對焦狀態等待，最多約 650ms。
- 快門閃屏移至實際拍攝回呼，而非儲存完成；用 capture uniqueID 隔離舊回呼。
- 深度待機停止相機後 iOS 可能不派送實體按鍵事件，請點畫面喚醒；不支援鎖屏偷拍或全系統快捷鍵攔截。
- 尚未執行 Xcode SDK 編譯或 iPhone 實機測試。

## V4.2.2 對焦與雙畫質
- 平時持續原生自動對焦與自動曝光，不需點按才能拍清楚。日常輸出 JPEG 長邊上限 2048px、編碼品質 0.90；不做除塵、磨皮或選擇性修改。
- 點按取景畫面後下一張自動用細節畫質，之後回到一般；手動焦距、微距及設定內高畫質模式維持細節畫質（長邊上限 4096px、JPEG 0.97）。原生硬體若支援較小的靜態照片尺寸，日常會優先使用；畫質由實際鏡頭、光線、倍率及裁切決定，不保證達到上限。
- 點按先觸發原生單次對焦與測光，再於適當時機恢復持續對焦；拍完回中央連續對焦。細節拍攝依對焦狀態最多等待約 650ms，並非保證焦點已鎖定。
- 既有相簿不批次轉檔、浮水印及儲存路徑不變；相機核心仍完全本機。
- 本次驗證僅限 Swift 語法解析、JS 語法、靜態邏輯及打包檔案檢查；尚未經 Apple SDK 編譯、簽署、手機對焦及條碼實拍測試。

## V4.2.3 橫拍與字體
- 修正 UIInterfaceOrientation 左右對應；充電孔在哪一側，快門與相簿縮圖就在哪一側，齒輪／補光在對側。直拍保持底部中央快門。方向鎖定時仍依 UIKit 介面方向。
- 設定及浮水印快捷站點頁的「新增站點名稱」預設收合，新增後仍自動選取及收藏。
- 字體改為欄位選單，一次調整一個欄位；常用大小、顏色、粗體、斜體、底線、描邊開關，進階收合含字型、描邊色與粗細、標籤。照片重新編輯共用控制。字型由 iOS 可用字型決定；不支援的字形使用系統後備字型。
- 舊設定及照片 metadata 缺少新欄位時自動補預設（描邊開啟、黑色、原本 7% 粗細，系統字型），不會重寫已儲存照片；新照片和重新編輯使用相同 Canvas 繪製。保留 Bundle ID、原有設定鍵、照片目錄及 V4.2.2 對焦／雙畫質／原生按鍵。
- 此版尚未經 Xcode SDK 編譯與 iPhone 實機驗證。
- V4.2.3 本地驗證：Swift 語法解析、JavaScript 與 bash 語法、Chromium 模擬原生橋接：左右橫拍按鈕位置、旋轉無額外啟動鏡頭、兩處站點新增收合及新增、欄位獨立樣式、舊資料預設、描邊實際 Canvas 呼叫開關及底線繪製。不是 iPhone 或 WKWebView 實機驗證。

## V4.2.4 相簿排序
- 相簿總覽依各相簿最新照片排序；相簿內由實際拍攝／匯入時間新到舊，上方最新。
- 單張預覽及左右滑動順序與清單一致，編輯浮水印不改原始拍攝時間。
- 一鍵儲存仍維持舊到新的送出順序，iPhone 照片顯示依系統設定。
- 保留原 Bundle ID、相簿路徑及所有 V4.2.3 功能，未改動網頁版。
- 本版驗證：JavaScript 語法與排序、預覽順序模擬、版本資訊及壓縮完整性；未執行 Xcode 或 iPhone 實機測試。

## V4.2.5
僅移除設定中的雙畫質長段說明，簡化模式名稱；保留 2048/4096 長邊限制及對焦邏輯、相簿排序、字體、方向和本機資料。未經本版 Xcode 或手機實測。
