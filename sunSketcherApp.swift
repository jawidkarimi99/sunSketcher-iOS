import SwiftUI

@main
struct sunSketcher_iOSApp: App {
    /// One shared camera service for the whole app.
    @StateObject private var service = CameraService()

    var body: some Scene {
        WindowGroup {
            CustomCameraView(service: service)
        }
    }
}
