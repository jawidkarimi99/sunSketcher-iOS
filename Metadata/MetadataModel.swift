//
//  MetadataModel.swift
//  sunSketcher-iOS
//
//  Created by Ahmad Jawid Karimi  on 10/21/25.
//

import Foundation

struct EclipseCaptureMeta: Codable {
    let filename: String
    let createdISO8601: String
    let captureIndex: Int
    let captureLabel: String        // "standard"/"burst"/"video"/"contact"
    let iso: Double?
    let exposureTime: Double?
    let fNumber: Double?
    let focalLenMM: Double?
    let siteName: String?
    let latitude: Double?
    let longitude: Double?
}

enum MetaWriter {
    static func writeJSON(_ meta: EclipseCaptureMeta, to baseURL: URL) {
        do {
            let jsonURL = baseURL.deletingPathExtension().appendingPathExtension("json")
            let data = try JSONEncoder().encode(meta)
            try data.write(to: jsonURL, options: .atomic)
        } catch { print("Sidecar JSON write failed:", error) }
    }

    static func appendCSV(_ meta: EclipseCaptureMeta) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let csvURL = docs.appendingPathComponent("eclipse_metadata.csv")
        let header = "filename,createdISO8601,captureIndex,captureLabel,iso,exposureTime,fNumber,focalLenMM,site,lat,lon\n"
        let row = "\(meta.filename),\(meta.createdISO8601),\(meta.captureIndex),\(meta.captureLabel),\(meta.iso ?? -1),\(meta.exposureTime ?? -1),\(meta.fNumber ?? -1),\(meta.focalLenMM ?? -1),\(meta.siteName ?? ""),\(meta.latitude ?? 0),\(meta.longitude ?? 0)\n"
        if !FileManager.default.fileExists(atPath: csvURL.path) {
            try? header.data(using: .utf8)!.write(to: csvURL)
        }
        if let d = row.data(using: .utf8) {
            if let fh = try? FileHandle(forWritingTo: csvURL) {
                defer { try? fh.close() }
                try? fh.seekToEnd()
                try? fh.write(contentsOf: d)
            } else {
                try? d.write(to: csvURL)
            }
        }
    }
}
