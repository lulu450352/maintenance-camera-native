import Foundation
import UIKit
import Photos
import ImageIO
import WebKit

final class PhotoStore: NSObject, WKURLSchemeHandler {
    let queue = DispatchQueue(label:"camera.photos", qos:.utility)
    let root: URL
    private let fm = FileManager.default
    private var cachedRows: [[String:Any]]?
    private let imageQueue = DispatchQueue(label:"camera.photos.preview",qos:.userInitiated)
    // Scheme task lifecycle and callbacks are on the main thread.
    private var imageTasks: [ObjectIdentifier:UUID] = [:]
    override init() {
        root = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("MaintenanceCameraV4",isDirectory:true)
        super.init()
        try? fm.createDirectory(at:root,withIntermediateDirectories:true)
    }
    func folder(_ id: String) throws -> URL {
        guard id.range(of:"^[A-Za-z0-9_-]{1,120}$",options:.regularExpression) != nil else { throw CameraFailure(message:"照片 ID 格式錯誤") }
        return root.appendingPathComponent(id,isDirectory:true)
    }
    func file(_ id:String,_ kind:String) throws -> URL {
        guard ["marked","original","marked-thumb","original-thumb"].contains(kind) else { throw CameraFailure(message:"照片類型錯誤") }
        return try folder(id).appendingPathComponent(kind+".jpg")
    }
    func metadata(_ id:String) throws -> [String:Any] {
        let data = try Data(contentsOf:folder(id).appendingPathComponent("record.json"))
        guard let r = try JSONSerialization.jsonObject(with:data) as? [String:Any] else { throw CameraFailure(message:"照片紀錄損毀") }
        return r
    }
    private func thumb(_ data:Data) throws -> Data {
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:400]
        guard let src=CGImageSourceCreateWithData(data as CFData,nil),let img=CGImageSourceCreateThumbnailAtIndex(src,0,opts as CFDictionary),let out=UIImage(cgImage:img).jpegData(compressionQuality:0.8) else { throw CameraFailure(message:"無法產生照片縮圖") }
        return out
    }
    func put(_ record:[String:Any],original:Data,marked:Data) throws {
        guard let id=record["id"] as? String, let _=record["capturedAt"] as? NSNumber, let _=record["meta"] as? [String:Any] else { throw CameraFailure(message:"無效照片紀錄") }
        cachedRows=nil
        let dir=try folder(id)
        let staging=root.appendingPathComponent(".tmp-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:staging,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:staging) }
        var r=record; r.removeValue(forKey:"original");r.removeValue(forKey:"marked")
        try original.write(to:staging.appendingPathComponent("original.jpg"),options:.atomic)
        try marked.write(to:staging.appendingPathComponent("marked.jpg"),options:.atomic)
        try thumb(original).write(to:staging.appendingPathComponent("original-thumb.jpg"),options:.atomic)
        try thumb(marked).write(to:staging.appendingPathComponent("marked-thumb.jpg"),options:.atomic)
        try JSONSerialization.data(withJSONObject:r).write(to:staging.appendingPathComponent("record.json"),options:.atomic)
        if fm.fileExists(atPath:dir.path) { _ = try fm.replaceItemAt(dir,withItemAt:staging) } else { try fm.moveItem(at:staging,to:dir) }
    }
    func all() throws -> [[String:Any]] {
        if let cachedRows=cachedRows { return cachedRows }
        let rows: [[String:Any]] = try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:nil,options:.skipsHiddenFiles).compactMap { u in
            let id=u.lastPathComponent
            guard var r=try? metadata(id) else { return nil }
            let modified=(try? u.appendingPathComponent("record.json").resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
            let rev=Int64(modified.timeIntervalSince1970*1000)
            r["original"]="nativephoto://record/\(id)/original-thumb?v=\(rev)";r["marked"]="nativephoto://record/\(id)/marked-thumb?v=\(rev)"
            return r
        }
        cachedRows=rows; return rows
    }
    func get(_ id:String) throws -> [String:Any] {
        var r=try metadata(id)
        for k in ["original","marked"] { r[k]=try Data(contentsOf:file(id,k)).base64EncodedString() }
        return r
    }
    private var trash: URL { root.appendingPathComponent(".trash",isDirectory:true) }
    private func trashFolder(_ id:String) throws -> URL { _ = try folder(id); return trash.appendingPathComponent(id,isDirectory:true) }
    func remove(_ ids:[String]) throws {
        cachedRows=nil
        try fm.createDirectory(at:trash,withIntermediateDirectories:true)
        for id in ids { let u=try folder(id), t=try trashFolder(id); if fm.fileExists(atPath:u.path) {
            guard !fm.fileExists(atPath:t.path) else { throw CameraFailure(message:"最近刪除已有相同照片") }
            try fm.moveItem(at:u,to:t)
        } }
    }
    func deleted() throws -> [[String:Any]] {
        guard fm.fileExists(atPath:trash.path) else { return [] }
        return try fm.contentsOfDirectory(at:trash,includingPropertiesForKeys:nil).compactMap { u in
            guard let data=try? Data(contentsOf:u.appendingPathComponent("record.json")), let obj=try? JSONSerialization.jsonObject(with:data), var r=obj as? [String:Any] else { return nil }; r["marked"]="nativephoto://deleted/\(u.lastPathComponent)/marked-thumb"; return r
        }
    }
    func restore(_ ids:[String]) throws { cachedRows=nil; for id in ids { let u=try folder(id), t=try trashFolder(id); if fm.fileExists(atPath:t.path) { guard !fm.fileExists(atPath:u.path) else { throw CameraFailure(message:"相簿已有相同照片") }; try fm.moveItem(at:t,to:u) } } }
    func purge(_ ids:[String]) throws { for id in ids { let t=try trashFolder(id); if fm.fileExists(atPath:t.path) { try fm.removeItem(at:t) } } }
    func freeSpace() -> Int64 { (try? root.resourceValues(forKeys:[.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? -1 }

    func size() -> Int { var bytes=0; if let e=fm.enumerator(at:root,includingPropertiesForKeys:[.fileSizeKey]) { for case let u as URL in e { bytes += (try? u.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0 } };return bytes }
    func webView(_ webView:WKWebView,start urlSchemeTask:WKURLSchemeTask) {
        let key=ObjectIdentifier(urlSchemeTask as AnyObject), token=UUID()
        imageTasks[key]=token
        let url=urlSchemeTask.request.url
        imageQueue.async { [weak self] in
            guard let self=self else { return }
            let result: Result<(URL,Data),Error>
            do {
                guard let u=url,["record","deleted"].contains(u.host ?? ""),u.pathComponents.count==3 else { throw CameraFailure(message:"無效圖片網址") }
                let id=u.pathComponents[1],kind=u.pathComponents[2]; let f:URL
                if u.host == "deleted" { guard kind == "marked-thumb" else {throw CameraFailure(message:"無效縮圖")}; f=try self.trashFolder(id).appendingPathComponent("marked-thumb.jpg") } else { f=try self.file(id,kind) }
                result = .success((u,try Data(contentsOf:f,options:.mappedIfSafe)))
            } catch { result = .failure(error) }
            DispatchQueue.main.async { [weak self] in
                guard let self=self,self.imageTasks[key]==token else { return }
                self.imageTasks.removeValue(forKey:key)
                switch result {
                case .success(let (u,data)):
                    urlSchemeTask.didReceive(URLResponse(url:u,mimeType:"image/jpeg",expectedContentLength:data.count,textEncodingName:nil))
                    urlSchemeTask.didReceive(data);urlSchemeTask.didFinish()
                case .failure(let error): urlSchemeTask.didFailWithError(error)
                }
            }
        }
    }
    func webView(_ webView:WKWebView,stop urlSchemeTask:WKURLSchemeTask) {
        imageTasks.removeValue(forKey:ObjectIdentifier(urlSchemeTask as AnyObject))
    }
    func permission(_ completion:@escaping(Bool)->Void) {
        let status=PHPhotoLibrary.authorizationStatus(for:.addOnly)
        if status == .notDetermined { PHPhotoLibrary.requestAuthorization(for:.addOnly) { status in completion(status == .authorized || status == .limited) } }
        else { completion(status == .authorized || status == .limited) }
    }
    // Serial transactions preserve submission order; creationDate uses real capture time.
    func saveToPhotos(_ files:[[String:Any]],completion:@escaping(Result<Int,Error>)->Void) {
        permission { ok in
            guard ok else { completion(.failure(CameraFailure(message:"未允許加入照片，請到 iPhone 設定開啟權限"))); return }
            self.queue.async {
                var count=0
                do {
                    for f in files {
                        guard let id=f["id"] as? String,let kind=f["kind"] as? String,["marked","original"].contains(kind) else { throw CameraFailure(message:"無效匯出項目") }
                        let r=try self.metadata(id),data=try Data(contentsOf:self.file(id,kind))
                        let ts=(r["capturedAt"] as? NSNumber)?.doubleValue ?? 0
                        let realDate=Date(timeIntervalSince1970:ts/1000)
                        try PHPhotoLibrary.shared().performChangesAndWait {
                            let req=PHAssetCreationRequest.forAsset();req.creationDate=realDate
                            let opts=PHAssetResourceCreationOptions();opts.originalFilename="\(Int64(ts))-\(id.prefix(8))-\(kind).jpg";req.addResource(with:.photo,data:data,options:opts)
                        }
                        count+=1
                    }
                    completion(.success(count))
                } catch { completion(.failure(CameraFailure(message:"已寫入 \(count) 張；\(error.localizedDescription)"))) }
            }
        }
    }
}
