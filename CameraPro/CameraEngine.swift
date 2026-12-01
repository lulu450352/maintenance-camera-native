import UIKit
import AVFoundation

struct CameraFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class CameraEngine: NSObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    lazy var preview = AVCaptureVideoPreviewLayer(session: session)
    let queue = DispatchQueue(label: "camera.session", qos: .userInitiated)
    private let output = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var input: AVCaptureDeviceInput?
    private var pending: ((Result<Data, Error>) -> Void)?
    private var pendingID: Int64?
    private var pendingPhoto: Result<Data, Error>?
    private var captureFeedback: (() -> Void)?
    private var multiplier: CGFloat = 1
    private var profile = "balanced"
    private var isMacro = false
    private var videoOrientation: AVCaptureVideoOrientation = .portrait
    private var isFront = false
    private var torchMode = "off"
    private var configured = false
    private var fps: Double = 0
    private var tapFocusGeneration = 0
    private var tapFocusActive = false
    private var lastTapFocusAt = Date.distantPast

    func start(front: Bool, macro: Bool, profile: String, zoom: Double, torch: String, completion: @escaping (Result<[String: Any], Error>) -> Void) {
        let run = { [weak self] in
            guard let self = self else { return }
            self.queue.async {
                do {
                    // Reuse the configured input/output on standby wake or repeated start.
                    if self.configured, self.device != nil, self.input != nil, self.isFront == front, self.isMacro == macro, self.profile == profile {
                        if !self.session.isRunning { self.session.startRunning() }
                        guard self.session.isRunning else { throw CameraFailure(message: "相機未成功啟動") }
                        let z = try self.setZoomLocked(zoom)
                        try self.torchLocked(torch)
                        completion(.success(self.info(z:z))); return
                    }
                    self.tapFocusGeneration += 1; self.tapFocusActive = false
                    self.session.beginConfiguration()
                    do {
                        if let old = self.input { self.session.removeInput(old) }
                        self.input = nil; self.device = nil
                        if !self.configured {
                            guard self.session.canAddOutput(self.output) else { throw CameraFailure(message: "無法建立靜態相片輸出") }
                            self.session.addOutput(self.output); self.configured = true
                        }
                        let position: AVCaptureDevice.Position = front ? .front : .back
                        let candidates: [AVCaptureDevice.DeviceType] = front ? [.builtInTrueDepthCamera, .builtInWideAngleCamera] : macro ? [.builtInUltraWideCamera] : [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
                        guard let d = candidates.compactMap({ AVCaptureDevice.default($0, for: .video, position: position) }).first else { throw CameraFailure(message: macro ? "此裝置沒有可用的超廣角鏡頭，請關閉微距模式" : "找不到相機") }
                        let i = try AVCaptureDeviceInput(device: d)
                        guard self.session.canAddInput(i) else { throw CameraFailure(message: "無法使用選擇的鏡頭") }
                        self.session.addInput(i); if self.session.canSetSessionPreset(.photo) { self.session.sessionPreset = .photo }; self.input = i; self.device = d; self.isFront = front; self.profile = profile; self.isMacro = macro
                        if #available(iOS 18.0, *) { self.multiplier = max(0.01, d.displayVideoZoomFactorMultiplier) }
                        else { self.multiplier = (!front && (d.deviceType == .builtInUltraWideCamera || d.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }))) ? 0.5 : 1 }
                        if macro && !front && d.deviceType == .builtInUltraWideCamera { self.multiplier = 0.5 }
                        self.output.maxPhotoQualityPrioritization = .quality
                        try d.lockForConfiguration()
                        if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
                        if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
                        if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
                        d.isSubjectAreaChangeMonitoringEnabled = true
                        d.unlockForConfiguration()
                        self.session.commitConfiguration()
                    } catch { self.session.commitConfiguration(); throw error }
                    // Apply the frame rate only if the active format actually supports it.
                    if let d = self.device {
                        if let size = d.activeFormat.supportedMaxPhotoDimensions.max(by: { Int64($0.width)*Int64($0.height) < Int64($1.width)*Int64($1.height) }) { self.output.maxPhotoDimensions = size }
                        let target: Double = profile == "eco" ? 15 : 30
                        try d.lockForConfiguration()
                        let ranges = d.activeFormat.videoSupportedFrameRateRanges
                        if let range = ranges.min(by: { abs(min(max(target,$0.minFrameRate),$0.maxFrameRate)-target) < abs(min(max(target,$1.minFrameRate),$1.maxFrameRate)-target) }) {
                            let selected = min(max(target, range.minFrameRate), range.maxFrameRate)
                            let duration = CMTime(value: 1_000, timescale: Int32((selected * 1_000).rounded()))
                            d.activeVideoMinFrameDuration = duration; d.activeVideoMaxFrameDuration = duration; self.fps = selected
                        }
                        d.unlockForConfiguration()
                    }
                    if !self.session.isRunning { self.session.startRunning() }
                    guard self.session.isRunning else { throw CameraFailure(message: "相機未成功啟動") }
                    let z = try self.setZoomLocked(zoom)
                    try self.torchLocked(torch)
                    completion(.success(self.info(z: z)))
                } catch { if self.session.isRunning { self.session.stopRunning() }; completion(.failure(error)) }
            }
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run()
        case .notDetermined: AVCaptureDevice.requestAccess(for: .video) { if $0 { run() } else { completion(.failure(CameraFailure(message: "請允許相機權限"))) } }
        default: completion(.failure(CameraFailure(message: "請到 iPhone 設定開啟相機權限")))
        }
    }
    func stop() { queue.async { [weak self] in guard let self = self else { return }; self.restoreContinuousFocus(force: true); try? self.torchLocked("off"); if self.session.isRunning { self.session.stopRunning() } } }
    private func info(z: Double) -> [String: Any] {
        guard let d = device else { return [:] }
        return ["device":d.localizedName, "min":Double(d.minAvailableVideoZoomFactor*multiplier), "max":min(20,Double(d.maxAvailableVideoZoomFactor*multiplier)), "zoom":z, "fps":Int(fps.rounded()), "focus":d.isFocusPointOfInterestSupported, "manual":d.isLockingFocusWithCustomLensPositionSupported, "torch":d.hasTorch]
    }
    private func setZoomLocked(_ value: Double) throws -> Double {
        guard let d = device else { throw CameraFailure(message: "鏡頭尚未啟動") }
        try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
        let upper = max(d.minAvailableVideoZoomFactor,min(d.maxAvailableVideoZoomFactor,20/multiplier))
        let target = min(upper, max(d.minAvailableVideoZoomFactor, CGFloat(value)/multiplier))
        if abs(d.videoZoomFactor-target) > 0.0005 { d.videoZoomFactor = target }
        return Double(d.videoZoomFactor*multiplier)
    }
    func zoom(_ value: Double, done: @escaping (Result<Double,Error>) -> Void) { queue.async { do { done(.success(try self.setZoomLocked(value))) } catch { done(.failure(error)) } } }
    private func torchLocked(_ mode: String) throws {
        torchMode = mode
        guard let d = device, d.hasTorch else { return }
        try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
        if mode == "on", d.isTorchAvailable { try d.setTorchModeOn(level: min(0.5, AVCaptureDevice.maxAvailableTorchLevel)) }
        else if d.isTorchModeSupported(.off) { d.torchMode = .off }
    }
    func torch(_ mode: String, done: @escaping (Error?) -> Void) { queue.async { do { try self.torchLocked(mode); done(nil) } catch { done(error) } } }
    func orientation(_ orientation: AVCaptureVideoOrientation) {
        queue.async { self.videoOrientation = orientation }
    }
    private func restoreContinuousFocus(force: Bool = false) {
        tapFocusGeneration += 1
        guard tapFocusActive || force else { return }
        tapFocusActive = false
        guard let d = device else { return }
        do {
            try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5) }
            if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = CGPoint(x: 0.5, y: 0.5) }
            if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            d.isSubjectAreaChangeMonitoringEnabled = true
        } catch { /* keep camera usable if the device is unavailable */ }
    }
    func focus(_ p: CGPoint, done: @escaping (Result<Bool,Error>) -> Void) {
        queue.async {
            guard let d = self.device else { done(.success(false)); return }
            do {
                try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
                let point = CGPoint(x: min(1,max(0,p.x)), y: min(1,max(0,p.y)))
                var ok = false
                if d.isFocusPointOfInterestSupported {
                    d.focusPointOfInterest = point
                    if d.isFocusModeSupported(.autoFocus) { d.focusMode = .autoFocus; ok = true }
                    else if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus; ok = true }
                }
                if d.isExposurePointOfInterestSupported && d.isExposureModeSupported(.continuousAutoExposure) { d.exposurePointOfInterest = point; d.exposureMode = .continuousAutoExposure }
                self.tapFocusActive = ok
                self.lastTapFocusAt = Date()
                self.tapFocusGeneration += 1
                let generation = self.tapFocusGeneration
                // After the initial acquisition, track continuously at the selected point.
                if ok {
                    self.queue.asyncAfter(deadline: .now() + 1.2) { [weak self, weak d] in
                        guard let self = self, let d = d, self.device === d, self.tapFocusGeneration == generation, self.pending == nil, d.isFocusModeSupported(.continuousAutoFocus) else { return }
                        do { try d.lockForConfiguration(); d.focusMode = .continuousAutoFocus; d.unlockForConfiguration() } catch { }
                    }
                }
                done(.success(ok))
            } catch { done(.failure(error)) }
        }
    }
    func manualFocus(_ value: Float, done: @escaping (Error?) -> Void) {
        queue.async { do { guard let d = self.device, d.isLockingFocusWithCustomLensPositionSupported else { throw CameraFailure(message: "此鏡頭不支援手動焦距") }; try d.lockForConfiguration(); self.tapFocusGeneration += 1; self.tapFocusActive = false; d.setFocusModeLocked(lensPosition: max(0,min(1,value)), completionHandler: nil); d.unlockForConfiguration(); done(nil) } catch { done(error) } }
    }
    func autoFocus(done: @escaping (Error?) -> Void) { queue.async { do { guard let d = self.device else { throw CameraFailure(message:"鏡頭尚未啟動") }; self.restoreContinuousFocus(); try d.lockForConfiguration(); if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }; d.unlockForConfiguration(); done(nil) } catch { done(error) } } }
    func capture(profile: String, torch: String, willCapture: @escaping () -> Void, done: @escaping (Result<Data,Error>) -> Void) {
        queue.async {
            guard self.session.isRunning, self.pending == nil else { done(.failure(CameraFailure(message:"相機未就緒或正在拍照"))); return }
            self.pending = done; self.pendingPhoto = nil; self.pendingID = nil; self.captureFeedback = willCapture
            let take = { [weak self] in
                guard let self = self, self.pending != nil else { return }
                guard self.session.isRunning else { self.finish(.failure(CameraFailure(message:"相機已停止"))); return }
                if let c = self.output.connection(with: .video) { if c.isVideoOrientationSupported { c.videoOrientation = self.videoOrientation }; if c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = self.isFront } }
                let s = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                s.photoQualityPrioritization = profile == "eco" ? .speed : profile == "detail" ? .quality : .balanced
                if #available(iOS 16.0, *) {
                    let maxSize = self.output.maxPhotoDimensions
                    s.maxPhotoDimensions = maxSize
                    if profile != "detail", let d = self.device {
                        let eligible = d.activeFormat.supportedMaxPhotoDimensions.filter { $0.width <= maxSize.width && $0.height <= maxSize.height }
                        if let smaller = eligible.min(by: { Int64($0.width)*Int64($0.height) < Int64($1.width)*Int64($1.height) }) { s.maxPhotoDimensions = smaller }
                    }
                }
                if torch == "auto", self.output.supportedFlashModes.contains(.auto) { s.flashMode = .auto }
                else { s.flashMode = .off }
                self.pendingID = s.uniqueID; self.output.capturePhoto(with: s, delegate: self)
            }
            // Detail captures wait for actual autofocus settling, with a finite timeout.
            // Normal captures retain the fast shutter path and continuous autofocus.
            if profile == "detail" {
                let started = DispatchTime.now().uptimeNanoseconds
                func waitForFocus() {
                    guard self.pending != nil else { return }
                    guard self.session.isRunning else { take(); return }
                    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000_000
                    let recentTap = self.tapFocusActive && Date().timeIntervalSince(self.lastTapFocusAt) < 0.12
                    if elapsed < 0.65 && (self.device?.isAdjustingFocus == true || recentTap) {
                        self.queue.asyncAfter(deadline: .now() + 0.035) { waitForFocus() }
                    } else { take() }
                }
                waitForFocus()
            } else if self.device?.isAdjustingFocus == true && profile != "eco" {
                self.queue.asyncAfter(deadline: .now() + 0.08, execute: take)
            } else { take() }
        }
    }
    private func finish(_ result: Result<Data, Error>) {
        let p = pending; pending = nil; pendingID = nil; pendingPhoto = nil; captureFeedback = nil; restoreContinuousFocus(); p?(result)
    }
    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        queue.async { guard self.pendingID == resolvedSettings.uniqueID else { return }; self.captureFeedback?(); self.captureFeedback = nil }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        queue.async {
            guard self.pendingID == photo.resolvedSettings.uniqueID else { return }
            if let e = error { self.pendingPhoto = .failure(e) }
            else if let data = photo.fileDataRepresentation() { self.pendingPhoto = .success(data) }
            else { self.pendingPhoto = .failure(CameraFailure(message:"無法取得靜態照片")) }
        }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        queue.async {
            guard self.pendingID == resolvedSettings.uniqueID else { return }
            if let error = error { self.finish(.failure(error)) }
            else { self.finish(self.pendingPhoto ?? .failure(CameraFailure(message:"未收到靜態照片"))) }
        }
    }
}
