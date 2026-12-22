import Foundation

/// The runner's pace over the last few seconds, for the workout screen. It comes from the
/// distance covered across a time window rather than from each GPS fix's own speed, which jumps
/// around from one fix to the next, so the number can be read at a glance and holds steady.
/// Port of Android's RollingPace.
struct RollingPace {
    static let window: TimeInterval = 15
    static let minSpan: TimeInterval = 5
    /// Below about 33 minutes per km: standing, not walking.
    static let minSpeedMps = 0.5

    private struct Sample {
        let at: Date
        let totalMeters: Double
    }

    private var samples: [Sample] = []
    private let window: TimeInterval
    private let minSpan: TimeInterval

    init(window: TimeInterval = RollingPace.window, minSpan: TimeInterval = RollingPace.minSpan) {
        self.window = window
        self.minSpan = minSpan
    }

    /// A fix: when it was recorded and the workout's distance so far.
    mutating func add(at: Date, totalDistanceMeters: Double) {
        // A fix from before the last one (out of order, or the clock moved back) starts again.
        if let last = samples.last, at < last.at { samples.removeAll() }
        samples.append(Sample(at: at, totalMeters: totalDistanceMeters))
        // Keep one sample at or before the window's start, so the span covers the whole window.
        while samples.count > 2, samples[1].at <= at.addingTimeInterval(-window) { samples.removeFirst() }
    }

    /// Forgets the fixes so far: after a pause, the time spent standing still mustn't count.
    mutating func reset() { samples.removeAll() }

    /// Seconds per km, or nil with too little to go on or when the runner is all but still.
    var secondsPerKm: Int? {
        guard let first = samples.first, let last = samples.last else { return nil }
        let span = last.at.timeIntervalSince(first.at)
        guard span >= minSpan else { return nil }
        let metersPerSecond = (last.totalMeters - first.totalMeters) / span
        guard metersPerSecond >= Self.minSpeedMps else { return nil }
        return Int((1000 / metersPerSecond).rounded())
    }

    /// "5:07" for 307 seconds per km.
    static func format(_ secondsPerKm: Int) -> String {
        String(format: "%d:%02d", secondsPerKm / 60, secondsPerKm % 60)
    }
}
