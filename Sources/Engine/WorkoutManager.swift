import Foundation
import UIKit
import Observation

// Central coordinator for an active workout session.
// Equivalent role to the Android WorkoutService foreground service.
@Observable
@MainActor
final class WorkoutManager {
    static let shared = WorkoutManager()

    var workoutState: WorkoutState = .idle
    var isRunning = false
    var distanceMeters: Double = 0
    var hasGpsLock = false
    var gpsActive = false
    var currentWorkoutInfo: (programId: String, week: Int, day: Int)?
    /// "5:07": pace over the last 15 seconds, rather than each fix's own speed, which jumps around.
    var currentPace: String?
    private var rollingPace = RollingPace()

    private var engine: WorkoutEngine?
    private var locationTracker: LocationTracker?
    private let ttsManager = TTSManager()
    // The voice, or a TonePlayer when the cue style is Tones; chosen per workout in start().
    private var cuePlayer: any CuePlayer
    private let backgroundAudio = BackgroundAudioManager()
    private let nowPlaying = NowPlayingManager()
    private let haptics: HapticCuePlaying
    private let watchCues: WatchCuePosting
    private let liveActivity: WorkoutActivityControlling
    private var workoutTotalSeconds = 0
    private var workoutName = ""
    private var pollingTask: Task<Void, Never>?
    private var currentSessionId: UUID?
    private var splitTracker: SplitCueTracker?
    private var repository: SessionRepository?

    // `haptics`, `watchCues` and `liveActivity` are injectable so WorkoutManager can be exercised with spies.
    init(haptics: HapticCuePlaying = HapticsPlayer(), watchCues: WatchCuePosting = WatchCueNotifier(),
         liveActivity: WorkoutActivityControlling? = nil) {
        self.haptics = haptics
        self.watchCues = watchCues
        self.liveActivity = liveActivity ?? WorkoutLiveActivity()
        self.cuePlayer = ttsManager
        ttsManager.ducking = backgroundAudio
    }

    /// `workoutDay` replaces the program's day; tests pass a few seconds' worth of intervals so a
    /// whole workout runs end to end (Android's WorkoutService.testWorkoutDayOverride).
    func start(
        programId: String, week: Int, day: Int,
        prefs: UserPreferences,
        repository: SessionRepository,
        workoutDay override: WorkoutDay? = nil
    ) {
        guard !isRunning else { return }

        let workoutDay = override ?? Programs.byId(programId).workoutDay(
            week: week, day: day, skipWarmup: prefs.skipWarmup, skipCooldown: prefs.skipCooldown)
        self.repository = repository

        isRunning = true
        currentWorkoutInfo = (programId, week, day)
        workoutTotalSeconds = workoutDay.totalDurationSeconds
        workoutName = WorkoutActivityContent.workoutName(programId: programId, week: week, day: day)
        distanceMeters = 0
        hasGpsLock = false
        rollingPace.reset()
        currentPace = nil

        backgroundAudio.start()
        ttsManager.setRate(prefs.ttsSpeechRate)
        ttsManager.setVolume(prefs.ttsVolume)
        ttsManager.setLanguage(prefs.appLanguage.bcp47 ?? Locale.preferredLanguages.first)
        switch prefs.cueStyle {
        case .voice:
            cuePlayer = ttsManager
        case .tones:
            cuePlayer = TonePlayer(
                volume: prefs.ttsVolume,
                countdownThresholds: countdownWarningThresholds(
                    prefs.countdownWarning1, prefs.countdownWarning2,
                    warning2Enabled: prefs.countdownWarning2Enabled),
                ducking: backgroundAudio)
        }

        haptics.configure(strength: prefs.vibrationStrength)
        if prefs.vibrationEnabled { haptics.start() }

        nowPlaying.onPause = { [weak self] in self?.pause() }
        nowPlaying.onResume = { [weak self] in self?.resume() }
        nowPlaying.onStop = { [weak self] in self?.stop() }
        nowPlaying.start()

        if prefs.gpsEnabled && !prefs.treadmillMode {
            let tracker = LocationTracker()
            locationTracker = tracker
            tracker.onUpdate = { [weak self] update in
                guard let self else { return }
                self.distanceMeters = tracker.totalDistanceMeters
                self.hasGpsLock = tracker.hasGpsLock
                if case .active = self.workoutState {
                    self.rollingPace.add(at: update.timestamp, totalDistanceMeters: tracker.totalDistanceMeters)
                    self.currentPace = self.rollingPace.secondsPerKm.map(RollingPace.format)
                    if let sessionId = self.currentSessionId {
                        repository.addRoutePoint(RoutePoint(sessionId: sessionId, update: update))
                    }
                }
            }
            // The manager keeps its request while Location is off and delivers fixes once it comes
            // on, so a runner who switches it on mid-run is tracked; the indicator follows.
            tracker.onAvailabilityChange = { [weak self] available in
                self?.gpsActive = available
                if !available { self?.hasGpsLock = false }
            }
            tracker.start()
            gpsActive = tracker.isAvailable
        } else {
            gpsActive = false
        }

        splitTracker = SplitCueTracker.isActive(
            ttsEnabled: prefs.ttsEnabled, cueStyle: prefs.cueStyle,
            distanceCues: prefs.distanceCues, gpsTracking: locationTracker != nil
        ) ? SplitCueTracker(splitMeters: prefs.distanceCueSplitMeters) : nil

        let sessionId = repository.startSession(programId: programId, week: week, day: day)
        currentSessionId = sessionId

        let eng = WorkoutEngine(
            day: workoutDay,
            tts: cuePlayer,
            ttsEnabled: prefs.ttsEnabled,
            countdownWarnings: prefs.countdownWarnings,
            countdownWarningSeconds1: prefs.countdownWarning1,
            countdownWarningSeconds2: prefs.countdownWarning2,
            countdownWarning2Enabled: prefs.countdownWarning2Enabled,
            midIntervalCues: prefs.midIntervalCues,
            periodicTimeCues: prefs.periodicTimeCues,
            periodicTimeCueIntervalSeconds: prefs.periodicTimeCueInterval,
            clock: Self.workoutClock()
        )
        engine = eng
        eng.start(sessionId: sessionId)

        startPolling(vibrationEnabled: prefs.vibrationEnabled,
                     notifyWatch: prefs.vibrationEnabled && prefs.smartwatchCues,
                     repository: repository)
    }

    /// The engine's clock. UI tests launch with `--fast-workout` (debug builds only) to run a
    /// workout 600 times faster, so they can finish one without skipping its runs.
    private static func workoutClock() -> () -> Date {
        #if DEBUG
        if CommandLine.arguments.contains("--fast-workout") {
            let start = Date()
            return { start.addingTimeInterval(Date().timeIntervalSince(start) * 600) }
        }
        #endif
        return { .now }
    }

    func pause() {
        engine?.pause()
        locationTracker?.pause()
        // Every pause comes through here (the screen, the Lock Screen, the Live Activity): time
        // spent paused isn't running pace.
        rollingPace.reset()
        currentPace = nil
    }

    func resume() {
        engine?.resume()
        locationTracker?.resume()
    }

    func skipToNextInterval() {
        engine?.skipToNextInterval()
    }

    func skipToPreviousInterval() {
        engine?.skipToPreviousInterval()
    }

    func stop() {
        guard let engine else { cleanup(); return }

        let elapsed: Int
        switch engine.state {
        case .active(let s): elapsed = s.elapsedSessionSeconds
        case .paused(let s): elapsed = s.elapsedSessionSeconds
        default:             elapsed = 0
        }

        engine.stop()

        if let sessionId = currentSessionId {
            let distance = locationTracker?.totalDistanceMeters ?? 0
            repository?.finishSession(id: sessionId, durationSeconds: elapsed,
                                      distanceMeters: distance, completed: false)
        }
        cleanup()
    }

    // How often a running workout's time and distance are saved, so a run the app is closed
    // during (by iOS or a crash) keeps nearly all of it.
    static let checkpointIntervalSeconds = 15

    private func checkpoint(_ s: WorkoutState.ActiveSnapshot, repository: SessionRepository) {
        repository.checkpointSession(id: s.sessionId, durationSeconds: s.elapsedSessionSeconds,
                                     distanceMeters: locationTracker?.totalDistanceMeters ?? 0)
    }

    private func startPolling(vibrationEnabled: Bool, notifyWatch: Bool, repository: SessionRepository) {
        pollingTask = Task { [weak self] in
            var lastIntervalIndex = -1
            var lastCheckpointSeconds = 0
            var checkpointedPause = false
            var shownActivity: WorkoutActivityContent.Shown?
            while !Task.isCancelled {
                guard let self, let engine = self.engine else { return }

                let state = engine.state
                self.workoutState = state

                switch state {
                case .active(let s):
                    // The watch cue mirrors the phone's vibration moments: interval changes and the end.
                    if s.intervalIndex != lastIntervalIndex && lastIntervalIndex >= 0 {
                        if vibrationEnabled {
                            self.haptics.play(s.currentInterval.type == .run ? .runIntervalChange : .intervalChange)
                        }
                        if notifyWatch { self.watchCues.post(.interval(s.currentInterval)) }
                    }
                    lastIntervalIndex = s.intervalIndex
                    self.updateNowPlaying(s, isPlaying: true)
                    self.syncLiveActivity(s, paused: false, shown: &shownActivity)
                    checkpointedPause = false
                    // Queued behind any interval cue rather than cutting it off.
                    if let distance = self.locationTracker?.totalDistanceMeters,
                       let cue = self.splitTracker?.onProgress(totalMeters: distance, elapsedSeconds: s.elapsedSessionSeconds) {
                        self.cuePlayer.announce(cue, queueAdd: true)
                    }
                    if s.elapsedSessionSeconds - lastCheckpointSeconds >= Self.checkpointIntervalSeconds {
                        lastCheckpointSeconds = s.elapsedSessionSeconds
                        self.checkpoint(s, repository: repository)
                    }

                case .paused(let s):
                    self.updateNowPlaying(s, isPlaying: false)
                    self.syncLiveActivity(s, paused: true, shown: &shownActivity)
                    // A paused run is the likeliest to be closed by iOS: save it now.
                    if !checkpointedPause {
                        checkpointedPause = true
                        lastCheckpointSeconds = s.elapsedSessionSeconds
                        self.checkpoint(s, repository: repository)
                    }

                case .completed(let sessionId, let elapsed, let skippedRun):
                    if vibrationEnabled { self.haptics.play(.workoutComplete) }
                    self.liveActivity.end(final: WorkoutActivityContent.complete())
                    let distance = self.locationTracker?.totalDistanceMeters ?? 0
                    // A skipped run means the day's work wasn't done: it's saved as an early stop,
                    // so the runner repeats the day rather than moving on.
                    repository.finishSession(id: sessionId, durationSeconds: elapsed,
                                             distanceMeters: distance, completed: !skippedRun)
                    // Let the final "Workout complete" announcement (or chime) finish before
                    // cleanup() calls cuePlayer.shutdown(), which would otherwise cut the cue
                    // off. Bounded so a stuck TTS engine can't hang.
                    await self.waitForSpeechToFinish()
                    self.cleanup()
                    // After cleanup, which clears the last interval cue, so this one stays.
                    if notifyWatch { self.watchCues.post(.complete) }
                    return

                default: break
                }

                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func syncLiveActivity(_ snapshot: WorkoutState.ActiveSnapshot, paused: Bool,
                                  shown: inout WorkoutActivityContent.Shown?) {
        let state = WorkoutActivityContent.state(snapshot, paused: paused, totalSeconds: workoutTotalSeconds)
        let current = WorkoutActivityContent.Shown(intervalIndex: snapshot.intervalIndex, paused: paused,
                                                   intervalEnd: state.intervalEnd)
        guard WorkoutActivityContent.needsUpdate(previous: shown, current: current) else { return }
        if shown == nil {
            liveActivity.start(workoutName: workoutName, state: state)
        } else {
            liveActivity.update(state)
        }
        shown = current
    }

    private func updateNowPlaying(_ snapshot: WorkoutState.ActiveSnapshot, isPlaying: Bool) {
        let elapsedInInterval = snapshot.currentInterval.durationSeconds - snapshot.secondsRemainingInInterval
        nowPlaying.update(
            title: intervalLabel(snapshot.currentInterval.type),
            subtitle: Self.nowPlayingSubtitle(snapshot),
            isPlaying: isPlaying,
            elapsedSeconds: Double(max(0, elapsedInInterval)),
            durationSeconds: Double(snapshot.currentInterval.durationSeconds)
        )
    }

    // "Interval 3 of 9  •  2 runs left" — mirrors the text of Android's workout notification.
    nonisolated static func nowPlayingSubtitle(_ snapshot: WorkoutState.ActiveSnapshot) -> String {
        let progress = String(format: String(localized: "workout_interval_progress"),
                              snapshot.intervalIndex + 1, snapshot.totalIntervals)
        let runsLeft = String.localizedStringWithFormat(
            NSLocalizedString("notification_runs_remaining", comment: ""), snapshot.remainingRunIntervals)
        return "\(progress)  •  \(runsLeft)"
    }

    private func waitForSpeechToFinish() async {
        let timeoutMs = 8_000
        let pollMs = 100
        var waitedMs = 0
        while cuePlayer.isSpeaking && waitedMs < timeoutMs {
            try? await Task.sleep(for: .milliseconds(pollMs))
            waitedMs += pollMs
        }
    }

    private func cleanup() {
        pollingTask?.cancel()
        pollingTask = nil
        engine?.stop()
        engine = nil
        locationTracker?.stop()
        locationTracker = nil
        splitTracker = nil
        cuePlayer.shutdown()
        haptics.stop()
        watchCues.clear()
        backgroundAudio.stop()
        nowPlaying.stop()
        // Already ended with the finished state if the workout ran to its end.
        liveActivity.end(final: nil)
        UIApplication.shared.isIdleTimerDisabled = false
        isRunning = false
        currentWorkoutInfo = nil
        currentSessionId = nil
        rollingPace.reset()
        currentPace = nil
        repository = nil
    }
}
