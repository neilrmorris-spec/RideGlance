import SwiftUI
import UIKit

@main
struct RideGlanceApp: App {
    @StateObject private var speed = SpeedMeter()
    @StateObject private var heart = HeartMonitor()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RideView(speed: speed, heart: heart)
                .onAppear(perform: resume)
        }
        .onChange(of: phase) { newPhase in
            switch newPhase {
            case .active:
                resume()
            case .background:
                // Everything goes off when the app isn't on screen.
                UIApplication.shared.isIdleTimerDisabled = false
                speed.stop()
                heart.stop()
            default:
                break
            }
        }
    }

    private func resume() {
        UIApplication.shared.isIdleTimerDisabled = true
        speed.start()
        heart.start()
    }
}
