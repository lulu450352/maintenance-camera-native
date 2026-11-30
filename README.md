# 維運相機 Pro V4.1.0 工程測試版
沿用 V4.0.0 原生專案、Bundle ID、本機原圖及站點資料。新增單一浮水印相簿、匿名公司工作照片同步、獨立管理後台。未經 Apple SDK 編譯、實機或正式雲端測試。

## 部署順序
1. Firebase 專案 chiayi-camera-pro，已啟用匿名及電子郵件／密碼驗證。管理員 UID 已內建於 Worker，請確認是實際管理員。Firebase 網頁 API key 已從使用者截圖抄入，若驗證失敗請核對。不要上傳管理員密碼、服務帳戶金鑰。
2. Firestore 使用 firebase/firestore.rules 全鎖定；此測試版用 Firebase Auth + R2 私人資料，Firestore 不使用。若有舊版功能依賴 Firestore，先備份規則並確認影響。
3. Cloudflare R2 bucket camera-pro-photos，Standard，Public Access Disabled。Worker camera-pro-api，Production binding PHOTOS。
4. 在最新 Worker 編輯器將 worker.js 完整替換為 cloudflare/worker.js，Deploy；開啟 https://camera-pro-api.bii7456321.workers.dev/health，預期 service camera-pro-api、version 4.1.0-preview、r2 true（僅表示綁定存在）。
5. 管理員登入 https://camera-pro-api.bii7456321.workers.dev/admin。使用已建的 Firebase 電子郵件與密碼。管理後台由 Worker 直接提供，不需要另部署 Hosting。匿名或其他帳號無法讀取管理 API。
6. R2 Settings > Object lifecycle rules：各新增 photos/、activity/、audit/ 前綴的到期刪除規則，分別 30、30、90 天；勿使用空前綴，以免刪掉裝置核准資料。到期依物件寫入／更新時間計算，非精準拍攝日。依公司政策設定更短期限。另設定 Billing 預算警示；警示不會阻止計費。
7. 將解壓縮後所有檔案放進 GitHub 私人 repository 根目錄（建議 maintenance-camera-native），不可多包一層資料夾。使用 GitHub Desktop Commit / Push。
8. Codemagic 連接 GitHub 專案，main 分支、camera-native-unsigned workflow。完成後下載 CameraPro-v4.1.0-unsigned.ipa。專案 iOS 18+。如失敗請保留 build log。無 Mac/Apple SDK 環境，尚未實際編譯。
9. Windows 安裝 AltServer 及官方指南指定 iTunes/iCloud；USB 連 iPhone、信任、AltServer Install AltStore；iPhone 信任開發者及開啟開發者模式。將 IPA 放到 iCloud Drive；AltStore My Apps + 選 IPA。免費個人簽署七天續簽。官方 https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows 。
10. 安裝後先拍測試物件，允許相機與加入照片權限。在設定內開啟公司工作照片同步並同意簡短告知；不必填姓名、登入或註冊。管理員後台重新整理裝置，核准該裝置的雲端同步（本機拍照不限）。再拍照並立即檢查同步。相簿編輯同張浮水印、離線恢復、管理員停用、非管理員拒絕、App 重開保存資料均需實機驗證。

## 安全與限制
- 僅啟用之後、本 App 原生相機拍攝的工作照片同步；原圖、匯入、備份恢復的照片不傳。備用系統相機照片沿用匯入流程，因此不傳。最後連線 IP 僅在成功上傳後更新。裝置辨識為匿名 UID，非 IMEI 或實際個人身分。
- 同張照片使用相同 ID 更新雲端副本，不另留每次修改的舊圖。雲端刪除不影響本機；本機刪除不會自動刪除雲端副本，依公司政策由管理員處理。關閉同步不會追溯刪除已上傳照片，可能仍有已送出的請求完成。
- 管理 API 使用 Firebase 簽署 ID token 驗證、管理員 UID 及 password provider 限制、管理員帳號查核。一般匿名裝置只能在核准後上傳自己的資料，不能取得其他照片。後台靜態登入頁可公開開啟，但資料 API 有權限。
- 預設長邊 1280px、JPEG 65%，最大 350KB，超過自動降低解析度與品質。每裝置每日 200 張新增照片為最佳努力限制，並非原子配額或帳單硬上限。裝置申請仍是公共端點，正式使用前應再加入企業裝置註冊憑證、限流與濫用防護。雲端總容量 8GB 硬限制、後台保存期限調整、全量批次下載、完整版本歷史及正式稽核 UI 未實作；保存期限先由 Cloudflare 設定。原生匿名 refresh token/佇列暫存 WKWebView localStorage，正式版宜遷移至 Keychain/可靠持久佇列。App 關閉時不保證背景同步，重新開啟可補傳。測試版不建議立即發給全部同事。
- 本機測試：JavaScript、Swift parser、plist、shell 語法，Node 模擬簽署 JWT / 私有 R2（未驗證真實服務）。執行 node cloudflare/test-worker.mjs。原版 V4 的 Apple SDK 編譯及硬體功能仍需驗證。
- 同事每人需要自己的 AltStore 簽署環境；不需要建立 Firebase、Cloudflare 或管理員帳號。正式公司使用需取得公司授權，告知工作照片與 IP 處理目的、存取對象、保存期限及退出方法。
