# 維運相機 Pro V4.4.0 Native

以 V4.3.5 原生程式為基礎，保留原本 Bundle ID、照片目錄、設定鍵、287 筆內建站點與既有拍攝／浮水印／相簿功能。網頁桌面版 V3.2.0 完全不變動。此 ZIP 是完整原生原始程式，不是 IPA。

## 使用調整

- 固定實體鏡頭：預設使用單一後置主鏡頭，**不使用虛擬多鏡頭組合或自動微距切換**。若需要超廣角，在設定手動選擇「固定超廣角（0.5×）」；前後鏡頭也僅在設定切換。選定後只在該鏡頭可支援的倍率內變焦，不能同時保證主鏡頭 0.5× 和完全不換鏡頭；20× 也受裝置倍率上限限制。
- 日常 2048px 長邊上限、JPEG 品質 0.88；點按對焦後下一張、手動焦距或高畫質模式 4096px 上限、品質 0.97。日常持續自動對焦，不加入刻意模糊、磨皮或除塵濾鏡。不保證實際感光元件或裁切後一定能達到像素上限。
- 點按對焦後顯示黃色框和曝光滑桿；長按對焦區域請求 AE/AF 鎖定，重新點按解鎖。設定停鏡頭時，手動焦距與中央重新對焦在回到相機後執行。長按倍率顯示精細倍率滑桿，單點回 1×。常亮補光、拍照震動沿用。
- Camera Control：加入 iOS 18 系統原生縮放／曝光滑桿及事件回呼；支援硬體才顯示。相機控制鍵可拍照，不包含鎖定畫面直接啟動 App 的擴充套件。
- 快拍：支援時嘗試啟用 AVFoundation 零快門延遲、Responsive Capture、Fast Capture Prioritization、自動靜態影像穩定。螢幕／音量／硬體快門共用入口；一張拍攝中最多排隊三次額外按鍵，有限容量，不能保證任意高速連拍不漏拍。JPEG 生成後使用最多兩筆待存佇列和原生儲存，避免等 PhotoKit 匯入才接收下一張；仍不是完全原生影像處理管線，也非任意數量的並行曝光。App 被強制終止前未寫入的資料仍有風險。
- 作業站點：名稱取消「今日」。大按鈕點站名立即套用、右側完成及更多操作分離；搜尋結果、收藏／最近使用、下一站及主畫面長按站點鍵切換下一站、批次貼上（每行一站，附已知作業名稱或使用選定作業）。找不到站名時先修正，避免錯誤套用。清單跨日保留，可自行移除已完成；不會自動清空。
- 浮水印樣式收藏：最多 15 組，儲存字體與位置；套用不改變站名、時間或既有照片。保留 360ms 轉向動畫，小區域繪製並減少定時檢查頻率；不是重寫成純 GPU / 原生 UI。
- 相簿：保留舊至新排序及進入底部、滑動多選、單張全螢幕、下滑退出與雙指縮放。加入縮圖開啟轉場、雙擊 2.5×／回原尺寸、近 1× 回彈、操作列下最多九張相鄰縮圖、選取震動開關、搜尋日期／站點／維運內容、批次修改指定文字欄位（原圖及拍攝時間不改）、最近刪除。最近刪除需手動清空，無自動期限；內建 iPhone 照片不受影響。完整備份沿用原格式，**只包含活動相簿**；如需備份最近刪除，先復原再備份。批次編輯逐張儲存，若中途失敗會回報已更新數量，並非整批交易。
- 省電：原生取景層持續沿用，設定、相簿與背景暫停鏡頭；設定仍可在靜態預覽調浮水印。預設活動期間嘗試 60fps、一般 30fps、閒置或省電 15fps；依目前格式支援的幀率取值，不為 60fps 換鏡頭或格式。低電量（20% 以下未充電）、低耗電模式或嚴重／危急溫度狀態限制目標 15fps，實際可能受格式最小幀率限制。待機喚醒沿用輸入、縮圖 lazy load、鄰近照片載入視窗、減少 DOM 更新。顯示本機已用／可用容量，低於約 50MB 時阻擋新拍攝；磁碟查詢有短期快取，仍可能遇到寫入失敗。原圖及浮水印圖各自保留，沒有新增自動去重或刪除原圖。
- 無後台上傳、無 IP 紀錄、無額外同步提示。保留必要錯誤提示與系統權限詢問。

## 更新方式（Windows）

1. 手機設定 → 完整照片備份。保留舊版 App，不要移除。
2. https://github.com/lulu450352/maintenance-camera-native → Code → Open with GitHub Desktop。
3. GitHub Desktop 選 maintenance-camera-native / main → Fetch origin（有 Pull origin 就先點）→ Show in Explorer。
4. 解壓 ZIP，將內部所有檔案及資料夾（含 .github、scripts）貼到專案根目錄，取代同名檔案，保留 .git。不要把 ZIP 或最外層資料夾丟入專案。舊版 CameraPro/Resources 如仍存在，移除它，保留 CameraPro/CameraWeb。
5. Summary：CameraPro V4.4.0 Native → Commit to main → Push origin。
6. 確認 https://github.com/lulu450352/maintenance-camera-native/blob/main/.github/workflows/build-ios.yml 的 name 為 CameraPro-V4.4.0-IPA，path 為 build/CameraPro-v4.4.0.ipa。
7. https://github.com/lulu450352/maintenance-camera-native/actions/workflows/build-ios.yml → Run workflow → main → Run workflow（新編譯，不要重跑舊紀錄）。
8. https://github.com/lulu450352/maintenance-camera-native/actions 最新成功紀錄 Artifacts → CameraPro-V4.4.0-IPA → 解壓 CameraPro-v4.4.0.ipa。
9. 同一 Apple 帳號及上次的 Sideloadly 設定覆蓋安裝。https://sideloadly.io/ 。設定內確認 V4.4.0 Native。

## 驗證範圍

本次使用 Chromium 的模擬原生橋接測試作業站點搜尋加入、批次加入、下一站、設定停鏡頭／返回啟動、對焦與曝光事件、AE/AF 請求、相簿搜尋排序、縮圖列、雙擊放大、多選、批次編輯入口與最近刪除入口；模擬拍攝以 3456×4608 JPEG 產生實際 1536×2048 與 3072×4096 原圖及浮水印圖。上述為介面／影像處理測試，不是原生硬體實測。
Swift 僅 Linux frontend 語法解析，未使用 iOS SDK 做型別檢查。JavaScript 語法、ZIP 結構、版本一致性已檢查。Xcode 編譯、實際 iPhone 鏡頭固定、硬體控制、曝光、零快門延遲、照片寫入／刪除復原、旋轉、觸控手感與耗電均須實機驗證；不保證 Apple 本機相機同等性能。相簿底層仍是 WKWebView，不是完整原生 Photos UI。C7 GPU 重寫、C9 完整原生背景浮水印處理、E12 影像去重未完整實作；既有功能保留並作局部改善。未部署 GitHub。
