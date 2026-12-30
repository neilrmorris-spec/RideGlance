import Combine
import CoreLocation
import Foundation

/// Speed as reported by the GPS chip. Publishes only when the number changes,
/// so the screen isn't redrawn for nothing.
final class SpeedMeter: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var tenthsMPH: Int?
    @Published private(set) var note: String? = "Finding GPS"

    private let manager = CLLocationManager()
    private var staleTimer: Timer?
    private var lastFix = Date.distantPast
    private var running = false

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .fitness
        manager.desiredAccuracy = kCLLocationAccuracyBest // needed for a real speed reading
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
    }

    func start() {
        guard !running else { return }
        running = true
        begin()
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.checkStale() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        staleTimer = timer
    }

    func stop() {
        running = false
        manager.stopUpdatingLocation()
        staleTimer?.invalidate()
        staleTimer = nil
        show(nil, note: "Finding GPS")
    }

    private func begin() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            if manager.accuracyAuthorization == .reducedAccuracy {
                show(nil, note: "Turn on Precise Location")
            }
            manager.startUpdatingLocation()
        default:
            show(nil, note: "Allow Location in Settings")
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if running { begin() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard running, let fix = locations.last,
              abs(fix.timestamp.timeIntervalSinceNow) < 5, fix.speed >= 0 else { return }
        lastFix = Date()
        let mph = fix.speed * 2.236936
        // GPS drifts a little while you stand still; show that as zero.
        show(mph < 1 ? 0 : Int((mph * 10).rounded()), note: nil)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Temporary failures are normal under trees; checkStale() blanks old numbers.
    }

    private func checkStale() {
        if tenthsMPH != nil, Date().timeIntervalSince(lastFix) > 6 {
            show(nil, note: "Finding GPS")
        }
    }

    private func show(_ value: Int?, note newNote: String?) {
        if tenthsMPH != value { tenthsMPH = value }
        if note != newNote { note = newNote }
    }
}
