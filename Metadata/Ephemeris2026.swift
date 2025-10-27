//
//  Ephemeris2026.swift
//  sunSketcher-iOS
//
//  Created by Ahmad Jawid Karimi  on 10/21/25.
//

import Foundation
import CoreLocation

enum EclipseSite2026 {
    case reykjavik   // Iceland (UTC all year)
    case bilbao      // Spain (CEST = UTC+2 in August)
}

struct EclipseContactTimes {
    let c2: Date
    let c3: Date
    let siteName: String
    let coordinate: CLLocationCoordinate2D
}

func ephemeris2026(for site: EclipseSite2026) -> EclipseContactTimes {
    var comps = DateComponents()
    comps.year = 2026; comps.month = 8; comps.day = 12
    let tzUTC = TimeZone(secondsFromGMT: 0)!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tzUTC

    switch site {
    case .reykjavik:
        comps.hour = 17; comps.minute = 48; comps.second = 16
        let c2 = cal.date(from: comps)!
        comps.hour = 17; comps.minute = 49; comps.second = 17
        let c3 = cal.date(from: comps)!
        return .init(c2: c2, c3: c3,
                     siteName: "Reykjavík, Iceland",
                     coordinate: .init(latitude: 64.1466, longitude: -21.9426))
    case .bilbao:
        // Local C2/C3 = 20:27:23 / 20:27:54 CEST -> UTC-2h
        comps.hour = 18; comps.minute = 27; comps.second = 23
        let c2 = cal.date(from: comps)!
        comps.second = 54
        let c3 = cal.date(from: comps)!
        return .init(c2: c2, c3: c3,
                     siteName: "Bilbao, Spain",
                     coordinate: .init(latitude: 43.2630, longitude: -2.9350))
    }
}

func applyEphemerisToUserDefaults(_ e: EclipseContactTimes) {
    let u = UserDefaults.standard
    u.set(Int(e.c2.timeIntervalSince1970 * 1000), forKey: "c2Time")
    u.set(Int(e.c3.timeIntervalSince1970 * 1000), forKey: "c3Time")
    u.set(e.siteName, forKey: "eclipseSiteName")
    u.set([e.coordinate.latitude, e.coordinate.longitude], forKey: "eclipseSiteCoord")
    u.synchronize()
}
