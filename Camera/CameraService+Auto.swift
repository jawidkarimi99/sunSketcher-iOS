//
//  CameraService+Auto.swift
//  sunSketcher-iOS
//

import Foundation
import CoreLocation

// MARK: - Thin wrappers around the scheduler with the correct labels
extension CameraService {

    /// Convenience: schedule still-photo auto capture for the eclipse window (C2→C3)
    /// Uses a modest still rate (3 fps) and 10s lead-in/out by default.
    @discardableResult
    func runAutoWindow(
        c2UnixMS: Int,
        c3UnixMS: Int,
        fps: Double = 3.0,
        getLocation: @escaping () -> CLLocation? = { nil }
    ) -> String? {
        scheduleAutoBetween(
            c2UnixMS: c2UnixMS,
            c3UnixMS: c3UnixMS,
            fps: fps,
            leadInSec: 10.0,
            tailOutSec: 10.0,
            getLocation: getLocation
        )
        return nil
    }

    /// Overload: caller chooses lead-in/out explicitly.
    @discardableResult
    func runAutoWindow(
        c2UnixMS: Int,
        c3UnixMS: Int,
        fps: Double,
        leadInSec: Double,
        tailOutSec: Double,
        getLocation: @escaping () -> CLLocation? = { nil }
    ) -> String? {
        scheduleAutoBetween(
            c2UnixMS: c2UnixMS,
            c3UnixMS: c3UnixMS,
            fps: fps,
            leadInSec: leadInSec,
            tailOutSec: tailOutSec,
            getLocation: getLocation
        )
        return nil
    }
}

// MARK: - Debug helpers (lab testing)
extension CameraService {

    /// Full eclipse simulation for bench testing.
    /// - Parameters:
    ///   - nowUTC: If provided and `shiftFutureToNow == false`, this is the **center** of the test window.
    ///   - latText/lonText: Typed overrides. If numeric, we embed these in EXIF; otherwise we fall back to `getLocation()`.
    ///   - totalitySeconds: Length of the "totality" center segment you want to simulate.
    ///   - leadInSeconds / tailOutSeconds: How much to shoot before/after the core window.
    ///   - fps: Still-photo rate (e.g., 3.0).
    ///   - startInSeconds: When to start relative to "now" if we shift to now or `nowUTC == nil`.
    ///   - shiftFutureToNow: If true, we ignore the absolute `nowUTC` date and fire immediately (useful for quick tests).
    ///   - getLocation: live location provider during the run (used only if typed lat/lon aren’t valid numbers).
    /// - Returns: Optional error string; `nil` on success.
    @discardableResult
    func debugStartFullEclipse(
        nowUTC: Date?,
        latText: String,
        lonText: String,
        totalitySeconds: Double,
        leadInSeconds: Double,
        tailOutSeconds: Double,
        fps: Double,
        startInSeconds: Double,
        shiftFutureToNow: Bool = true,
        getLocation: @escaping () -> CLLocation?
    ) -> String? {

        // Decide where the center of our synthetic window is.
        let center: Date = {
            if shiftFutureToNow {
                // always fire "soon"
                return Date().addingTimeInterval(max(0.5, startInSeconds))
            }
            // strict mode: use exactly what caller passed (or fallback to soon)
            if let t = nowUTC { return t }
            return Date().addingTimeInterval(max(0.5, startInSeconds))
        }()

        // Build a symmetric window around the center: lead-in + totality + tail-out
        let duration = leadInSeconds + max(0, totalitySeconds) + tailOutSeconds
        let (c2ms, c3ms) = makeWindow(center: center, durationSeconds: duration)

        // Compose the location that EXIF should use
        let exifLocation = typedOrDeviceLocation(latText: latText, lonText: lonText, provider: getLocation)

        // Hand the window to the real scheduler (uses correct label names)
        scheduleAutoBetween(
            c2UnixMS: c2ms,
            c3UnixMS: c3ms,
            fps: fps,
            leadInSec: leadInSeconds,
            tailOutSec: tailOutSeconds,
            getLocation: { exifLocation }
        )
        return nil
    }

    /// Quick instant window around "now" (no absolute dates needed).
    /// Good for bench bursts without ephemeris.
    @discardableResult
    func debugStartNow(
        latText: String,
        lonText: String,
        leadInSeconds: Double = 3.0,
        tailOutSeconds: Double = 3.0,
        fps: Double = 3.0,
        coreSeconds: Double = 6.0,
        getLocation: @escaping () -> CLLocation?
    ) -> String? {

        let center = Date().addingTimeInterval(1.0)  // tiny warm-up
        let duration = leadInSeconds + max(0, coreSeconds) + tailOutSeconds
        let (c2ms, c3ms) = makeWindow(center: center, durationSeconds: duration)

        let exifLocation = typedOrDeviceLocation(latText: latText, lonText: lonText, provider: getLocation)

        scheduleAutoBetween(
            c2UnixMS: c2ms,
            c3UnixMS: c3ms,
            fps: fps,
            leadInSec: leadInSeconds,
            tailOutSec: tailOutSeconds,
            getLocation: { exifLocation }
        )
        return nil
    }
}

// MARK: - Small helpers (private)
private extension CameraService {

    /// Turn a center+duration into [c2, c3] in Unix ms.
    func makeWindow(center: Date, durationSeconds: Double) -> (Int, Int) {
        let half = max(0.1, durationSeconds * 0.5)
        let c2 = center.addingTimeInterval(-half)
        let c3 = center.addingTimeInterval(+half)
        return (ms(from: c2), ms(from: c3))
    }

    /// Prefer typed lat/lon when valid; otherwise use provider.
    func typedOrDeviceLocation(latText: String, lonText: String, provider: () -> CLLocation?) -> CLLocation? {
        if let lat = Double(latText.trimmingCharacters(in: .whitespacesAndNewlines)),
           let lon = Double(lonText.trimmingCharacters(in: .whitespacesAndNewlines)),
           lat.isFinite, lon.isFinite {
            return CLLocation(latitude: lat, longitude: lon)
        }
        return provider()
    }

    /// Date → Unix milliseconds
    func ms(from date: Date) -> Int {
        Int((date.timeIntervalSince1970 * 1000.0).rounded())
    }
}
