//
//  CaptureStore.swift
//

import Foundation
import CoreData

/// Plain Swift row used by UI / export.
public struct CaptureRow: Identifiable, Codable {
    public let id: UUID
    public let timestamp: Date
    public let fileURL: URL
    public let latitude: Double
    public let longitude: Double
    public let phase: String
    public let saveToPhotos: Bool
    public let json: String
}

final class CaptureStore {

    static let shared = CaptureStore()

    private lazy var container: NSPersistentContainer = {
        let c = NSPersistentContainer(name: "CaptureModel")
        c.loadPersistentStores { _, err in
            if let err { fatalError("CoreData load error: \(err)") }
        }
        return c
    }()
    private var ctx: NSManagedObjectContext { container.viewContext }

    // MARK: - Create
    func recordCapture(fileURL: URL,
                       timestamp: Date,
                       latitude: Double,
                       longitude: Double,
                       phase: String,
                       saveToPhotos: Bool,
                       json: String)
    {
        let entityName = "Capture"
        let obj = NSEntityDescription.insertNewObject(forEntityName: entityName, into: ctx)
        obj.setValue(fileURL.absoluteString, forKey: "fileURL")
        obj.setValue(timestamp,              forKey: "timestamp")
        obj.setValue(latitude,               forKey: "latitude")
        obj.setValue(longitude,              forKey: "longitude")
        obj.setValue(phase,                  forKey: "phase")
        obj.setValue(saveToPhotos,           forKey: "saveToPhotos")
        obj.setValue(json,                   forKey: "json")
        // optional: stable id for export
        obj.setValue(UUID().uuidString,      forKey: "id")

        do { try ctx.save() }
        catch { print("CoreData save error: \(error)") }
    }

    // MARK: - Read
    func fetch(limit: Int = 500) -> [CaptureRow] {
        let req = NSFetchRequest<NSManagedObject>(entityName: "Capture")
        req.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: false)]
        req.fetchLimit = limit
        do {
            return try ctx.fetch(req).compactMap { o in
                guard
                    let ts = o.value(forKey: "timestamp") as? Date,
                    let urlStr = o.value(forKey: "fileURL") as? String,
                    let url = URL(string: urlStr),
                    let phase = o.value(forKey: "phase") as? String
                else { return nil }

                let lat = (o.value(forKey: "latitude")  as? Double) ?? .nan
                let lon = (o.value(forKey: "longitude") as? Double) ?? .nan
                let saved = (o.value(forKey: "saveToPhotos") as? Bool) ?? false
                let json = (o.value(forKey: "json") as? String) ?? "{}"

                let uuid: UUID = {
                    if let idStr = o.value(forKey: "id") as? String, let u = UUID(uuidString: idStr) { return u }
                    return UUID()
                }()

                return CaptureRow(id: uuid, timestamp: ts, fileURL: url,
                                  latitude: lat, longitude: lon,
                                  phase: phase, saveToPhotos: saved, json: json)
            }
        } catch {
            print("CoreData fetch error: \(error)")
            return []
        }
    }

    // Optional: purge for testing
    func deleteAll() {
        let fetch = NSFetchRequest<NSFetchRequestResult>(entityName: "Capture")
        let del = NSBatchDeleteRequest(fetchRequest: fetch)
        _ = try? container.persistentStoreCoordinator.execute(del, with: ctx)
    }
}
