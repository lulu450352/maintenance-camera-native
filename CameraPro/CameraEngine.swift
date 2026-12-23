import UIKit
import AVFoundation

struct CameraFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class CameraEngine: NSObject, AVCapturePhotoCaptureDelegate, AVCaptureSessionControlsDelegate {
    var hardwareZoomChanged: ((Double) -> Void)?
    var hardwareControlsVisible: ((Bool) -> Void)?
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
    private var needsRebuild = false
    private var fps: Double = 0
    private var tapFocusGeneration = 0
    private var tapFocusActive = false
    private var focusLocked = false
    private var requestedFPS: Double = 30
    private var lowBattery = false
    private var lastTapFocusAt = Date.distantPast
    private var zoomTarget: CGFloat?
    private var zoomTimer: DispatchSourceTimer?
    private var zoomTickAt: UInt64 = 0
    private var hardwareControlActive = false

    func start(front: Bool, macro: Bool, profile: String, zoom: Double, torch: String, previewFPS: Double, completion: @escaping (Result<[String: Any], Error>) -> Void) {
        let run = { [weak self] in
            guard let self = self else { return }
            self.queue.async {
                do {
                    self.stopZoomTracking()
                    self.hardwareControlActive = false
                    // Reuse the configured input/output on standby wake or repeated start.
                    if self.configured, !self.needsRebuild, self.device != nil, self.input != nil, self.isFront == front, !self.isMacro {
                        self.profile = profile
                        self.applyFrameRateLocked(profile == "eco" ? 15 : previewFPS)
                        if !self.session.isRunning { self.session.startRunning() }
                        guard self.session.isRunning else { throw CameraFailure(message: "相機未成功啟動") }
                        let z = try self.setZoomLocked(zoom)
                        try self.torchLocked(torch)
                        completion(.success(self.info(z:z))); return
                    }
                    self.tapFocusGeneration += 1; self.tapFocusActive = false; self.focusLocked = false
                    self.session.beginConfiguration()
                    do {
                        if self.session.supportsControls { for control in self.session.controls { self.session.removeControl(control) } }
                        if let old = self.input { self.session.removeInput(old) }
                        self.input = nil; self.device = nil
                        if !self.configured {
                            guard self.session.canAddOutput(self.output) else { throw CameraFailure(message: "無法建立靜態相片輸出") }
                            self.session.addOutput(self.output); self.configured = true
                        }
                        let position: AVCaptureDevice.Position = front ? .front : .back
                        let candidates: [AVCaptureDevice.DeviceType] = front ? [.builtInTrueDepthCamera, .builtInWideAngleCamera] : [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera]
                        guard let d = candidates.compactMap({ AVCaptureDevice.default($0, for: .video, position: position) }).first else { throw CameraFailure(message: "找不到相機") }
                        let i = try AVCaptureDeviceInput(device: d)
                        guard self.session.canAddInput(i) else { throw CameraFailure(message: "無法使用選擇的鏡頭") }
                        self.session.addInput(i); if self.session.canSetSessionPreset(.photo) { self.session.sessionPreset = .photo }; self.input = i; self.device = d; self.fps = 0; self.isFront = front; self.profile = profile; self.isMacro = false
                        // Explicit physical lenses: main and front use their native 1x; ultra-wide starts at 0.5x.
                        // Use one virtual capture input; its first switch-over corresponds to the wide lens.
                        let hasUltra = !front && d.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera }
                        let wideFactor = d.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue ?? 1
                        self.multiplier = hasUltra && wideFactor > 1 ? CGFloat(1 / wideFactor) : 1
                        self.output.maxPhotoQualityPrioritization = .quality
                        try d.lockForConfiguration()
                        // Select a 60-fps-capable equivalent only during initial input setup.
                        // Do not trade away photo sizes, sensor binning, pixel format or preview geometry.
                        // Preserve the system-selected photo format for stable zoom.
                        if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
                        if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
                        if d.minExposureTargetBias <= 0 && d.maxExposureTargetBias >= 0 { d.setExposureTargetBias(0, completionHandler:nil) }
                        if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
                        d.isSubjectAreaChangeMonitoringEnabled = true
                        d.unlockForConfiguration()
                        if #available(iOS 17.0, *) {
                            if self.output.isZeroShutterLagSupported { self.output.isZeroShutterLagEnabled = true }
                            if self.output.isZeroShutterLagEnabled && self.output.isResponsiveCaptureSupported { self.output.isResponsiveCaptureEnabled = true }
                            if self.output.isResponsiveCaptureEnabled && self.output.isFastCapturePrioritizationSupported { self.output.isFastCapturePrioritizationEnabled = true }
                        }
                        self.configureHardwareControls(d)
                        self.session.commitConfiguration();self.needsRebuild=false
                    } catch { self.session.commitConfiguration(); throw error }
                    // Apply the frame rate only if the active format actually supports it.
                    if let d = self.device {
                        if let size = d.activeFormat.supportedMaxPhotoDimensions.max(by: { Int64($0.width)*Int64($0.height) < Int64($1.width)*Int64($1.height) }) { self.output.maxPhotoDimensions = size }
                        self.applyFrameRateLocked(profile == "eco" ? 15 : previewFPS)
                    }
                    if !self.session.isRunning { self.session.startRunning() }
                    guard self.session.isRunning else { throw CameraFailure(message: "相機未成功啟動") }
                    let z = try self.setZoomLocked(zoom)
                    try self.torchLocked(torch)
                    completion(.success(self.info(z: z)))
                } catch { self.needsRebuild = true; if self.session.isRunning { self.session.stopRunning() }; completion(.failure(error)) }
            }
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run()
        case .notDetermined: AVCaptureDevice.requestAccess(for: .video) { if $0 { run() } else { completion(.failure(CameraFailure(message: "請允許相機權限"))) } }
        default: completion(.failure(CameraFailure(message: "請到 iPhone 設定開啟相機權限")))
        }
    }
    private func configureHardwareControls(_ d: AVCaptureDevice) {
        guard session.supportsControls else { return }
        session.setControlsDelegate(self, queue:queue)
        let m = multiplier
        let zoomControl = AVCaptureSystemZoomSlider(device:d) { [weak self, weak d] factor in
            guard let self = self, let d = d, self.hardwareControlActive, self.device === d, self.session.isRunning else { return }
            self.hardwareZoomChanged?(Double(factor)*Double(m))
        }
        let controls: [AVCaptureControl] = [zoomControl]
        for control in controls where session.canAddControl(control) { session.addControl(control) }
    }
    func sessionControlsDidBecomeActive(_ session: AVCaptureSession) {
        hardwareControlActive = true; stopZoomTracking()
        if let d = device, d.isRampingVideoZoom { do { try d.lockForConfiguration(); d.cancelVideoZoomRamp(); d.unlockForConfiguration() } catch {} }
    }
    func sessionControlsWillEnterFullscreenAppearance(_ session: AVCaptureSession) { hardwareControlsVisible?(true) }
    func sessionControlsWillExitFullscreenAppearance(_ session: AVCaptureSession) { hardwareControlsVisible?(false) }
    func sessionControlsDidBecomeInactive(_ session: AVCaptureSession) { hardwareControlActive = false; hardwareControlsVisible?(false) }
    // Must be called inside session configuration and with the device locked.
    private func selectCompatiblePreviewFormatLocked(_ d: AVCaptureDevice) {
        let original = d.activeFormat
        func supports(_ f: AVCaptureDevice.Format, _ rate: Double) -> Bool {
            f.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= rate + 0.01 && $0.maxFrameRate >= rate - 0.01 }
        }
        guard !supports(original, 60) else { return }
        let originalVideo = CMVideoFormatDescriptionGetDimensions(original.formatDescription)
        let originalSubtype = CMFormatDescriptionGetMediaSubType(original.formatDescription)
        let originalSizes = original.supportedMaxPhotoDimensions
        guard !originalSizes.isEmpty else { return }
        if let candidate = d.formats.first(where: { f in
            let video = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            return video.width == originalVideo.width && video.height == originalVideo.height &&
                CMFormatDescriptionGetMediaSubType(f.formatDescription) == originalSubtype &&
                f.isVideoBinned == original.isVideoBinned &&
                (!original.isVideoHDRSupported || f.isVideoHDRSupported) &&
                supports(f, 30) && supports(f, 60) &&
                originalSizes.allSatisfy { size in f.supportedMaxPhotoDimensions.contains { $0.width == size.width && $0.height == size.height } }
        }) {
            d.activeFormat = candidate
        }
    }
    // Battery percentage alone must not silently throttle the camera to 15 fps.
    private func previewLimit() -> (Double, String) {
        let thermal = ProcessInfo.processInfo.thermalState
        if thermal == .critical { return (15, "嚴重過熱保護") }
        if thermal == .serious { return (30, "過熱保護") }
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return (30, "系統低耗電模式") }
        if multiplier < 1 { return (30, "多鏡頭穩定預覽") }
        return (60, "")
    }
    // Read on the session queue. This is the configured rate, not a measured delivered FPS.
    func previewRateInfo() -> [String: Any] {
        let (limit, reason) = previewLimit()
        return ["fps": fps, "requestedFPS": requestedFPS, "limitFPS": limit, "rateReason": reason, "lowBattery": lowBattery]
    }
    // Read only on the session queue; distinguish actual optical lens from the requested zoom.
    func lensState() -> [String:Any] {
        guard let d = device else { return [:] }
        return ["actualZoom":Double(d.videoZoomFactor*multiplier),"macro":isMacro,"front":isFront]
    }
    private func applyFrameRateLocked(_ requested: Double) {
        requestedFPS = requested
        guard let d = device else { return }
        let (limit, _) = previewLimit()
        let target = min(requested, limit)
        let ranges = d.activeFormat.videoSupportedFrameRateRanges
        // A rate change must never rebuild the session or change the active format.
        guard let range = ranges.min(by: { abs(min(max(target,$0.minFrameRate),$0.maxFrameRate)-target) < abs(min(max(target,$1.minFrameRate),$1.maxFrameRate)-target) }) else { return }
        let selected = min(max(target,range.minFrameRate),range.maxFrameRate)
        if abs(fps-selected) < 0.01 { return }
        do { try d.lockForConfiguration(); defer { d.unlockForConfiguration() }; let duration = target >= range.maxFrameRate ? range.minFrameDuration : target <= range.minFrameRate ? range.maxFrameDuration : CMTime(seconds:1/selected,preferredTimescale:600000); d.activeVideoMinFrameDuration=duration; d.activeVideoMaxFrameDuration=duration; fps=selected } catch {}
    }
    func frameRate(_ value:Double, done:@escaping(Double)->Void) { queue.async { self.applyFrameRateLocked(value); done(self.fps) } }
    func setLowBattery(_ low:Bool) { queue.async { self.lowBattery=low } }
    func refreshPower() { queue.async { if self.session.isRunning { self.applyFrameRateLocked(self.requestedFPS) } } }
    func stop() { queue.async { [weak self] in guard let self = self else { return }; self.stopZoomTracking(); self.hardwareControlActive = false; if let d = self.device, d.isRampingVideoZoom { do { try d.lockForConfiguration(); d.cancelVideoZoomRamp(); d.unlockForConfiguration() } catch {} }; self.restoreContinuousFocus(force: true); try? self.torchLocked("off"); if self.pending != nil { self.finish(.failure(CameraFailure(message:"相機已停止，請重試"))) }; if self.session.isRunning { self.session.stopRunning() } } }
    func invalidate() { queue.async { [weak self] in
        guard let self=self else{return}
        self.needsRebuild=true;self.stopZoomTracking()
        if self.pending != nil {self.finish(.failure(CameraFailure(message:"相機中斷，請重試")))}
        if self.session.isRunning {self.session.stopRunning()}
    } }
    private func info(z: Double) -> [String: Any] {
        guard let d = device else { return [:] }
        let lower = max(1, d.minAvailableVideoZoomFactor)
        let upper = max(lower, min(d.maxAvailableVideoZoomFactor, d.activeFormat.videoMaxZoomFactor, 20/multiplier))
        return ["device":d.localizedName, "front":isFront, "macro":isMacro, "min":Double(lower*multiplier), "max":Double(upper*multiplier), "zoom":z, "fps":Int(fps.rounded()), "focus":d.isFocusPointOfInterestSupported, "manual":d.isLockingFocusWithCustomLensPositionSupported, "torch":d.hasTorch]
    }
    // One native target and one session-queue clock. Never retarget a hardware ramp
    // for each WebKit touch sample; that continually changes the ramp velocity.
    private func stopZoomTracking() {
        zoomTimer?.cancel(); zoomTimer = nil; zoomTarget = nil; zoomTickAt = 0
    }
    private func zoomTick() {
        guard let d = device, let target = zoomTarget, session.isRunning else { stopZoomTracking(); return }
        let now = DispatchTime.now().uptimeNanoseconds
        let dt = zoomTickAt == 0 ? 1.0/30.0 : min(0.05, Double(now - zoomTickAt)/1_000_000_000)
        zoomTickAt = now
        let current = Double(d.videoZoomFactor)
        let error = log(Double(target) / max(1, current))
        let reached = abs(error) < 0.001
        // Exponential interpolation in log zoom space, monotonic with no overshoot.
        let step = error * (1 - exp(-dt / 0.045))
        let next = reached ? target : CGFloat(current * exp(step))
        do {
            try d.lockForConfiguration()
            if abs(d.videoZoomFactor - next) > 0.00005 { d.videoZoomFactor = next }
            d.unlockForConfiguration()
            if reached { stopZoomTracking() }
        } catch { stopZoomTracking() }
    }
    private func setZoomLocked(_ value: Double, animated: Bool = false, discrete: Bool = false) throws -> Double {
        guard let d = device else { throw CameraFailure(message: "鏡頭尚未啟動") }
        guard value.isFinite else { return Double(d.videoZoomFactor*multiplier) }
        let lower = max(1, d.minAvailableVideoZoomFactor)
        let upper = max(lower, min(d.maxAvailableVideoZoomFactor, d.activeFormat.videoMaxZoomFactor, 20/multiplier))
        let target = min(upper, max(lower, CGFloat(value)/multiplier))
        if !animated {
            stopZoomTracking()
            try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
            if d.isRampingVideoZoom { d.cancelVideoZoomRamp() }
            if abs(d.videoZoomFactor-target) > 0.00005 { d.videoZoomFactor = target }
        } else if discrete {
            stopZoomTracking()
            try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
            if d.isRampingVideoZoom { d.cancelVideoZoomRamp() }
            if abs(d.videoZoomFactor-target) > 0.00005 {
                zoomTarget = target
                d.ramp(toVideoZoomFactor: target, withRate: 5)
            }
        } else {
            zoomTarget = target
            if zoomTimer == nil {
                try d.lockForConfiguration()
                if d.isRampingVideoZoom { d.cancelVideoZoomRamp() }
                d.unlockForConfiguration()
                zoomTickAt = 0
                let timer = DispatchSource.makeTimerSource(queue: queue)
                timer.schedule(deadline: .now(), repeating: .milliseconds(33), leeway: .milliseconds(3))
                timer.setEventHandler { [weak self] in self?.zoomTick() }
                zoomTimer = timer; timer.resume()
            }
        }
        return Double(target*multiplier)
    }
    func zoom(_ value: Double, discrete: Bool = false, immediate: Bool = false, done: @escaping (Result<Double,Error>) -> Void) { queue.async { do { guard self.session.isRunning else { throw CameraFailure(message:"相機未啟動") }; done(.success(try self.setZoomLocked(value, animated: !immediate, discrete: discrete))) } catch { done(.failure(error)) } } }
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
        guard !focusLocked || force else { return }
        tapFocusGeneration += 1
        guard tapFocusActive || force else { return }
        if force { focusLocked = false }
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
    func focus(_ p: CGPoint, lock: Bool = false, done: @escaping (Result<Bool,Error>) -> Void) {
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
                self.focusLocked = lock
                self.tapFocusActive = ok
                self.lastTapFocusAt = Date()
                self.tapFocusGeneration += 1
                let generation = self.tapFocusGeneration
                // After the initial acquisition, track continuously at the selected point.
                if lock {
                    self.queue.asyncAfter(deadline: .now() + 0.45) { [weak self, weak d] in
                        guard let self = self, let d = d, self.device === d, self.tapFocusGeneration == generation else { return }
                        do { try d.lockForConfiguration(); defer { d.unlockForConfiguration() }; if d.isFocusModeSupported(.locked) { d.focusMode = .locked }; if d.isExposureModeSupported(.locked) { d.exposureMode = .locked }; d.isSubjectAreaChangeMonitoringEnabled = false; self.focusLocked = true } catch {}
                    }
                } else if ok {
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
    func autoFocus(done: @escaping (Error?) -> Void) { queue.async { do { guard let d = self.device else { throw CameraFailure(message:"鏡頭尚未啟動") }; self.restoreContinuousFocus(force:true); try d.lockForConfiguration(); if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }; d.unlockForConfiguration(); done(nil) } catch { done(error) } } }
    func capture(profile: String, torch: String, willCapture: @escaping () -> Void, done: @escaping (Result<Data,Error>) -> Void) {
        queue.async {
            guard self.session.isRunning, self.pending == nil else { done(.failure(CameraFailure(message:"相機未就緒或正在拍照"))); return }
            if let target = self.zoomTarget { do { _ = try self.setZoomLocked(Double(target*self.multiplier)) } catch { self.stopZoomTracking(); done(.failure(error)); return } }
            self.pending = done; self.pendingPhoto = nil; self.pendingID = nil; self.captureFeedback = willCapture
            let take = { [weak self] in
                guard let self = self, self.pending != nil else { return }
                guard self.session.isRunning else { self.finish(.failure(CameraFailure(message:"相機已停止"))); return }
                if let c = self.output.connection(with: .video) { if c.isVideoOrientationSupported { c.videoOrientation = self.videoOrientation }; if c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = self.isFront } }
                let s = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                s.isAutoStillImageStabilizationEnabled = self.output.isStillImageStabilizationSupported
                s.photoQualityPrioritization = profile == "eco" ? .speed : profile == "detail" ? .quality : .balanced
                if #available(iOS 16.0, *) {
                    let maxSize = self.output.maxPhotoDimensions
                    s.maxPhotoDimensions = maxSize
                    if profile != "detail", let d = self.device {
                        let eligible = d.activeFormat.supportedMaxPhotoDimensions.filter { $0.width <= maxSize.width && $0.height <= maxSize.height }
                        if let smaller = eligible.min(by: { Int64($0.width)*Int64($0.height) < Int64($1.width)*Int64($1.height) }) { s.maxPhotoDimensions = smaller }
                    }
                }
                if torch == "flash", self.output.supportedFlashModes.contains(.on) { s.flashMode = .on }
                else if torch == "auto", self.output.supportedFlashModes.contains(.auto) { s.flashMode = .auto }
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

