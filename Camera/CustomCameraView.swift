//
//  CustomCameraView.swift
//  sunSketcher-iOS
//

import SwiftUI
import CoreLocation
import Combine

struct CustomCameraView: View {

    @ObservedObject var service: CameraService
    @StateObject private var locationMgr = SimpleLocationManager()

    // Alerts
    @State private var showAlert = false
    @State private var alertMessage = ""

    // Debug UI
    @State private var debugEnabled          = false
    @State private var useFullSim            = false
    @State private var debugLatText          = ""
    @State private var debugLonText          = ""
    @State private var debugUTCText          = ""
    @State private var debugTotalitySecText  = ""
    @State private var debugStartInSecText   = ""

    // Countdown
    @State private var countdown: String = "—"
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    // Eligibility UI
    @State private var eligibilityText: String = "Not scheduled"
    @State private var eligibilityOK: Bool = false

    // Navigation
    @State private var showMetadata = false

    var body: some View {
        VStack(spacing: 16) {

            // Preview
            CameraView(service: service)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .shadow(radius: 2)
                .frame(maxWidth: .infinity, maxHeight: 420)

            // Controls
            HStack(spacing: 16) {
                Button("Start", action: startTapped)
                    .buttonStyle(.borderedProminent)

                Button("Stop") {
                    service.cancelSchedule()
                    updateEligibility()
                }
                .buttonStyle(.bordered)

                Button("Shot") { service.warmupThenShot() }
                    .buttonStyle(.bordered)
            }

            // Metadata
            Button {
                showMetadata = true
            } label: {
                Label("Metadata", systemImage: "table")
            }
            .buttonStyle(.bordered)

            // Countdown + eligibility lines
            VStack(spacing: 4) {
                HStack {
                    Image(systemName: "timer")
                    Text("Countdown: \(countdown)")
                }
                .font(.subheadline)

                HStack {
                    Image(systemName: eligibilityOK ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(eligibilityOK ? .green : .orange)
                    Text("Eligibility: \(eligibilityText)")
                }
                .font(.subheadline)
            }

            // Instructions
            Text("Point the camera at the Sun. Auto-capture will start when the window opens.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            // Debug
            Group {
                Toggle("Enable Debug override (lat/lon & UTC time)", isOn: $debugEnabled)
                    .padding(.top, 10)

                if debugEnabled {
                    Toggle("Full eclipse simulation (D)", isOn: $useFullSim)

                    HStack {
                        TextField("lat", text: $debugLatText)
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.numbersAndPunctuation)
                        TextField("lon", text: $debugLonText)
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.numbersAndPunctuation)
                    }

                    TextField("UTC (YYYY-MM-DD HH:mm:ss)", text: $debugUTCText)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numbersAndPunctuation)

                    HStack {
                        TextField("totalitySec (e.g. 160)", text: $debugTotalitySecText)
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.numbersAndPunctuation)
                        TextField("startInSec (e.g. 8)", text: $debugStartInSecText)
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.numbersAndPunctuation)
                    }
                }
            }
        }
        .padding()
        .onAppear {
            locationMgr.start()
            service.configureSession(takesAudio: false)
            service.startSession()
            updateCountdown()
            updateEligibility()
        }
        .onDisappear { locationMgr.stop() }
        .onReceive(ticker) { _ in
            updateCountdown()
            updateEligibility()
        }
        .sheet(isPresented: $showMetadata) {
            MetadataListView()
        }
        .alert("SunSketcher", isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        } message: { Text(alertMessage) }
    }

    // MARK: - Actions

    private func startTapped() {
        service.configureSession(takesAudio: false)
        service.startSession()

        guard debugEnabled else {
            alert("Debug is off. (Wire real ephemeris → runAutoWindow.)")
            return
        }

        let totality = Double(debugTotalitySecText) ?? 160
        let startIn  = Double(debugStartInSecText)  ?? 8
        let center   = parseUTC(debugUTCText)

        if useFullSim {
            _ = service.debugStartFullEclipse(
                nowUTC: center,
                latText: debugLatText,
                lonText: debugLonText,
                totalitySeconds: totality,
                leadInSeconds: 10, tailOutSeconds: 10,
                fps: 3, startInSeconds: startIn,
                shiftFutureToNow: true,
                getLocation: { locationMgr.lastLocation }
            )
        } else {
            _ = service.debugStartNow(
                latText: debugLatText,
                lonText: debugLonText,
                leadInSeconds: 3, tailOutSeconds: 3,
                fps: 3, coreSeconds: 6,
                getLocation: { locationMgr.lastLocation }
            )
        }

        updateCountdown()
        updateEligibility()
    }

    // MARK: - Helpers

    private func parseUTC(_ text: String) -> Date? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        let df = DateFormatter()
        df.timeZone = .init(abbreviation: "UTC")
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return df.date(from: t)
    }

    private func alert(_ s: String) {
        alertMessage = s
        showAlert = true
    }

    private func updateCountdown() {
        guard let start = service.windowStart else {
            countdown = "—"
            return
        }
        let now = Date()
        if now >= start {
            countdown = "LIVE"
            return
        }
        let diff = Int(start.timeIntervalSince(now))
        let h = diff / 3600
        let m = (diff % 3600) / 60
        let s = diff % 60
        countdown = String(format: "%02d:%02d:%02d", h, m, s)
    }

    /// Very simple eligibility: (a) there is a scheduled window, and (b) you provided lat/lon or we have device location.
    private func updateEligibility() {
        guard let start = service.windowStart, let end = service.windowEnd else {
            eligibilityOK = false
            eligibilityText = "Not scheduled"
            return
        }
        // time eligibility: now within [start-5m, end+5m] OR start in the future
        let now = Date()
        let early = start.addingTimeInterval(-300)
        let late  = end.addingTimeInterval(+300)
        let timeOK = (now < late)

        // location eligibility: typed lat/lon or a recent device location
        let typedOK = Double(debugLatText) != nil && Double(debugLonText) != nil
        let deviceOK = (locationMgr.lastLocation != nil)

        eligibilityOK = timeOK && (typedOK || deviceOK)
        if !timeOK { eligibilityText = "Wrong time (no active window)" }
        else if !(typedOK || deviceOK) { eligibilityText = "No location (grant or type lat/lon)" }
        else { eligibilityText = "Ready" }
    }
}
