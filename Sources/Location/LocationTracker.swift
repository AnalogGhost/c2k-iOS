import CoreLocation
import Observation

@Observable
final class LocationTracker: NSObject, CLLocationManagerDelegate {
    var totalDistanceMeters: Double = 0
    var isAvailable = false
    var hasGpsLock = false

    var onUpdate: ((LocationUpdate) -> Void)?
    // Location Services or the app's permission switched on or off, including mid-run.
    var onAvailabilityChange: ((Bool) -> Void)?

    private let manager = CLLocationManager()
    private var lastLocation: CLLocation?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        isAvailable = CLLocationManager.locationServicesEnabled()
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    func start() {
        #if DEBUG
        if ScreenshotSeed.simulatesRun { startSimulatedRun(); return }
        #endif
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
        manager.startUpdatingLocation()
    }

    func stop() {
        #if DEBUG
        simulatedRun?.invalidate(); simulatedRun = nil
        #endif
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    func pause() {
        #if DEBUG
        simulatedRun?.invalidate(); simulatedRun = nil
        #endif
        manager.stopUpdatingLocation()
    }

    func resume() {
        // Drop the pre-pause fix so the first post-resume update doesn't compute a distance
        // delta spanning however far the user moved (or GPS drifted) while paused.
        lastLocation = nil
        #if DEBUG
        if ScreenshotSeed.simulatesRun { startSimulatedRun(); return }
        #endif
        manager.startUpdatingLocation()
    }

    #if DEBUG
    private var simulatedRun: Timer?
    private var simulatedLatitude = 51.5045

    /// A jog north at about 6:25 per km, one fix every two seconds, through the same
    /// `didUpdateLocations` path as a real run. Store screenshots only (see `ScreenshotSeed`).
    private func startSimulatedRun() {
        isAvailable = true
        onAvailabilityChange?(true)
        let speed = 2.6, interval = 2.0, metersPerDegree = 111_320.0
        simulatedRun?.invalidate()
        simulatedRun = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            let fix = CLLocation(coordinate: CLLocationCoordinate2D(latitude: self.simulatedLatitude, longitude: -0.1520),
                                 altitude: 20, horizontalAccuracy: 4, verticalAccuracy: 4,
                                 course: 0, speed: speed, timestamp: Date())
            self.locationManager(self.manager, didUpdateLocations: [fix])
            self.simulatedLatitude += speed * interval / metersPerDegree
        }
        simulatedRun?.fire()
    }
    #endif

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        // Skip inaccurate fixes to avoid cold-start drift
        guard location.horizontalAccuracy > 0 && location.horizontalAccuracy <= 25 else { return }
        hasGpsLock = true
        if let last = lastLocation {
            let dtSeconds = location.timestamp.timeIntervalSince(last.timestamp)
            let meters = location.distance(from: last)
            guard dtSeconds > 0 && meters / dtSeconds <= DistanceCalculator.maxSpeedMps else {
                // A fix implying impossible speed is bad data, not movement (issue #30: one
                // teleporting fix added 584 km). Skip the delta and the route point, but
                // rebase on the new position so tracking resumes from wherever GPS settles.
                lastLocation = location
                return
            }
            totalDistanceMeters += meters
        }
        lastLocation = location
        onUpdate?(LocationUpdate(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            altitudeMeters: location.verticalAccuracy >= 0 ? location.altitude : nil,
            speedMps: location.speed >= 0 ? Float(location.speed) : nil,
            timestamp: location.timestamp
        ))
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        isAvailable = CLLocationManager.locationServicesEnabled() &&
            (manager.authorizationStatus == .authorizedWhenInUse ||
             manager.authorizationStatus == .authorizedAlways)
        if !isAvailable { hasGpsLock = false }
        onAvailabilityChange?(isAvailable)
    }
}
