import Foundation
import CoreLocation

// Minimal ephemeris entry—lat/lon in degrees; C2/C3 in milliseconds since 1970 (UTC).
private struct EphemerisEntry: Codable {
    let lat: Double
    let lon: Double
    let c2UnixMS: Int
    let c3UnixMS: Int
    let inTotality: Bool
}

// Ephemeris JSON file shape.
private struct EphemerisFile: Codable {
    let entries: [EphemerisEntry]
}

/// Very small helper to provide eclipse contact times for a given point.
/// Loads optional JSON `eclipse_2026.json` from your bundle. Falls back to 1 sample if missing.
final class EphemerisManager {
    static let shared = EphemerisManager()

    private var entries: [EphemerisEntry] = []

    /// The eclipse event date (UTC) we expect (Aug 12, 2026)
    /// – adjust if you’re using a different event.
    private let eventDateUTC = DateComponents(calendar: Calendar(identifier: .gregorian),
                                              timeZone: TimeZone(secondsFromGMT: 0),
                                              year: 2026, month: 8, day: 12).date!

    // How far from C2/C3 (in seconds) we still consider “eligible”
    // e.g. ±30 minutes around each contact.
    private let preContactMargin: TimeInterval  = 30 * 60   // 30 min before C2
    private let postContactMargin: TimeInterval = 30 * 60   // 30 min after C3

    private init() {
        loadEphemeris()
    }

    private func loadEphemeris() {
        if let url = Bundle.main.url(forResource: "eclipse_2026", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let file = try? JSONDecoder().decode(EphemerisFile.self, from: data) {
            self.entries = file.entries
            print("Loaded ephemeris JSON: \(entries.count) entries")
            return
        }

        // Fallback example (Grímsey, Iceland area) — replace with your real data
        // Times are illustrative; adjust to your real dataset as needed.
        self.entries = [
            EphemerisEntry(
                lat: 66.1850, lon: -25.6300,
                c2UnixMS: 1786431770000, // 2026-08-12 17:42:50 UTC
                c3UnixMS: 1786431909000, // 2026-08-12 17:45:09 UTC
                inTotality: true
            )
        ]
        print("⚠️ Using fallback ephemeris sample (add eclipse_2026.json to bundle).")
    }

    /// Quick nearest-neighbor pick (good enough for lab tests).
    private func nearestEntry(to location: CLLocation) -> EphemerisEntry? {
        guard !entries.isEmpty else { return nil }
        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude
        return entries.min { a, b in
            let da = hypot(a.lat - lat, a.lon - lon)
            let db = hypot(b.lat - lat, b.lon - lon)
            return da < db
        }
    }

    /// Returns eclipse contacts for a location *if* “now” is on the event date (UTC)
    /// and within the C2…C3 window plus small margins; otherwise a reason string.
    ///
    /// - Parameters:
    ///   - now: current UTC time (use `Date()` or a debug date)
    ///   - location: user/device location
    /// - Returns: `(contacts, reason)` where `contacts` is nil if not eligible
    func eligibility(now: Date, at location: CLLocation) -> (EclipseContacts?, String?) {
        guard let entry = nearestEntry(to: location) else {
            return (nil, "No ephemeris match found near your location.")
        }

        // Same-day check (UTC)
        let cal = Calendar(identifier: .gregorian)
        guard cal.isDate(now, inSameDayAs: eventDateUTC) else {
            let df = DateFormatter()
            df.timeZone = TimeZone(secondsFromGMT: 0)
            df.dateFormat = "yyyy-MM-dd"
            let want = df.string(from: eventDateUTC)
            return (nil, "Not on eclipse day (UTC). Expected \(want).")
        }

        // Time window check (with margins)
        let c2 = TimeInterval(entry.c2UnixMS) / 1000.0
        let c3 = TimeInterval(entry.c3UnixMS) / 1000.0
        let nowS = now.timeIntervalSince1970
        let startOK = nowS >= (c2 - preContactMargin)
        let endOK   = nowS <= (c3 + postContactMargin)
        guard startOK && endOK else {
            let df = DateFormatter()
            df.timeZone = .init(secondsFromGMT: 0)
            df.dateFormat = "HH:mm:ss 'UTC'"
            let c2s = df.string(from: Date(timeIntervalSince1970: c2))
            let c3s = df.string(from: Date(timeIntervalSince1970: c3))
            return (nil, "Outside C2–C3 window.\nC2: \(c2s)\nC3: \(c3s)")
        }

        // Eligible!
        let contacts = EclipseContacts(
            c2UnixMS: entry.c2UnixMS,
            c3UnixMS: entry.c3UnixMS,
            inTotality: entry.inTotality
        )
        return (contacts, nil)
    }
}
