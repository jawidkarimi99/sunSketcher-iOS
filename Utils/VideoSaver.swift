import Foundation
import Photos
import CoreLocation

enum VideoSaver {
    static func saveMOV(at fileURL: URL, location: CLLocation?, completion: @escaping (Bool) -> Void) {
        PhotoSaver.requestAddOnlyAuth { status in
            guard status == .authorized || status == .limited else {
                print("⚠️ Video save authorization denied")
                completion(false)
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let r = PHAssetCreationRequest.forAsset()
                r.addResource(with: .video, fileURL: fileURL, options: nil)
                r.creationDate = Date()
                if let loc = location { r.location = loc }
            }) { ok, err in
                if let err = err { print("⚠️ Video save error:", err.localizedDescription) }
                completion(ok)
            }
        }
    }
}
