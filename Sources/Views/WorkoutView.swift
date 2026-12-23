import SwiftUI
import CoreLocation
import SwiftData
import StoreKit

struct WorkoutView: View {
    let programId: String
    let week: Int
    let day: Int
    @Binding var path: [AppRoute]

    @Environment(UserPreferences.self) private var prefs
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.modelContext) private var context
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.requestReview) private var requestReview

    @State private var permissionResolved = false
    @State private var showStopDialog = false
    // The lock against stray touches, and "Hold to lock" / "Hold to unlock" for a moment after a
    // short tap. The lock covers this screen only; the Lock Screen and Live Activity still work.
    @State private var locked = false
    @State private var lockHint: LocalizedStringKey?
    @State private var personalBest: WorkoutSession?
    @State private var celebration: Celebration?
    @State private var programSummary: ProgramSummary?
    @State private var shareCard: (stats: ShareCardStats, route: [CGPoint])?
    @State private var locationManager = CLLocationManager()
    #if DEBUG
    private let simulatesRun = ScreenshotSeed.simulatesRun
    #else
    private let simulatesRun = false
    #endif

    private var programName: String {
        Programs.byId(programId).localizedName
    }

    private var isLandscape: Bool { verticalSizeClass == .compact }

    private var isCompleted: Bool {
        if case .completed = workoutManager.workoutState { return true }
        return false
    }

    private var navigationTitleText: String {
        guard let weekDay = Programs.weekDayLabel(programId: programId, week: week, day: day) else { return programName }
        return String(format: String(localized: "workout_title"), programName, weekDay)
    }

    private var lockControl: WorkoutLockControl {
        WorkoutLockControl(locked: Binding(get: { locked }, set: { locked = $0; lockHint = nil }),
                           hint: lockHint,
                           onTooShort: { lockHint = locked ? "workout_hold_to_unlock" : "workout_hold_to_lock" })
    }

    var body: some View {
        VStack(spacing: 24) {
            switch workoutManager.workoutState {
            case .active(let s):
                ActiveWorkoutContent(
                    state: s,
                    distanceMeters: workoutManager.distanceMeters,
                    currentPace: workoutManager.currentPace,
                    gpsActive: workoutManager.gpsActive,
                    hasGpsLock: workoutManager.hasGpsLock,
                    treadmillMode: prefs.treadmillMode,
                    isLandscape: isLandscape,
                    lock: lockControl,
                    locked: locked,
                    onPause: { workoutManager.pause() },
                    onStop: { showStopDialog = true },
                    onPreviousInterval: { workoutManager.skipToPreviousInterval() },
                    onNextInterval: { workoutManager.skipToNextInterval() }
                )
            case .paused(let s):
                PausedWorkoutContent(
                    state: s,
                    isLandscape: isLandscape,
                    lock: lockControl,
                    locked: locked,
                    onResume: { workoutManager.resume() },
                    onStop: { showStopDialog = true }
                )
            case .completed(let sessionId, let elapsed, let skippedRun):
                CompletedContent(
                    elapsedSeconds: elapsed,
                    skippedRun: skippedRun,
                    distanceMeters: workoutManager.distanceMeters,
                    weightKg: prefs.weightKg,
                    personalBest: personalBest,
                    celebration: celebration,
                    programName: programName,
                    programSummary: programSummary,
                    nextPrograms: Programs.nextPrograms(after: programId).map(Programs.byId),
                    onOpenProgram: { path = [.program(programId: $0)] },
                    onShare: { openShareCard(sessionId: sessionId, elapsed: elapsed) },
                    onDone: { path.removeAll() }
                )
                .onAppear {
                    loadPersonalBest(excluding: sessionId)
                    celebrateIfDue()
                    if celebration == .programFinished {
                        loadProgramSummary(currentId: sessionId, durationSeconds: elapsed)
                    }
                }
            default:
                Text(workoutManager.isRunning ? "Reconnecting…" : "Starting…")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .navigationTitle(navigationTitleText)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .task(id: lockHint.map { "\($0)" }) {
            guard lockHint != nil else { return }
            try? await Task.sleep(for: .seconds(2.5))
            lockHint = nil
        }
        .onChange(of: isCompleted) { _, completed in
            // A finished workout has nothing left to guard.
            if completed { locked = false }
        }
        .toolbar {
            // Only the completed screen needs a back control; during an active or
            // paused run the on-screen Stop button handles leaving.
            if case .completed = workoutManager.workoutState {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { path.removeAll() } label: {
                        Image(systemName: "chevron.left")
                    }
                }
            }
        }
        .sheet(isPresented: Binding(get: { shareCard != nil }, set: { if !$0 { shareCard = nil } })) {
            if let shareCard {
                ShareCardSheet(stats: shareCard.stats, route: shareCard.route,
                               message: shareCard.stats.finishedProgram
                                   ? String(format: String(localized: "celebration_share_text"), programName) : nil)
            }
        }
        .confirmationDialog("Stop workout?", isPresented: $showStopDialog, titleVisibility: .visible) {
            Button("Stop", role: .destructive) {
                workoutManager.stop()
                path.removeAll()
            }
            .accessibilityIdentifier("workout-stop-confirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your progress will be saved as incomplete.")
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = prefs.keepScreenOn
            if prefs.gpsEnabled && !simulatesRun {
                locationManager.requestWhenInUseAuthorization()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                startWorkoutIfNeeded()
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func startWorkoutIfNeeded() {
        guard !workoutManager.isRunning else { return }
        // Points the home screen's Continue card here. Set as a workout starts, not when a program
        // is opened, so browsing doesn't leave a card behind (issue #56). Matches Android.
        if !CustomWorkout.isCustom(programId) { prefs.lastProgramId = programId }
        let repo = SessionRepository(context: context)
        workoutManager.start(
            programId: programId, week: week, day: day,
            prefs: prefs, repository: repo
        )
    }

    /// Works out whether this workout finished a program or week 3, and if so asks iOS for its
    /// review prompt once the screen has settled. iOS decides whether the prompt actually shows.
    private func celebrateIfDue() {
        guard celebration == nil else { return }
        celebration = CelebrationTrigger.evaluate(after: workoutManager.workoutState,
                                                  plan: Programs.byId(programId), week: week, day: day)
        guard celebration != nil else { return }
        // UI tests and screenshots run on seeded data; iOS's review sheet would cover the screen.
        if CommandLine.arguments.contains("--screenshot-seed") { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { requestReview() }
    }

    private func loadProgramSummary(currentId: UUID, durationSeconds: Int) {
        let sessions = SessionRepository(context: context).sessions(programId: programId)
        programSummary = ProgramSummary.of(sessions: sessions, programId: programId, currentId: currentId,
                                           durationSeconds: durationSeconds,
                                           distanceMeters: workoutManager.distanceMeters)
    }

    private func openShareCard(sessionId: UUID, elapsed: Int) {
        let points = SessionRepository(context: context).routePoints(sessionId: sessionId)
        let stats = ShareCardStats(programName: programName, week: week, day: day,
                                   finishedProgram: celebration == .programFinished,
                                   durationSeconds: elapsed, distanceMeters: workoutManager.distanceMeters,
                                   date: .now, custom: CustomWorkout.isCustom(programId))
        shareCard = (stats, RouteOutline.normalized(points))
    }

    private func loadPersonalBest(excluding sessionId: UUID) {
        let repo = SessionRepository(context: context)
        personalBest = repo.bestSession(programId: programId, week: week, day: day, excluding: sessionId)
    }
}

// MARK: - Active

private struct ActiveWorkoutContent: View {
    let state: WorkoutState.ActiveSnapshot
    let distanceMeters: Double
    let currentPace: String?
    let gpsActive: Bool
    let hasGpsLock: Bool
    let treadmillMode: Bool
    let isLandscape: Bool
    let lock: WorkoutLockControl
    let locked: Bool
    let onPause: () -> Void
    let onStop: () -> Void
    let onPreviousInterval: () -> Void
    let onNextInterval: () -> Void

    private var ringColor: Color { intervalColor(state.currentInterval.type) }
    private var label: String { intervalLabel(state.currentInterval.type) }
    private var progress: Double {
        (1.0 - Double(state.secondsRemainingInInterval) / Double(state.currentInterval.durationSeconds))
            .clamped(to: 0...1)
    }

    var body: some View {
        ProgressView(value: Double(state.intervalIndex), total: Double(state.totalIntervals))

        if isLandscape {
            Spacer()
            HStack(spacing: 48) {
                ring(size: 180)
                VStack(spacing: 24) {
                    details
                    controls
                }
            }
            Spacer()
        } else {
            Spacer()
            ring(size: 220)
            if let next = state.nextInterval {
                Text(nextIntervalText(next))
                    .font(.subheadline)
                    .foregroundColor(intervalTextColor(next.type))
            }
            details
            Spacer()
            controls
        }
    }

    private func nextIntervalText(_ next: Interval) -> String {
        String(format: String(localized: "workout_next_interval"),
               intervalLabel(next.type), formatTime(next.durationSeconds))
    }

    private func ring(size: CGFloat) -> some View {
        IntervalRingView(
            progress: progress,
            ringColor: ringColor,
            accessibilityLabel: String(format: String(localized: "cd_interval_remaining"),
                                       label, formatTime(state.secondsRemainingInInterval)),
            size: size
        ) {
            VStack(spacing: 4) {
                Text(label).font(.title3.bold()).foregroundColor(intervalTextColor(state.currentInterval.type))
                Text(formatTime(state.secondsRemainingInInterval))
                    .font(.system(size: 42, weight: .bold, design: .rounded))
            }
        }
    }

    @ViewBuilder
    private var details: some View {
        VStack(spacing: 4) {
            if isLandscape, let next = state.nextInterval {
                Text(nextIntervalText(next))
                    .font(.subheadline)
                    .foregroundColor(intervalTextColor(next.type))
            }

            Text(String(format: String(localized: "workout_elapsed"), formatTime(state.elapsedSessionSeconds)))
                .font(.body)
                .foregroundStyle(.secondary)
            Text(String(format: String(localized: "workout_interval_progress"), state.intervalIndex + 1, state.totalIntervals))
                .font(.body)
                .foregroundStyle(.tertiary)

            if treadmillMode {
                Text(treadmillEffortCue(state.currentInterval.type))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if distanceMeters > 0 {
                // Large enough to read at a glance mid-run; over the last 15 seconds, so steady.
                if let currentPace {
                    Text(String(format: String(localized: "workout_pace"), currentPace))
                        .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                        .padding(.top, 8)
                        .accessibilityIdentifier("workout-current-pace")
                    Text("workout_current_pace")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 4)
                }
                Text(distanceText(distanceMeters)).font(.body)
            } else if gpsActive && !hasGpsLock {
                Text("Acquiring GPS…").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                Button(action: onPause) {
                    Label("Pause", systemImage: "pause.fill")
                }
                .accessibilityIdentifier("workout-pause")
                .buttonStyle(.borderedProminent)
                .disabled(locked)

                Button(action: onStop) {
                    Label("Stop", systemImage: "stop.fill")
                }
                .accessibilityIdentifier("workout-stop")
                .buttonStyle(.bordered)
                .tint(.secondary)
                .disabled(locked)
            }
            HStack(spacing: 24) {
                Button(action: onPreviousInterval) {
                    Label("workout_skip_back", systemImage: "backward.end.fill")
                }
                .accessibilityIdentifier("workout-previous")
                .disabled(locked || state.intervalIndex == 0)

                Button(action: onNextInterval) {
                    Label(nextLabel, systemImage: "forward.end.fill")
                }
                .accessibilityIdentifier("workout-next")
                .disabled(locked)
            }
            .buttonStyle(.borderless)
            lock
        }
    }

    private var nextLabel: LocalizedStringKey {
        switch state.currentInterval.type {
        case .warmup:     return "workout_skip_warmup"
        case .cooldown:   return "workout_skip_cooldown"
        case .run, .walk: return "workout_skip_next"
        }
    }
}

private func treadmillEffortCue(_ type: IntervalType) -> String {
    switch type {
    case .run:      return String(localized: "Comfortable running pace")
    case .walk:     return String(localized: "Brisk walking pace")
    case .warmup, .cooldown:
                    return String(localized: "Easy walking pace")
    }
}

// MARK: - Paused

private struct PausedWorkoutContent: View {
    let state: WorkoutState.ActiveSnapshot
    let isLandscape: Bool
    let lock: WorkoutLockControl
    let locked: Bool
    let onResume: () -> Void
    let onStop: () -> Void

    private var ringColor: Color { intervalColor(state.currentInterval.type) }
    private var label: String { intervalLabel(state.currentInterval.type) }
    private var progress: Double {
        (1.0 - Double(state.secondsRemainingInInterval) / Double(state.currentInterval.durationSeconds))
            .clamped(to: 0...1)
    }

    var body: some View {
        ProgressView(value: Double(state.intervalIndex), total: Double(state.totalIntervals))

        if isLandscape {
            Spacer()
            HStack(spacing: 48) {
                ring(size: 180)
                VStack(spacing: 24) {
                    details
                    controls
                }
            }
            Spacer()
        } else {
            Spacer()
            ring(size: 220)
            details
            Spacer()
            controls
        }
    }

    private func ring(size: CGFloat) -> some View {
        IntervalRingView(
            progress: progress,
            ringColor: ringColor,
            accessibilityLabel: String(format: String(localized: "cd_interval_paused"), label),
            size: size
        ) {
            VStack(spacing: 4) {
                Text(label).font(.title3.bold()).foregroundColor(intervalTextColor(state.currentInterval.type))
                Text(formatTime(state.secondsRemainingInInterval))
                    .font(.system(size: 42, weight: .bold, design: .rounded))
            }
        }
    }

    private var details: some View {
        VStack(spacing: 4) {
            Text("PAUSED")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text(String(format: String(localized: "workout_elapsed"), formatTime(state.elapsedSessionSeconds)))
                .font(.body)
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                Button(action: onResume) {
                    Label("Resume", systemImage: "play.fill")
                }
                .accessibilityIdentifier("workout-resume")
                .buttonStyle(.borderedProminent)
                .disabled(locked)

                Button(action: onStop) {
                    Label("Stop", systemImage: "stop.fill")
                }
                .accessibilityIdentifier("workout-stop")
                .buttonStyle(.bordered)
                .tint(.secondary)
                .disabled(locked)
            }
            lock
        }
    }
}

// MARK: - Completed

private struct CompletedContent: View {
    let elapsedSeconds: Int
    let skippedRun: Bool
    let distanceMeters: Double
    let weightKg: Double?
    let personalBest: WorkoutSession?
    let celebration: Celebration?
    let programName: String
    let programSummary: ProgramSummary?
    let nextPrograms: [WorkoutPlan]
    let onOpenProgram: (String) -> Void
    let onShare: () -> Void
    let onDone: () -> Void

    private var finishedProgram: Bool { celebration == .programFinished }

    var body: some View {
        if finishedProgram {
            // The program totals and next programs make this screen taller than a small phone.
            ScrollView {
                VStack(spacing: 24) {
                    header
                    workoutStats
                    if let programSummary { totals(programSummary) }
                    if !nextPrograms.isEmpty { nextProgramButtons }
                    buttons
                }
                .padding(.vertical, 8)
            }
        } else {
            Spacer()
            header
            workoutStats.padding(.top, 16)
            Spacer()
            buttons
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Text(finishedProgram ? String(format: String(localized: "celebration_title"), programName)
                                 : String(localized: "Workout Complete!"))
                .font(.largeTitle.bold())
                .foregroundColor(.greenText)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("workout-complete-title")
            Text(message)
                .font(.body).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("workout-complete-message")
        }
    }

    private var workoutStats: some View {
        VStack(spacing: 4) {
            Text(String(format: String(localized: "workout_complete_time"), formatTime(elapsedSeconds)))
                .font(.title2.bold())
            if distanceMeters > 0 {
                Text(distanceText(distanceMeters)).font(.title3)

                if let weightKg, let calories = CalorieCalculator.estimateCalories(
                    distanceMeters: distanceMeters, durationSeconds: elapsedSeconds, weightKg: weightKg
                ) {
                    Text(String(format: String(localized: "workout_calories_burned"), calories))
                        .font(.title3)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Set your weight in Settings to see calories burned")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let best = personalBest {
                VStack(spacing: 4) {
                    if elapsedSeconds < best.durationSeconds {
                        Text("New personal best!")
                            .font(.headline)
                            .foregroundColor(.greenText)
                    }
                    Text(String(format: String(localized: "workout_previous_best"), formatTime(best.durationSeconds)))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.top, 8)
            }
        }
    }

    private func totals(_ summary: ProgramSummary) -> some View {
        VStack(spacing: 4) {
            Text(String(localized: "celebration_totals")).font(.caption.bold()).foregroundStyle(.secondary)
            HStack {
                Spacer()
                StatItem(value: "\(summary.workouts)", label: workoutsLabel(count: summary.workouts))
                Spacer()
                if summary.distanceMeters > 0 {
                    StatItem(value: String(format: "%.1f", summary.distanceMeters / 1000), label: String(localized: "km"))
                    Spacer()
                }
                StatItem(value: formatDuration(summary.durationSeconds), label: String(localized: "time"))
                Spacer()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("celebration-totals")
    }

    private var nextProgramButtons: some View {
        VStack(spacing: 8) {
            Text(String(localized: "celebration_next_title")).font(.headline)
            ForEach(nextPrograms, id: \.programId) { plan in
                Button { onOpenProgram(plan.programId) } label: {
                    VStack(spacing: 2) {
                        Text(plan.localizedName).font(.body.bold())
                        Text(plan.localizedDescription)
                            .font(.caption).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("celebration-next-\(plan.programId)")
            }
        }
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            Button(action: onShare) {
                Label(String(localized: "celebration_share"), systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("workout-share")
            Button("Done", action: onDone)
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 40)
    }

    private var message: String {
        if skippedRun { return String(localized: "workout_skipped_run_not_counted") }
        if finishedProgram { return String(localized: "celebration_message") }
        return String(localized: "Great job! Keep up the good work.")
    }
}

// MARK: - Helpers

private func intervalColor(_ type: IntervalType) -> Color {
    switch type {
    case .run:              return .runOrange
    case .walk:             return .walkBlue
    case .warmup, .cooldown: return .warmCoolGreen
    }
}

func intervalLabel(_ type: IntervalType) -> String {
    switch type {
    case .run:      return String(localized: "RUN")
    case .walk:     return String(localized: "WALK")
    case .warmup:   return String(localized: "WARM UP")
    case .cooldown: return String(localized: "COOL DOWN")
    }
}

func formatTime(_ totalSeconds: Int) -> String {
    let m = totalSeconds / 60
    let s = totalSeconds % 60
    return String(format: "%d:%02d", m, s)
}

func distanceText(_ distanceMeters: Double) -> String {
    String(format: String(localized: "workout_distance_km"), locale: Locale.current, distanceMeters / 1000)
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

// MARK: - Lock

/// The lock button, with the hint below it when there is one.
struct WorkoutLockControl: View {
    @Binding var locked: Bool
    let hint: LocalizedStringKey?
    let onTooShort: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            HoldToLockButton(locked: $locked, onTooShort: onTooShort)
            // Always takes its line, so the controls above don't move when it appears.
            Text(hint ?? " ")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("workout-lock-hint")
        }
        .padding(.top, 8)
    }
}
