//
//  CameraService.swift
//  sunSketcher-iOS
//

import Foundation
import Combine
import UIKit
import AVFoundation
import Photos
import CoreLocation
import CoreGraphics
import ImageIO
import MobileCoreServices

final class CameraService: NSObject, ObservableObject {

    // MARK: Public state
    @Published var lastMessage: String = ""
    @Published var isArmed: Bool = false
    @Published var isAutoRunning: Bool = false
    @Published var countdownText: String = ""

    // 👇 NEW: expose scheduled window for countdown/eligibility
    @Published var windowStart: Date? = nil
    @Published var windowEnd: Date? = nil

    /// UI sets this to supply a current CLLocation for EXIF at capture time.
    var locationProvider: (() -> CLLocation?)?

    // MARK: Camera graph
    private let session = AVCaptureSession()
    private var photoOutput = AVCapturePhotoOutput()
    private var videoDeviceInput: AVCaptureDeviceInput?
    private let sessionQueue = DispatchQueue(label: "camera.session.queue", qos: .userInitiated)

    private var inFlightDelegates: [PhotoCaptureDelegate] = []

    private(set) var lastCapturedFileURL: URL?

    // MARK: Scheduler storage
    private var schedTimers: [Timer] = []
    private var schedIsRunning: Bool = false

    // MARK: Logging
    fileprivate func post(_ s: String) {
        DispatchQueue.main.async { [weak self] in
            self?.lastMessage = s
            print("[CameraService] \(s)")
        }
    }

    // MARK: Preview
    func makePreviewLayer() -> AVCaptureVideoPreviewLayer {
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        return layer
    }

    // MARK: Session lifecycle
    func configureSession(takesAudio: Bool = false) {
        sessionQueue.sync {
            session.beginConfiguration()
            session.sessionPreset = .photo

            // Input
            if videoDeviceInput == nil {
                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                        ?? AVCaptureDevice.default(for: .video)
                else {
                    post("✖️ No camera device.")
                    session.commitConfiguration()
                    return
                }
                do {
                    let input = try AVCaptureDeviceInput(device: device)
                    if session.canAddInput(input) {
                        session.addInput(input)
                        videoDeviceInput = input
                    } else {
                        post("✖️ Could not add camera input.")
                    }
                } catch {
                    post("✖️ Could not create video input: \(error.localizedDescription)")
                    session.commitConfiguration()
                    return
                }
            }

            // Output
            if !session.outputs.contains(photoOutput) {
                if session.canAddOutput(photoOutput) {
                    session.addOutput(photoOutput)
                } else {
                    post("✖️ Could not add photo output.")
                }
            }

            photoOutput.isHighResolutionCaptureEnabled = false
            if #available(iOS 13.0, *) { photoOutput.maxPhotoQualityPrioritization = .speed }

            session.commitConfiguration()
            post("✅ Session configured")
        }
    }

    func startSession() {
        configureSession()
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func warmupThenShot() {
        configureSession()
        if !session.isRunning {
            startSession()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                self?.capturePhotoNow()
            }
        } else {
            capturePhotoNow()
        }
    }

    // MARK: Single still
    func capturePhotoNow() {
        let settings = AVCapturePhotoSettings()
        settings.isHighResolutionPhotoEnabled = false
        if #available(iOS 13.0, *) { settings.photoQualityPrioritization = .speed }
        settings.flashMode = .off

        let delegate = PhotoCaptureDelegate { [weak self] data in
            guard let self, let data else { return }
            self.handleCapturedPhotoData(data: data, location: self.locationProvider?())
        }
        inFlightDelegates.append(delegate)

        guard let connection = photoOutput.connection(with: .video), connection.isEnabled else {
            post("✖️ No active video connection.")
            return
        }
        photoOutput.capturePhoto(with: settings, delegate: delegate)
        post("📸 Shot requested")
    }

    // MARK: Save helpers (Photos + EXIF/JSON + Core Data call-out)
    private func handleCapturedPhotoData(data: Data, location: CLLocation?) {
        // Build research JSON string we’ll both embed and store
        var payload: [String: Any] = [
            "utc": ISO8601DateFormatter().string(from: Date()),
            "device": UIDevice.current.model,
            "system": UIDevice.current.systemVersion,
            "app": "sunSketcher-iOS",
            "build": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "n/a"
        ]
        if let loc = location {
            payload["lat"] = loc.coordinate.latitude
            payload["lon"] = loc.coordinate.longitude
        }
        let jsonStr: String = (try? String(data: JSONSerialization.data(withJSONObject: payload, options: []), encoding: .utf8)) ?? "{}"

        // Stamp EXIF + JSON (TIFF.Software)
        let stamped = embedResearchMetadata(intoJPEG: data, location: location, researchJSON: jsonStr)

        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("jpg")

        do {
            try stamped.write(to: tmpURL, options: .atomic)
            lastCapturedFileURL = tmpURL
        } catch {
            post("✖️ Write temp failed: \(error.localizedDescription)")
            return
        }

        PHPhotoLibrary.requestAuthorization { [weak self] status in
            guard let self else { return }
            guard status == .authorized || status == .limited else {
                self.post("✖️ Photos permission not granted")
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .photo, fileURL: tmpURL, options: nil)
                if let loc = location { req.location = loc }
                req.creationDate = Date()
            }, completionHandler: { success, error in
                if success { self.post("✅ Saved to Photos") }
                else { self.post("✖️ Save failed: \(error?.localizedDescription ?? "unknown error")") }
            })
        }

        let lat = location?.coordinate.latitude ?? .nan
        let lon = location?.coordinate.longitude ?? .nan
        CaptureStore.shared.recordCapture(
            fileURL: tmpURL,
            timestamp: Date(),
            latitude: lat,
            longitude: lon,
            phase: "auto",
            saveToPhotos: true,
            json: jsonStr
        )
    }

    private func embedResearchMetadata(intoJPEG data: Data,
                                       location: CLLocation?,
                                       researchJSON: String) -> Data {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(src)
        else { return data }

        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, type, 1, nil) else { return data }

        let base = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any]) ?? [:]
        var meta = base

        // GPS
        if let loc = location {
            var gps = (meta[kCGImagePropertyGPSDictionary as String] as? [String: Any]) ?? [:]
            let c = loc.coordinate
            gps[kCGImagePropertyGPSLatitude as String] = abs(c.latitude)
            gps[kCGImagePropertyGPSLatitudeRef as String] = c.latitude >= 0 ? "N" : "S"
            gps[kCGImagePropertyGPSLongitude as String] = abs(c.longitude)
            gps[kCGImagePropertyGPSLongitudeRef as String] = c.longitude >= 0 ? "E" : "W"

            let dfD = DateFormatter(); dfD.timeZone = .init(abbreviation: "UTC"); dfD.dateFormat = "yyyy:MM:dd"
            let dfT = DateFormatter(); dfT.timeZone = .init(abbreviation: "UTC"); dfT.dateFormat = "HH:mm:ss.SSS"

            gps[kCGImagePropertyGPSDateStamp as String] = dfD.string(from: loc.timestamp)
            gps[kCGImagePropertyGPSTimeStamp as String] = dfT.string(from: loc.timestamp)

            meta[kCGImagePropertyGPSDictionary as String] = gps
        }

        // Research JSON in TIFF.Software
        var tiff = (meta[kCGImagePropertyTIFFDictionary as String] as? [String: Any]) ?? [:]
        tiff["Make"] = "SunSketcher"
        tiff["Model"] = "Research"
        tiff["Software"] = researchJSON
        meta[kCGImagePropertyTIFFDictionary as String] = tiff

        CGImageDestinationAddImageFromSource(dest, src, 0, meta as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return data }
        return out as Data
    }
}

// MARK: Delegate

private final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let onFinish: (Data?) -> Void
    init(onFinish: @escaping (Data?) -> Void) { self.onFinish = onFinish }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        if let error { print("✖️ Capture error: \(error)") }
        onFinish(photo.fileDataRepresentation())
    }
}

// MARK: Scheduling (C2→C3) + Debug (internal)

extension CameraService {

    func scheduleAutoBetween(
        c2UnixMS: Int,
        c3UnixMS: Int,
        fps: Double = 3.0,
        leadInSec: Double = 10.0,
        tailOutSec: Double = 10.0,
        getLocation: (() -> CLLocation?)? = nil
    ) {
        guard c3UnixMS > c2UnixMS else { post("✖️ scheduleAutoBetween: c3 must be after c2"); return }
        self.locationProvider = getLocation

        let now = Date().timeIntervalSince1970
        let c2 = TimeInterval(c2UnixMS) / 1000.0
        let c3 = TimeInterval(c3UnixMS) / 1000.0

        let startAt = max(now + 1.0, c2 - leadInSec)
        let endAt   = c3 + tailOutSec
        let spacing = 1.0 / max(0.5, min(fps, 5.0))

        var times: [TimeInterval] = []
        var t = startAt
        while t <= endAt { times.append(t); t += spacing }
        _schedule(times: times)
    }

    func cancelSchedule() {
        schedTimers.forEach { $0.invalidate() }
        schedTimers.removeAll()
        schedIsRunning = false
        isArmed = false
        isAutoRunning = false
        windowStart = nil     // 👈 clear window for countdown/eligibility
        windowEnd   = nil
        post("⏹️ Auto-capture cancelled")
    }

    private func _schedule(times: [TimeInterval]) {
        cancelSchedule()
        guard !times.isEmpty else { post("✖️ No times to schedule"); return }

        var timers: [Timer] = []
        for fire in times {
            let delay = max(0, fire - Date().timeIntervalSince1970)
            let t = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                self?.warmupThenShot()
            }
            RunLoop.main.add(t, forMode: .common)
            timers.append(t)
        }

        schedTimers = timers
        schedIsRunning = true
        isArmed = true
        isAutoRunning = true

        // 👇 NEW: set window bounds for countdown/eligibility
        let first = Date(timeIntervalSince1970: times.first!)
        let last  = Date(timeIntervalSince1970: times.last!)
        self.windowStart = first
        self.windowEnd   = last

        let fmt = DateFormatter()
        fmt.timeZone = .init(abbreviation: "UTC")
        fmt.dateFormat = "HH:mm:ss.SSS 'UTC'"
        post("✅ Eclipse plan scheduled (\(times.count)) shots. First: \(fmt.string(from: first)), Last: \(fmt.string(from: last))")
    }
}
