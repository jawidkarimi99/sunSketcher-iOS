//
//  ExifWriter.swift
//  sunSketcher-iOS
//
//  Created by Ahmad Jawid Karimi  on 10/26/25.
//

import Foundation
import ImageIO
import MobileCoreServices
import CoreLocation
import AVFoundation
import UIKit


enum ExifWriter {

    /// Returns new JPEG data with EXIF + GPS embedded. If anything fails, returns the original data.
    static func jpegByEmbeddingExif(
        _ originalJPEG: Data,
        location: CLLocation?,
        shotDate: Date
    ) -> Data {
        guard let src = CGImageSourceCreateWithData(originalJPEG as CFData, nil),
              let type = CGImageSourceGetType(src)
        else { return originalJPEG }

        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData, type, 1, nil) else {
            return originalJPEG
        }

        // Base metadata (carry over existing if present)
        let baseMeta = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]

        // EXIF/TIFF date strings
        let dateStr = exifDateString(shotDate) // "yyyy:MM:dd HH:mm:ss"

        var exif: [CFString: Any] = [
            kCGImagePropertyExifDateTimeOriginal: dateStr,
            kCGImagePropertyExifDateTimeDigitized: dateStr
        ]

        var tiff: [CFString: Any] = [
            kCGImagePropertyTIFFDateTime: dateStr,
            kCGImagePropertyTIFFMake: "Apple",
            kCGImagePropertyTIFFModel: UIDevice.current.localizedModel
        ]

        var gps: [CFString: Any] = [:]
        if let loc = location {
            let lat = loc.coordinate.latitude
            let lon = loc.coordinate.longitude
            gps[kCGImagePropertyGPSLatitude] = abs(lat)
            gps[kCGImagePropertyGPSLatitudeRef] = (lat >= 0) ? "N" : "S"
            gps[kCGImagePropertyGPSLongitude] = abs(lon)
            gps[kCGImagePropertyGPSLongitudeRef] = (lon >= 0) ? "E" : "W"

            let alt = loc.altitude
            if alt.isFinite {
                gps[kCGImagePropertyGPSAltitude] = abs(alt)
                gps[kCGImagePropertyGPSAltitudeRef] = (alt >= 0) ? 0 : 1
            }

            // Time stamp in UTC
            let utc = utcTimeStrings(shotDate)
            gps[kCGImagePropertyGPSTimeStamp] = utc.time // "HH:MM:SS"
            gps[kCGImagePropertyGPSDateStamp] = utc.date // "yyyy:MM:dd"
        }

        // Merge with baseMeta (non-destructively)
        var finalProps = baseMeta
        finalProps[kCGImagePropertyExifDictionary] = mergeDict(baseMeta[kCGImagePropertyExifDictionary] as? [CFString: Any], exif)
        finalProps[kCGImagePropertyTIFFDictionary] = mergeDict(baseMeta[kCGImagePropertyTIFFDictionary] as? [CFString: Any], tiff)
        if location != nil {
            finalProps[kCGImagePropertyGPSDictionary] = mergeDict(baseMeta[kCGImagePropertyGPSDictionary] as? [CFString: Any], gps)
        }

        CGImageDestinationAddImageFromSource(dest, src, 0, finalProps as CFDictionary)

        guard CGImageDestinationFinalize(dest) else {
            return originalJPEG
        }
        return outData as Data
    }

    private static func exifDateString(_ date: Date) -> String {
        let df = DateFormatter()
        df.timeZone = TimeZone(abbreviation: "UTC")
        df.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return df.string(from: date)
    }

    private static func utcTimeStrings(_ date: Date) -> (date: String, time: String) {
        let dateDF = DateFormatter()
        dateDF.timeZone = TimeZone(abbreviation: "UTC")
        dateDF.dateFormat = "yyyy:MM:dd"
        let timeDF = DateFormatter()
        timeDF.timeZone = TimeZone(abbreviation: "UTC")
        timeDF.dateFormat = "HH:mm:ss"
        return (dateDF.string(from: date), timeDF.string(from: date))
    }

    private static func mergeDict(_ base: [CFString: Any]?, _ add: [CFString: Any]) -> [CFString: Any] {
        var merged = base ?? [:]
        add.forEach { merged[$0.key] = $0.value }
        return merged
    }
}
