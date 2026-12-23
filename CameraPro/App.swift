import UIKit
import WebKit
import AVKit
import AVFoundation
import Vision
import PhotosUI
import UniformTypeIdentifiers
import ImageIO

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Camera Scene", sessionRole: connectingSceneSession.role)
        configuration.sceneClass = UIWindowScene.self
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = CameraController()
        self.window = window
        window.makeKeyAndVisible()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        (window?.rootViewController as? CameraController)?.foreground()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        (window?.rootViewController as? CameraController)?.background()
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        (window?.rootViewController as? CameraController)?.background()
        window = nil
    }
}

final class CameraController: UIViewController, WKScriptMessageHandlerWithReply, WKUIDelegate, WKNavigationDelegate, PHPickerViewControllerDelegate {
    private let engine = CameraEngine()
    private let store = PhotoStore()
    private var web: WKWebView!
    private var hardware: AVCaptureEventInteraction?
    private var layoutRect = CGRect.zero
    private var loaded = false
    private var previewWanted = false
    private var previewGeneration = 0
    private var sceneActive = false
    private var importReply: ((Any?,String?) -> Void)?
    private var importProviders: [NSItemProvider] = []
    private var importReading = false
    private var lastInterfaceOrientation: UIInterfaceOrientation?
    private var lastOrientationMessage = ""
    private var orientationPort = "right"
    private var watermarkAngle = 0
    private let lightImpact = UIImpactFeedbackGenerator(style:.light)
    private let mediumImpact = UIImpactFeedbackGenerator(style:.medium)
    private let heavyImpact = UIImpactFeedbackGenerator(style:.heavy)
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    private func impact(_ level:String) -> UIImpactFeedbackGenerator? {
        switch level { case "light":return lightImpact; case "medium":return mediumImpact; case "heavy":return heavyImpact;default:return nil }
    }
    private var appSettingsKey = "camera-pro-native-v4-settings"
    private var observers: [NSObjectProtocol] = []
    override var prefersStatusBarHidden: Bool { true }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .black
        engine.hardwareZoomChanged = { [weak self] value in self?.js("window.nativeZoomChanged?.(\(value))") }
        engine.hardwareControlsVisible = { [weak self] visible in self?.js("window.nativeControlsVisible?.(\(visible ? "true" : "false"))") }
        engine.preview.videoGravity = .resizeAspectFill
        view.layer.addSublayer(engine.preview)
        engine.preview.isHidden = true
        engine.preview.backgroundColor = UIColor.black.cgColor
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default();config.allowsInlineMediaPlayback = true
        config.setURLSchemeHandler(store,forURLScheme:"nativephoto")
        config.userContentController.addScriptMessageHandler(self,contentWorld:.page,name:"native")
        web = WKWebView(frame:.zero,configuration:config)
        web.isOpaque = false;web.backgroundColor = .clear;web.underPageBackgroundColor = .clear;web.scrollView.backgroundColor = .clear
        web.scrollView.contentInsetAdjustmentBehavior = .never;web.scrollView.bounces = false;web.scrollView.isScrollEnabled = false
        web.allowsLinkPreview = false
        web.uiDelegate = self;web.navigationDelegate = self
        web.translatesAutoresizingMaskIntoConstraints = false;view.addSubview(web)
        NSLayoutConstraint.activate([web.leadingAnchor.constraint(equalTo:view.safeAreaLayoutGuide.leadingAnchor),web.trailingAnchor.constraint(equalTo:view.safeAreaLayoutGuide.trailingAnchor),web.topAnchor.constraint(equalTo:view.safeAreaLayoutGuide.topAnchor),web.bottomAnchor.constraint(equalTo:view.safeAreaLayoutGuide.bottomAnchor)])
        if #available(iOS 17.2, *) {
            let handler: (AVCaptureEvent) -> Void = { [weak self] event in
                guard event.phase == .ended else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self = self, self.hardware?.isEnabled == true,
                          UIApplication.shared.applicationState == .active else { return }
                    self.web.evaluateJavaScript("window.nativeHardwareShutter?.()", completionHandler: nil)
                }
            }
            let interaction=AVCaptureEventInteraction(primary:handler,secondary:handler);interaction.isEnabled=false;view.addInteraction(interaction);hardware=interaction
        }
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        UIDevice.current.isBatteryMonitoringEnabled = true
        updateBattery()
        let nc=NotificationCenter.default
        observers.append(nc.addObserver(forName:ProcessInfo.thermalStateDidChangeNotification,object:nil,queue:.main){[weak self] _ in self?.engine.refreshPower()})
        observers.append(nc.addObserver(forName:Notification.Name("NSProcessInfoPowerStateDidChangeNotification"),object:nil,queue:.main){[weak self] _ in self?.engine.refreshPower()})
        observers.append(nc.addObserver(forName:UIDevice.batteryLevelDidChangeNotification,object:nil,queue:.main){[weak self] _ in self?.updateBattery()})
        observers.append(nc.addObserver(forName:UIDevice.batteryStateDidChangeNotification,object:nil,queue:.main){[weak self] _ in self?.updateBattery()})
        observers.append(nc.addObserver(forName:UIDevice.orientationDidChangeNotification,object:nil,queue:.main){[weak self] _ in self?.syncOrientation()})
        observers.append(nc.addObserver(forName:AVCaptureSession.wasInterruptedNotification,object:engine.session,queue:.main){[weak self] _ in
            guard let self=self else{return};self.engine.preview.isHidden=true;self.hardware?.isEnabled=false;self.js("window.nativeCameraInterrupted?.()")
        })
        observers.append(nc.addObserver(forName:AVCaptureSession.runtimeErrorNotification,object:engine.session,queue:.main){[weak self] _ in
            guard let self=self else{return};self.previewWanted=false;self.previewGeneration += 1;self.engine.preview.isHidden=true;self.hardware?.isEnabled=false;self.engine.invalidate();self.js("window.nativeCameraRuntimeError?.()")
        })
        observers.append(nc.addObserver(forName:AVCaptureSession.interruptionEndedNotification,object:engine.session,queue:.main){[weak self] _ in if self?.sceneActive == true { self?.foreground() }})
        if let file=Bundle.main.url(forResource:"index",withExtension:"html",subdirectory:"CameraWeb") { web.loadFileURL(file,allowingReadAccessTo:file.deletingLastPathComponent()) }
        else { web.loadHTMLString("<h1>App 資源缺失，請重新編譯</h1>",baseURL:nil) }
    }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) }; UIDevice.current.endGeneratingDeviceOrientationNotifications(); UIDevice.current.isBatteryMonitoringEnabled=false }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); updatePreviewFrame(); syncOrientation() }
    private func updatePreviewFrame() {
        guard web != nil else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let frame = layoutRect.offsetBy(dx:web.frame.minX,dy:web.frame.minY)
        if frame.width > 2 && frame.height > 2 && engine.preview.frame != frame { engine.preview.frame = frame }; CATransaction.commit()
    }
    private func syncOrientation() {
        // Camera sensor and preview remain in the same portrait coordinate system.
        // Only the overlay and individual icons follow the physical device.
        if let c=engine.preview.connection,c.isVideoOrientationSupported,c.videoOrientation != .portrait { c.videoOrientation = .portrait }
        if lastInterfaceOrientation != .portrait { lastInterfaceOrientation = .portrait; engine.orientation(.portrait) }
        switch UIDevice.current.orientation {
        case .landscapeLeft: orientationPort="right";watermarkAngle=90
        case .landscapeRight: orientationPort="left";watermarkAngle = -90
        case .portrait: watermarkAngle=0
        default: break
        }
        let message="window.nativeOrientation?.('\(orientationPort)',\(watermarkAngle))"
        if loaded && message != lastOrientationMessage { lastOrientationMessage=message;js(message) }
    }

    private func updateBattery() { let d=UIDevice.current; engine.setLowBattery(d.batteryLevel >= 0 && d.batteryLevel <= 0.20 && d.batteryState != .charging && d.batteryState != .full) }
    private func revealPreview421() {
        guard previewWanted, sceneActive, web != nil else { return }
        updatePreviewFrame()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        engine.preview.connection?.isEnabled = true
        engine.preview.isHidden = false
        CATransaction.commit()
        syncOrientation()
    }
    fileprivate func background() {
        sceneActive=false;previewWanted=false;previewGeneration += 1
        engine.preview.isHidden=true;hardware?.isEnabled=false;engine.stop();js("window.nativeBackground?.()")
    }
    fileprivate func foreground() {
        sceneActive=true
        if loaded { revealPreview421();js("window.nativeForeground?.()") }
    }
    private func js(_ code:String) { DispatchQueue.main.async { [weak self] in self?.web?.evaluateJavaScript(code,completionHandler:nil) } }
    // Suppress link/image previews while preserving text input and custom gestures.
    func webView(_ webView: WKWebView, contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo, completionHandler: @escaping (UIContextMenuConfiguration?) -> Void) {
        completionHandler(nil)
    }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) { loaded=true;lastOrientationMessage="";syncOrientation() }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loaded=false;previewWanted=false;previewGeneration += 1;engine.preview.isHidden=true;hardware?.isEnabled=false;engine.stop()
        importReply=nil;importProviders.removeAll();webView.reload()
    }
    func picker(_ picker:PHPickerViewController,didFinishPicking results:[PHPickerResult]) {
        importProviders=results.map{$0.itemProvider}
        let reply=importReply;importReply=nil
        picker.dismiss(animated:true){reply?(results.count,nil)}
    }
    private func normalizedImport(_ data:Data) throws -> Data {
        guard let source=CGImageSourceCreateWithData(data as CFData,nil),
              let image=CGImageSourceCreateThumbnailAtIndex(source,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true,
                kCGImageSourceThumbnailMaxPixelSize:4096,
                kCGImageSourceShouldCacheImmediately:true
              ] as CFDictionary) else {throw CameraFailure(message:"照片無法解碼")}
        let out=NSMutableData()
        guard let dest=CGImageDestinationCreateWithData(out as CFMutableData,UTType.jpeg.identifier as CFString,1,nil) else {throw CameraFailure(message:"照片轉換失敗")}
        CGImageDestinationAddImage(dest,image,[kCGImageDestinationLossyCompressionQuality:0.97] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {throw CameraFailure(message:"照片轉換失敗")}
        return out as Data
    }
    func webView(_ webView:WKWebView,decidePolicyFor navigationAction:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void) {
        guard let u=navigationAction.request.url else {decisionHandler(.cancel);return}
        decisionHandler(u.isFileURL || u.scheme=="about" || u.scheme=="nativephoto" ? .allow:.cancel)
    }
    func webView(_ webView:WKWebView,runJavaScriptAlertPanelWithMessage message:String,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping()->Void) {
        let a=UIAlertController(title:"維運相機 Pro",message:message,preferredStyle:.alert);a.addAction(UIAlertAction(title:"確定",style:.default){_ in completionHandler()});present(a,animated:true)
    }
    func webView(_ webView:WKWebView,runJavaScriptConfirmPanelWithMessage message:String,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping(Bool)->Void) {
        let a=UIAlertController(title:"確認",message:message,preferredStyle:.alert);a.addAction(UIAlertAction(title:"取消",style:.cancel){_ in completionHandler(false)});a.addAction(UIAlertAction(title:"確定",style:.default){_ in completionHandler(true)});present(a,animated:true)
    }
    func webView(_ webView:WKWebView,runJavaScriptTextInputPanelWithPrompt prompt:String,defaultText:String?,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping(String?)->Void) {
        let a=UIAlertController(title:prompt,message:nil,preferredStyle:.alert);a.addTextField{$0.text=defaultText};a.addAction(UIAlertAction(title:"取消",style:.cancel){_ in completionHandler(nil)});a.addAction(UIAlertAction(title:"確定",style:.default){_ in completionHandler(a.textFields?.first?.text)});present(a,animated:true)
    }
    private func presentFile(_ url:URL,completion:@escaping()->Void) {
        DispatchQueue.main.async {
            let a=UIActivityViewController(activityItems:[url],applicationActivities:nil)
            if let p=a.popoverPresentationController {p.sourceView=self.view;p.sourceRect=CGRect(x:self.view.bounds.midX,y:self.view.bounds.midY,width:1,height:1)}
            a.completionWithItemsHandler={_,_,_,_ in try? FileManager.default.removeItem(at:url.deletingLastPathComponent());completion()}
            self.present(a,animated:true)
        }
    }
    private func tempFile(_ name:String) throws -> URL {
        let safe=(name as NSString).lastPathComponent
        guard !safe.isEmpty,safe != ".",safe != ".." else {throw CameraFailure(message:"無效檔名")}
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent("export-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true);return dir.appendingPathComponent(safe)
    }
    func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping(Any?,String?)->Void) {
        guard message.frameInfo.isMainFrame,let b=message.body as? [String:Any],let op=b["op"] as? String else {replyHandler(nil,"無效請求");return}
        let ok:(Any?)->Void={v in DispatchQueue.main.async{replyHandler(v ?? NSNull(),nil)}}
        let fail:(Error)->Void={e in DispatchQueue.main.async{replyHandler(nil,e.localizedDescription)}}
        func finish<T>(_ result:Result<T,Error>) {switch result{case .success(let value):ok(value);case .failure(let e):fail(e)}}
        func number(_ k:String,_ def:Double=0)->Double{(b[k] as? NSNumber)?.doubleValue ?? def}
        switch op {
        case "rect": layoutRect=CGRect(x:number("x"),y:number("y"),width:max(0,number("w")),height:max(0,number("h")));updatePreviewFrame();ok(true)
        case "start":
            guard UIApplication.shared.applicationState != .background else {fail(CameraFailure(message:"App 不在前景"));return}
            previewWanted=true;previewGeneration += 1;let generation=previewGeneration
            engine.start(front:b["front"] as? Bool ?? false,macro:b["macro"] as? Bool ?? false,profile:b["profile"] as? String ?? "balanced",zoom:number("zoom",1),torch:b["torch"] as? String ?? "off",previewFPS:number("fps",30)) { result in
                DispatchQueue.main.async {
                    if generation == self.previewGeneration {
                        if case .success = result { self.revealPreview421() }
                        else { self.previewWanted=false;self.engine.preview.isHidden=true }
                    }
                    finish(result)
                }
            }
        case "previewResume": revealPreview421();ok(true)
        case "previewRebuild":
            previewWanted=false;previewGeneration += 1;let generation=previewGeneration
            engine.preview.isHidden=true;hardware?.isEnabled=false;engine.invalidate()
            engine.queue.async {
                DispatchQueue.main.async {
                    if generation == self.previewGeneration {
                        CATransaction.begin();CATransaction.setDisableActions(true)
                        self.engine.preview.session=nil;self.engine.preview.session=self.engine.session
                        self.engine.preview.videoGravity = .resizeAspectFill
                        CATransaction.commit()
                    }
                    ok(true)
                }
            }
        case "cameraHealth":
            engine.queue.async {
                let running=self.engine.session.isRunning, interrupted=self.engine.session.isInterrupted
                let rateInfo = self.engine.previewRateInfo().merging(self.engine.lensState()) { _, lens in lens }
                DispatchQueue.main.async {
                    let layer=self.engine.preview
                    var state = rateInfo
                    state["running"] = running; state["interrupted"] = interrupted
                    state["previewing"] = layer.isPreviewing; state["visible"] = !layer.isHidden && layer.bounds.width > 2 && layer.bounds.height > 2
                    ok(state)
                }
            }
        case "pickImports":
            guard importReply == nil, !importReading, presentedViewController == nil else {fail(CameraFailure(message:"照片選擇器忙碌"));return}
            importProviders.removeAll()
            var config=PHPickerConfiguration()
            config.filter = .images
            config.selectionLimit=20
            config.preferredAssetRepresentationMode = .current
            let picker=PHPickerViewController(configuration:config);picker.delegate=self
            importReply=replyHandler;present(picker,animated:true)
        case "nextImport":
            guard !importReading,!importProviders.isEmpty else {fail(CameraFailure(message:"沒有待匯入照片"));return}
            let provider=importProviders.removeFirst()
            guard let type=provider.registeredTypeIdentifiers.first(where:{UTType($0)?.conforms(to:.image)==true}) else {fail(CameraFailure(message:"不支援此照片格式"));return}
            importReading=true
            provider.loadFileRepresentation(forTypeIdentifier:type){[weak self] url,error in
                guard let self=self else{return}
                do {
                    if let error=error{throw error}
                    guard let url=url else{throw CameraFailure(message:"無法取得照片")}
                    let data=try Data(contentsOf:url,options:.mappedIfSafe)
                    let jpeg=try self.normalizedImport(data)
                    DispatchQueue.main.async{self.importReading=false;ok(jpeg.base64EncodedString())}
                }catch{DispatchQueue.main.async{self.importReading=false;fail(error)}}
            }
        case "clearImports":importProviders.removeAll();ok(true)
        case "stop":previewWanted=false;previewGeneration += 1;engine.preview.isHidden=true;hardware?.isEnabled=false;engine.stop();ok(true)
        case "zoom":engine.zoom(number("value",1),discrete:b["discrete"] as? Bool ?? false,immediate:b["immediate"] as? Bool ?? false){finish($0)}
        case "torch":engine.torch(b["mode"] as? String ?? "off"){e in if let e=e{fail(e)}else{ok(true)}}
        case "focus":let p=CGPoint(x:number("x")-layoutRect.minX,y:number("y")-layoutRect.minY);let sensor=engine.preview.captureDevicePointConverted(fromLayerPoint:p);engine.focus(sensor,lock:b["lock"] as? Bool ?? false){finish($0)}
        case "fps":engine.frameRate(number("value",30)){ok($0)}
        case "manualFocus":engine.manualFocus(Float(number("value",0.5))){e in if let e=e{fail(e)}else{ok(true)}}
        case "autoFocus":engine.autoFocus{e in if let e=e{fail(e)}else{ok(true)}}
        case "hardware":hardware?.isEnabled=(b["enabled"] as? Bool ?? false) && UIApplication.shared.applicationState == .active && !engine.preview.isHidden;ok(true)
        case "haptic":impact(b["level"] as? String ?? "off")?.impactOccurred();ok(true)
        case "capture":
            let feedback = impact(b["haptic"] as? String ?? "medium")
            feedback?.prepare()
            engine.capture(profile:b["profile"] as? String ?? "balanced",torch:b["torch"] as? String ?? "off",willCapture:{[weak self] in
                DispatchQueue.main.async { [weak self] in
                    guard let self=self, UIApplication.shared.applicationState == .active else { return }
                    feedback?.impactOccurred();feedback?.prepare();self.js("window.nativeShutterFeedback?.()")
                }
            }){r in switch r{case .success(let d):ok(["jpeg":d.base64EncodedString()]);case .failure(let e):fail(e)}}
        case "openSettings":
            if let url=URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url);ok(true) } else { ok(false) }
        case "settingsGet":ok(UserDefaults.standard.dictionary(forKey:appSettingsKey))
        case "settingsSet":if let v=b["value"] as? [String:Any],PropertyListSerialization.propertyList(v,isValidFor:.binary){UserDefaults.standard.set(v,forKey:appSettingsKey);ok(true)}else{fail(CameraFailure(message:"設定格式錯誤"))}
        case "photosPermission":store.permission{allowed in if allowed{ok(true)}else{fail(CameraFailure(message:"請開啟照片加入權限"))}}
        case "savePhotos":store.saveToPhotos(b["files"] as? [[String:Any]] ?? []){finish($0)}
        case "simulationOCR":
            guard let id=b["id"] as? String else {fail(CameraFailure(message:"找不到來源照片"));return}
            store.queue.async {
                do {
                    let data=try Data(contentsOf:self.store.file(id,"original"))
                    let request=VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.usesLanguageCorrection = false
                    request.recognitionLanguages = ["en-US"]
                    try VNImageRequestHandler(data:data,options:[:]).perform([request])
                    var words:[[String:Any]]=[]
                    for observation in request.results ?? [] {
                        guard let candidate=observation.topCandidates(1).first else {continue}
                        let line=candidate.string
                        let regex=try NSRegularExpression(pattern:"[A-Za-z0-9]+")
                        for match in regex.matches(in:line,range:NSRange(line.startIndex...,in:line)) {
                            guard let range=Range(match.range,in:line), let box=try? candidate.boundingBox(for:range) else {continue}
                            let r=box.boundingBox
                            words.append(["text":String(line[range]),"x":Double(r.minX),"y":Double(1-r.maxY),"w":Double(r.width),"h":Double(r.height)])
                        }
                    }
                    ok(words)
                } catch {fail(error)}
            }
        case "put","all","get","remove","deleted","restoreDeleted","purgeDeleted","freeSpace","storageSize","backup","exportFile":
            store.queue.async {
                do {
                    switch op {
                    case "put":guard let r=b["record"] as? [String:Any],let o=b["original"] as? String,let m=b["marked"] as? String,let ob=Data(base64Encoded:o),let mb=Data(base64Encoded:m) else{throw CameraFailure(message:"無效照片資料")};try self.store.put(r,original:ob,marked:mb);ok(true)
                    case "all":ok(try self.store.all())
                    case "get":let id=b["id"] as? String ?? "";let dir=try self.store.folder(id);if FileManager.default.fileExists(atPath:dir.path){ok(try self.store.get(id))}else{ok(nil)}
                    case "remove":try self.store.remove(b["ids"] as? [String] ?? []);ok(true)
                    case "storageSize":ok(self.store.size())
                    case "freeSpace":ok(self.store.freeSpace())
                    case "deleted":ok(try self.store.deleted())
                    case "restoreDeleted":try self.store.restore(b["ids"] as? [String] ?? []);ok(true)
                    case "purgeDeleted":try self.store.purge(b["ids"] as? [String] ?? []);ok(true)
                    case "exportFile":guard let s=b["base64"] as? String,let d=Data(base64Encoded:s) else{throw CameraFailure(message:"無效匯出資料")};let u=try self.tempFile(b["name"] as? String ?? "export.json");try d.write(to:u);self.presentFile(u){ok(true)}
                    case "backup":
                        let u=try self.tempFile("camera-v4-backup-\(Int(Date().timeIntervalSince1970)).json")
                        FileManager.default.createFile(atPath:u.path,contents:nil)
                        let h=try FileHandle(forWritingTo:u);defer{try? h.close()}
                        try h.write(contentsOf:Data("{\"version\":2,\"settings\":".utf8));try h.write(contentsOf:JSONSerialization.data(withJSONObject:b["settings"] as? [String:Any] ?? [:]));try h.write(contentsOf:Data(",\"photos\":[".utf8))
                        let rs=try self.store.all();for (i,r) in rs.enumerated(){guard let id=r["id"] as? String else{continue};var full=try self.store.get(id);for k in ["original","marked"]{full[k]="data:image/jpeg;base64,"+(full[k] as? String ?? "")};if i>0{try h.write(contentsOf:Data(",".utf8))};try h.write(contentsOf:JSONSerialization.data(withJSONObject:full))}
                        try h.write(contentsOf:Data("]}".utf8));try h.synchronize();self.presentFile(u){ok(true)}
                    default:break
                    }
                } catch {fail(error)}
            }
        default:fail(CameraFailure(message:"未支援的功能"))
        }
    }
}
