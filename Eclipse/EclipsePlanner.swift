//
//  EclipsePlanner.swift
//

import Foundation

struct CapturePlan {
    let label: String
    let fireTimes: [Date]
}

enum CaptureMode {
    case standard   // conservative (≈2–5 fps)
    case burst      // aggressive (try 10 fps; device may throttle)
}

enum EclipsePhase: String {
    case preC2, totality, postC3
}

enum EclipsePlanner {
    /// Build full plan: 50 shots before C2, 50 across totality, 50 after C3.
    /// `c2UnixMS` and `c3UnixMS` are UTC.
    static func buildPlans(c2UnixMS: Int, c3UnixMS: Int, mode: CaptureMode = .standard) -> [CapturePlan] {
        let c2 = Date(timeIntervalSince1970: Double(c2UnixMS) / 1000.0)
        let c3 = Date(timeIntervalSince1970: Double(c3UnixMS) / 1000.0)

        // Spacing targets. iOS Photo capture can't truly sustain 10 fps on many devices.
        // standard: ~2–5 fps; burst: attempt 10 fps (may drop)
        let spacingPrePost: TimeInterval = (mode == .burst) ? 0.1 : 0.2  // 10 fps or 5 fps
        let countPrePost = 50

        let pre = timesRelative(to: c2, negativeWindow: 10.0, count: countPrePost, spacing: spacingPrePost, label: "preC2")
        let post = timesRelative(from: c3, positiveWindow: 10.0, count: countPrePost, spacing: spacingPrePost, label: "postC3")

        // Across totality: distribute 50 shots evenly from C2 to C3
        let totalityCount = 50
        let totalDuration = c3.timeIntervalSince(c2)
        let totalSpacing: TimeInterval
        if totalDuration <= 0 || totalityCount <= 1 {
            totalSpacing = 0.2
        } else {
            totalSpacing = max(0.1, totalDuration / Double(totalityCount - 1))
        }
        var totalTimes: [Date] = []
        for i in 0..<totalityCount {
            totalTimes.append(c2.addingTimeInterval(Double(i) * totalSpacing))
        }
        let totals = CapturePlan(label: "totality", fireTimes: totalTimes)

        return [pre, totals, post]
    }

    // MARK: helpers

    private static func timesRelative(to c2: Date, negativeWindow: TimeInterval, count: Int, spacing: TimeInterval, label: String) -> CapturePlan {
        // last `negativeWindow` seconds leading up to C2, newest at C2 - small epsilon
        let lastMoment = c2.addingTimeInterval(-0.01)
        var times: [Date] = []
        var t = lastMoment.addingTimeInterval(-negativeWindow)
        while t <= lastMoment && times.count < count {
            times.append(t)
            t = t.addingTimeInterval(spacing)
        }
        return CapturePlan(label: label, fireTimes: times)
    }

    private static func timesRelative(from c3: Date, positiveWindow: TimeInterval, count: Int, spacing: TimeInterval, label: String) -> CapturePlan {
        // first `positiveWindow` seconds after C3, starting a hair after C3
        let firstMoment = c3.addingTimeInterval(0.01)
        var times: [Date] = []
        var t = firstMoment
        while t <= firstMoment.addingTimeInterval(positiveWindow) && times.count < count {
            times.append(t)
            t = t.addingTimeInterval(spacing)
        }
        return CapturePlan(label: label, fireTimes: times)
    }

    static func phase(at date: Date, c2UnixMS: Int, c3UnixMS: Int) -> EclipsePhase {
        let c2 = Date(timeIntervalSince1970: Double(c2UnixMS) / 1000.0)
        let c3 = Date(timeIntervalSince1970: Double(c3UnixMS) / 1000.0)
        if date < c2 { return .preC2 }
        if date > c3 { return .postC3 }
        return .totality
    }
}
