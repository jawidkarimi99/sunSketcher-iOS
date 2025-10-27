import Foundation

/// Contacts around totality (C2/C3) for a given location.
/// Stored as milliseconds since 1970 (UTC) to match the ephemeris tables.
struct EclipseContacts: Codable {
    let c2UnixMS: Int
    let c3UnixMS: Int
    let inTotality: Bool

    // Convenience (read-only) as Dates
    var c2Date: Date { Date(timeIntervalSince1970: Double(c2UnixMS) / 1000.0) }
    var c3Date: Date { Date(timeIntervalSince1970: Double(c3UnixMS) / 1000.0) }
}
