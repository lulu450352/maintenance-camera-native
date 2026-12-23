# 維運相機 Pro V4.4.20 Native — iOS Scene Lifecycle 啟動修復

- 修復 iOS 27.2.1 啟動時 UIKit 的 NoSceneLifecycleAdoption SIGTRAP。
- 改用 UIWindowScene、SceneDelegate 與單視窗 Scene Manifest；相機前景/背景通知由 scene 生命週期接手。
- 保留原 Bundle ID、設定鍵、相簿及相機功能，不變更儲存格式。
- 建置時檢查版本 4.4.20 (35)、Scene Manifest、IPA 結構。
- Bitrise 舊流程仍可取得 CameraPro-v4.4.19.ipa 相容檔名；其內部版本為 4.4.20。新流程請使用 CameraPro-v4.4.20.ipa。
- 使用原 Sideloadly 帳號及原簽署設定覆蓋安裝；不要刪除原 App。尚須真機驗證。

# 維運相機 Pro V4.4.19 Native — 時間防呆及編譯修復

- App 冷啟動及從背景重新開啟，一律恢復現在時間（自動），清空舊的自訂時間及尚未完成的選擇器。
- 本次使用中仍可手動指定時間，但僅限本次前景工作階段；不寫入永久設定或備份。既有照片不修改。
- GitHub Actions 預設使用 macos-15-intel，避開先前 macOS ARM runner 容量不足；保留手動選擇其他 runner。避免重複工作，新增 JavaScript 檢查及失敗診斷。
- Bundle ID 及照片、站點、浮水印樣式等資料結構不變。需實際 IPA 編譯及 iPhone 真機驗證。

# 維運相機 Pro V4.4.18 Native — 預設主鏡頭與操作防呆

- 開啟 App、待機／背景恢復、相簿返回相機預設 1×。後置使用實體主鏡頭；若本次明確選擇前置，返回時仍保留前置 1×。
- 舊版固定超廣角設定自動清除；0.5× 改為當次使用，設定頁仍可主動啟用，點倍率回主鏡頭。
- 相簿返回檢查原生鏡頭、實際倍率與預覽狀態；已在 1× 時保留暖機，不重新啟動。
- 修正變焦失敗回復、快門排隊與儲存空間檢查競態、拍照前尚未送出的倍率、相簿載入與匯入頁面切換競態。
- 保留照片、浮水印、站點收藏、設定資料格式及 Bundle ID。需 iOS SDK 編譯與 iPhone 真機驗證。
- 更新：GitHub Actions → Build CameraPro IPA → Run workflow → main → CameraPro-V4.4.18-IPA；先備份，使用原 Sideloadly 設定覆蓋安裝。

# 維運相機 Pro V4.4.17 Native — 變焦與相簿切換穩定性

- 短時間進入相簿保留原生相機 session（最多 15 秒、省電 5 秒）；關閉持續補光，停用快門。逾時或背景停止相機。
- 返回相機先確認原生預覽已就緒，保留原倍率；冷啟動期間保留相簿畫面，失敗可重試。
- 倍率按鈕使用單次原生 ramp；手勢變焦合併至約 30Hz；保留系統原始照片格式，超廣角預覽目標上限 30 FPS，其他鏡頭依原格式能力與省電狀態。
- 相簿索引快取、縮圖背景讀取與取消處理；保留原始照片、資料格式、Bundle ID。
- 需 GitHub Actions iOS SDK 編譯與 iPhone 實機驗證；無法保證硬體或系統完全不閃屏。
- 更新：GitHub Actions → Build CameraPro IPA → Run workflow → main → CameraPro-V4.4.17-IPA；先備份，以原 Sideloadly 設定覆蓋安裝。

# 維運相機 Pro V4.4.16 Native — 操作頁與設定重新整理

- 八組設定依序排列，資料備份與其他進階功能預設收合。
- 站點、內容及工程師選取使用較大按鈕；清空選取置頂，新增與編輯預設收合。
- 1:1 正方形拍攝，原生閃光燈開關；原本持續補光與自動閃光保留於其他相機功能。
- 浮水印統一設定可同步字級、顏色和粗體；原個別樣式、照片、收藏與 Bundle ID 保留。

## V4.4.15 流暢度優化（保留）

- 移除電量低於 20% 即強制 15 FPS 的限制。高流暢預覽維持 60 FPS 目標；系統低耗電與 serious 過熱限制 30 FPS，critical 過熱限制 15 FPS。手動省電仍保留原 15 FPS。
- 只在初始化鏡頭時尋找同預覽尺寸、像素格式、binning、HDR 能力且保留原靜態照片尺寸的 30/60 FPS 相容格式；找不到即保留原格式並使用支援幀率。不中途切鏡或為了 60 FPS 降低照片規格。
- 設定頁顯示最近設定的鏡頭幀率（非實測送達 FPS）、目前目標及限制原因。既有相機恢復、拍照、浮水印、相簿、設定與 Bundle ID 維持。
- JavaScript 語法與版本一致性檢查通過；仍需 iOS SDK 編譯及 iPhone 真機測試，不能保證任何環境都達到 60 FPS 或與內建相機完全相同。
- 更新：GitHub Actions → Build CameraPro IPA → Run workflow → main → CameraPro-V4.4.16-IPA；先備份，使用原 Sideloadly 設定覆蓋安裝，勿刪除舊 App。

# 維運相機 Pro V4.4.14 Native — iPhone 相簿匯入、相機恢復與倍率修正

- 相簿及設定新增原生 iPhone 照片選擇器（最多 20 張／次），HEIC/JPEG 等相容影像由 ImageIO 正向轉為最長邊 4096 的 JPEG，套用選擇當下站點、作業、工程師及樣式；顯示匯入時間（自訂時間則明確標為自訂），不冒充原拍攝時間；系統原照不動，App 保留匯入版及浮水印版。
- 監測 AVFoundation session 與 preview layer；中斷或前景恢復時重新連線，預覽異常有有限重試及手動重試。新安裝預設閒置 60 秒，既有使用者設定保留。
- 主鏡頭與前鏡頭採物理 1x 基準，固定超廣角 0.5x，重新喚醒回到鏡頭預設倍率；保留手動變焦。
- 保留原 Bundle ID、資料格式、V4.4.13 功能。尚未 iOS SDK 編譯及真機測試。
- 更新：GitHub Actions → Build CameraPro IPA → Run workflow → main → CameraPro-V4.4.14-IPA，使用原 Sideloadly 簽名覆蓋安裝，先備份勿刪除。

# 維運相機 Pro V4.4.13 Native — 背景修復示意

- 使用本機周圍顏色取樣及距離加權插值，移除大色塊及斜紋，保留明確的頂部編輯標示及修復範圍線。此為近似背景修復，非生成式 AI，非實際告警紀錄。
- 原圖、手拉框選、四角微調與 V4.4.12 觸控修正保留。語法檢查通過，尚未真機驗證。

# 維運相機 Pro V4.4.12 Native — iOS 觸控修正

- 手拉框選視窗禁止文字選取、長按選單及拖曳圖片；iOS 使用獨立 touchstart/move/end/cancel 路徑，滑鼠維持 pointer 事件。
- 移除遮蔽區中央的大字，改用明顯的深色斜紋與頂部永久標示；不是實際告警清空畫面。原始照片不變。
- JavaScript 語法檢查通過，尚未真機驗證。

# 維運相機 Pro V4.4.11 Native — 手拉框選

- 手指拖曳建立框線、拖動四角、移動整框、取消及復原。自動辨識仍保留；副本永久標示模擬，原圖不變。
- 語法及反向拖曳座標測試通過，尚未 IPA 編譯及真機測試。
- Actions → Build CameraPro IPA → Run workflow → main → CameraPro-V4.4.11-IPA；先備份，使用原簽署設定覆蓋安裝。

# 維運相機 Pro V4.4.10 Native — 斜拍告警模擬

- 告警模擬以表頭斜率估算告警列範圍，辨識不足時改用左上、右上、右下、左下四點框選，可退回或重選。
- 原圖不變，副本保留原有浮水印並加上永久模擬標示；使用可辨識的中性遮蓋區，不是實際完修照片。
- 原生版專用；Bundle ID 與相簿資料結構不變。合成座標測試通過，尚未真機驗證。
- GitHub Actions → Build CameraPro IPA → Run workflow → main，下載 CameraPro-V4.4.10-IPA，解壓 CameraPro-v4.4.10.ipa；先備份，再用原 Apple 帳號及原 Sideloadly 設定覆蓋安裝，不刪舊 App。

# 維運相機 Pro V4.4.9 Native — 告警模擬辨識失敗修正

- 一鍵辨識成功仍直接產生有標示的模擬副本；表頭辨識不全時，改為建議範圍確認或兩點手動框選，不必重新拍照。
- 編輯頁新增手動選擇告警區，可取消、重選、確認。保留原始照片、原浮水印與副本永久模擬標示。中性底色並非實際背景還原。
- 原生版專用，原 Bundle ID、資料格式不變。尚未 iOS 編譯與真機測試。
- 更新：GitHub Actions → Build CameraPro IPA → Run workflow → main；下載 CameraPro-V4.4.9-IPA，解壓 CameraPro-v4.4.9.ipa，同 Apple 帳號及原 Sideloadly 設定覆蓋安裝，先備份勿刪舊 App。

## 上一版
# 維運相機 Pro V4.4.8 Native — 告警頁模擬副本

- 照片編輯頁新增「一鍵乾淨頁模擬」，iOS Vision 本機辨識 ISSUE LIST、表頭、OPEN/FIXED 及 SAVE CHANGE；無法可靠定位時停止，不修改原圖。
- 另存獨立模擬相簿，副本含永久可見的「模擬圖／非實際告警狀態」標示；原始照片與原浮水印版本不變。模擬副本保留來源 ID，兩種匯出版本皆含標示。
- 模擬區為中性底色，不承諾還原原始背景或斜拍透視。未完成 iOS SDK 編譯及真機辨識測試。原生版更新，網頁版不變。
- 備份後從 GitHub Actions → Build CameraPro IPA → Run workflow → main，下載 CameraPro-V4.4.8-IPA，解壓 CameraPro-v4.4.8.ipa，使用相同 Apple 帳號及原 Sideloadly 設定覆蓋安裝。勿刪除舊 App。

## 上一版
# 維運相機 Pro V4.4.7 Native — 禁止非輸入區域選字與長按選單

以 V4.4.6 為基礎，不修改網頁版。Bundle ID、相簿資料格式、設定鍵、原生鏡頭與拍攝方式維持不變。

- 全 App 非文字輸入區域禁止反白選取、長按文字選單及圖片拖曳；原生 WKWebView 關閉連結預覽及元素 context menu。
- 保留文字／搜尋輸入、正常鍵盤編輯與貼上，以及既有點擊、滑動、雙指縮放、長按對焦及倍率轉盤。
- 保留單張／多選／整本儲存、逐張預覽批量修改、固定倍率按鈕僅文字旋轉、相簿不透底工具列、時間重置為手機本地當下時間。
- JavaScript 語法與必要 DOM ID 檢查通過；仍需 GitHub Actions iOS SDK 編譯及 iPhone 真機驗證，尤其系統長按選單及輸入框編輯行為。

## 更新
原 App 匯出設定及完整照片備份，不要刪除舊 App。GitHub Actions → Build CameraPro IPA → Run workflow → main；成功後下載 CameraPro-V4.4.7-IPA，解壓 CameraPro-v4.4.7.ipa，使用相同 Apple 帳號及原 Sideloadly 設定覆蓋安裝。

## 上一版
# 維運相機 Pro V4.4.6 Native — 相簿工具列與時間重置

- 相簿正常模式：儲存整本相簿與選取按鈕並排，工具列獨立於照片捲動區，避免露出照片縫隙。
- 快捷時間及設定頁使用 App 內日期時間選擇器。重置直接讀取當下手機本地日期與時分，不清空；仍可手動調整，完成才提交，取消不寫入。
- 保留原始照片、實際拍攝時間、原有資料格式與 V4.4.5 倍率按鈕。
- JavaScript 語法及必要 DOM ID 已檢查；尚未 iOS SDK 編譯或 iPhone 實測。

更新：GitHub Actions → Build CameraPro IPA → Run workflow → main；下載 CameraPro-V4.4.6-IPA、解壓 CameraPro-v4.4.6.ipa，使用原簽名設定覆蓋安裝。先備份，不刪除舊 App。

## 上一版
# 維運相機 Pro V4.4.5 Native — 固定倍率按鈕位置

- 直拍、左橫拍、右橫拍皆固定倍率按鈕於原直拍位置；僅按鈕內的倍率文字跟隨原生方向角度旋轉。
- 保留即時倍率更新、點擊恢復 1x、長按精細倍率轉盤，以及 V4.4.4 相簿儲存與批量修改功能。
- 保留 Bundle ID 與相簿資料格式。網頁版不變。
- 未完成 iOS SDK 編譯及實機測試。

更新：GitHub Actions → Build CameraPro IPA → Run workflow → main；下載 CameraPro-V4.4.5-IPA 並解壓 CameraPro-v4.4.5.ipa，使用同一 Apple 帳號和原 Sideloadly 設定覆蓋安裝。先備份，不刪除舊 App。

## 上一版
# 維運相機 Pro V4.4.4 Native — 橫拍倍率與相簿儲存修正

以 V4.4.3 為基礎，保留 Bundle ID `tw.maintenance.camerapro.native`、本機相簿資料格式、原生鏡頭與畫質設定。只更新原生 IPA 專案，不修改 PWA。

## 更新內容
- 依原生方向角度將橫拍倍率移至實際畫面中上方，左右橫拍皆支援，直拍保留原位置。
- 恢復整本相簿儲存按鈕；新增選取一張或多張後儲存。單張預覽及編輯頁仍可儲存。共用 PhotoKit 儲存流程逐張提交，顯示進度、成功與失敗數，僅重試失敗項目。依實際拍攝時間排序，不重新壓縮匯出照片。
- 批量修改改為全頁逐張預覽；同一欄位的新文字即時套用到目前預覽，可前後切換及點擊放大，確認後才寫入所有選取照片，保留原圖及拍攝時間。
- 此次修改依程式碼檢查，未完成 iOS SDK 編譯或 iPhone 實測，尤其需要實機確認方向感應及照片權限。

## Windows 更新
1. 原 App 設定 → 資料與備份 → 完整照片備份、匯出設定。不要刪除舊 App。
2. GitHub Actions → Build CameraPro IPA → Run workflow → main。等待成功後下載 CameraPro-V4.4.4-IPA，解壓 CameraPro-v4.4.4.ipa。
3. 使用相同 Apple 帳號及原本的 Sideloadly 設定覆蓋安裝；確認版本與既有相簿資料。
4. 測試左右橫拍、單張／多選／整本儲存、批量修改逐張預覽與取消。

## 上一版
# 維運相機 Pro V4.4.3 Native — 變焦穩定與收藏搜尋

基於 V4.4.2 完整原生專案。Bundle ID `tw.maintenance.camerapro.native`、相簿及本機照片資料格式、原有畫質與鏡頭設定均保留。網頁版不更新。這是原始碼更新包，不是已編譯 IPA。

## 修改
- 原生變焦改為單一目標與原生 session queue 定時器，約每 16ms 以對數倍率平滑靠近目標，避免每次觸控樣本反覆重新設定硬體 ramp。沒有變焦時停止定時器；停相機、重新啟動或實體控制介面啟動時取消；拍照前若尚未到達目標，完成最新已送出的目標後拍攝。目標限制於當前實體鏡頭可用倍率，沒有自動換鏡。
- 保留 V4.4.1 的觸控指令合併與固定預覽目標幀率策略。舊回應不可覆寫更新的倍率目標；失去 pointer capture 時清理手勢狀態。
- 省電待機不再使用中途變暗遮罩。雙指、單指持續操作、倍率轉盤或變焦請求仍進行時不啟動待機；放開後按原先設定的閒置時間停鏡頭。
- 設定站點名稱及浮水印快速站點面板均先顯示收藏，搜尋放在收藏下方；收藏過多時可在區塊中捲動。移除最近使用的 UI、資料追蹤及作業站點的最近使用建議，舊設定載入時忽略該欄位。
- 搜尋結果點 ☆ 加入收藏，立即清空搜尋、收合結果並將焦點留在搜尋欄，可連續輸入下一站；星號收藏不更改目前拍攝站名。收藏站點可直接切換或取消收藏。新增站名仍為底部收合功能。
- 不修改相簿手勢、浮水印動畫、2048/4096 雙畫質、曝光簡化、作業站點功能或本機照片資料結構。沒有後台上傳。

## Windows 更新
1. 先備份照片及設定，勿刪除舊 App。使用相同 Apple 帳號與 Sideloadly 設定覆蓋安裝。
2. GitHub Desktop 選 maintenance-camera-native / main → Fetch origin（有 Pull origin 先點）→ Show in Explorer。
3. 解壓 ZIP，將內容（含 .github、CameraPro、CameraPro.xcodeproj、scripts 等）覆蓋專案根目錄，保留 .git。
4. Summary: CameraPro V4.4.3 Native → Commit to main → Push origin。
5. https://github.com/lulu450352/maintenance-camera-native/blob/main/.github/workflows/build-ios.yml 確認版本。
6. https://github.com/lulu450352/maintenance-camera-native/actions/workflows/build-ios.yml → Run workflow → main，不要重跑舊版紀錄。
7. 編譯成功後下載 CameraPro-V4.4.3-IPA artifact，解壓 CameraPro-v4.4.3.ipa，Sideloadly 覆蓋安裝。

## 驗證與限制
- 以 Chromium 模擬 native bridge，使用觸控點擊收藏星號，驗證設定與浮水印站點面板的收藏順序、連續搜尋加入、清空、焦點保留、隱藏結果，以及最近使用移除。模擬強制逾時驗證操作中不待機、閒置後可待機。
- 實際發送 Chromium CDP 多指觸控事件驗證放大後反向縮小、倍率合併及觸控狀態清理，無 JavaScript 頁面錯誤。
- 對數插值數學測試驗證不超越目標、可反向追蹤並收斂。Node JavaScript 語法、Swift frontend 語法解析、ZIP 完整性通過。
- 由錄影可觀察取景跳動與省電遮罩；原生 ramp 反覆重設是程式層面的可能因素，不能單憑錄影確定全部原因。尚未使用 iOS SDK 正式編譯或 iPhone 實測，原生變焦及鍵盤保持手感仍需實機驗證。未部署到 GitHub。

