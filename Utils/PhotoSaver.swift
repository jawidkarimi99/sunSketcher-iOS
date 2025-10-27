import Foundation
import Photos
import CoreLocation

enum PhotoSaver {
    private static func hasUsageDescriptions() -> Bool {
        let b = Bundle.main
        let add = b.object(forInfoDictionaryKey: "NSPhotoLibraryAddUsageDescription") as? String
        let full = b.object(forInfoDictionaryKey: "NSPhotoLibraryUsageDescription") as? String
        return (add?.isEmpty == false) || (full?.isEmpty == false)
    }

    static func requestAddOnlyAuth(_ done: @escaping (PHAuthorizationStatus) -> Void) {
        guard hasUsageDescriptions() else {
            print("⚠️ Missing NSPhotoLibraryAddUsageDescription/NSPhotoLibraryUsageDescription in Info; skipping request.")
            done(.denied); return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            DispatchQueue.main.async { done(status) }
        }
    }

    static func saveJPEG(at fileURL: URL, location: CLLocation?, completion: @escaping (Bool) -> Void) {
        guard hasUsageDescriptions() else {
            print("⚠️ Missing Photos usage description keys. Not saving."); completion(false); return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                print("⚠️ Photos add-only authorization not granted (\(status.rawValue))."); DispatchQueue.main.async { completion(false) }; return
            }
            PHPhotoLibrary.shared().performChanges({
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .photo, fileURL: fileURL, options: nil)
                req.creationDate = Date()
                if let loc = location { req.location = loc }
            }) { ok, err in
                if let err = err { print("⚠️ Photos save error:", err.localizedDescription) }
                DispatchQueue.main.async { completion(ok) }
            }
        }
    }

    static func saveMOV(at fileURL: URL, location: CLLocation?, completion: @escaping (Bool) -> Void) {
        guard hasUsageDescriptions() else {
            print("⚠️ Missing Photos usage description keys. Not saving."); completion(false); return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                print("⚠️ Photos add-only authorization not granted (\(status.rawValue))."); DispatchQueue.main.async { completion(false) }; return
            }
            PHPhotoLibrary.shared().performChanges({
                let r = PHAssetCreationRequest.forAsset()
                r.addResource(with: .video, fileURL: fileURL, options: nil)
                r.creationDate = Date()
                if let loc = location { r.location = loc }
            }) { ok, err in
                if let err = err { print("⚠️ Video save error:", err.localizedDescription) }
                DispatchQueue.main.async { completion(ok) }
            }
        }
    }
}
