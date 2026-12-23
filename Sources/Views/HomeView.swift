import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(UserPreferences.self) private var prefs
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.modelContext) private var context

    @Query(sort: \WorkoutSession.startedAt, order: .reverse)
    private var allSessions: [WorkoutSession]

    @State private var path: [AppRoute] = []
    @State private var showContinuePreview = false
    // A recent run's menu (issue #56).
    @State private var shareTarget: WorkoutSession?
    @State private var deleteTarget: WorkoutSession?
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPicker = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if streak > 0 {
                    Section {
                        Text(streakText)
                            .foregroundColor(.runOrangeText)
                            .font(.subheadline)
                            .listRowBackground(Color.clear)
                            .accessibilityIdentifier("home-streak")
                    }
                }

                if workoutManager.isRunning, let info = workoutManager.currentWorkoutInfo {
                    Section {
                        Button {
                            path.append(.workout(programId: info.programId, week: info.week, day: info.day))
                        } label: {
                            Label("Workout in progress — tap to return", systemImage: "figure.run")
                                .foregroundColor(.greenText)
                        }
                    }
                }

                if !workoutManager.isRunning,
                   let finished = NextWorkoutResolver.finished(lastProgramId: prefs.lastProgramId,
                                                               repeated: prefs.repeatedWeek, sessions: allSessions) {
                    Section {
                        FinishedProgramCard(
                            finished: finished,
                            onSelectProgram: { path.append(.program(programId: $0)) },
                            onDismiss: { prefs.lastProgramId = nil }
                        )
                    }
                }

                if !workoutManager.isRunning, let next = nextWorkout {
                    Section {
                        HStack {
                            Button {
                                showContinuePreview = true
                            } label: {
                                Label(continueWorkoutText(next), systemImage: "play.fill")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            Button {
                                prefs.lastProgramId = nil
                            } label: {
                                Image(systemName: "xmark").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text("home_continue_dismiss"))
                            .accessibilityIdentifier("home-continue-dismiss")
                        }
                    }
                    .sheet(isPresented: $showContinuePreview) {
                        WorkoutPreviewSheet(
                            week: next.week,
                            day: next.day,
                            workoutDay: next.workoutDay,
                            isCompleted: false
                        ) {
                            showContinuePreview = false
                            path.append(.workout(programId: next.programId, week: next.week, day: next.day))
                        }
                        .presentationDetents([.medium, .large])
                    }

                    if let suggestion = progressionSuggestion(for: next) {
                        Section {
                            ProgressionSuggestionCard(
                                suggestion: suggestion,
                                onAccept: { accept(suggestion, for: next) },
                                onDismiss: { prefs.progressionDismissedAt = .now }
                            )
                        }
                    }
                }

                Section {
                    ForEach(Programs.all(), id: \.programId) { plan in
                        Button {
                            path.append(.program(programId: plan.programId))
                        } label: {
                            ProgramRow(plan: plan)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("program-\(plan.programId)")
                    }
                    Button {
                        path.append(.customWorkout)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("custom_workout_title").font(.headline)
                            Text("custom_workout_desc")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("program-custom")
                } header: {
                    HStack {
                        Text("Choose a program")
                        Spacer()
                        Button("home_help_me_choose") { showPicker = true }
                            .font(.footnote)
                            .textCase(nil)
                            .accessibilityIdentifier("home-help-me-choose")
                    }
                }

                if !recentSessions.isEmpty {
                    Section("Recent workouts") {
                        ForEach(recentSessions, id: \.id) { session in
                            Menu {
                                SessionMenuItems(session: session, shareTarget: $shareTarget,
                                                 deleteTarget: $deleteTarget)
                            } label: {
                                RecentSessionRow(session: session)
                                    .foregroundStyle(.primary)
                                    .contentShape(Rectangle())
                            }
                            // As in History: without a borderless button style, iOS 17 and 18 give
                            // the tap to the list row, so the menu never opens. The tint keeps the
                            // row's text from looking like a link.
                            .buttonStyle(.borderless)
                            .tint(.primary)
                            .accessibilityHint(Text("cd_more_options"))
                            .accessibilityIdentifier("home-recent-session")
                        }
                    }
                }
            }
            .navigationTitle("Starting Line")
            #if DEBUG
            .overlay(alignment: .bottomLeading) {
                if CommandLine.arguments.contains("--quick-start-trace") {
                    Text(QuickStartRequests.shared.trace.joined(separator: "; "))
                        .font(.system(size: 2))
                        .opacity(0.02)
                        .accessibilityIdentifier("debug-quick-start-trace")
                }
            }
            #endif
            // Reminders are scheduled two weeks ahead with today's next workout in their text, and
            // the widget shows it too, so both are redone whenever that could change, and on
            // return to the app for a new day.
            .task(id: nextRunInputs) {
                QuickStart.publish(QuickStart.snapshot(next: nextWorkout,
                                                       streakWeeks: WorkoutStats.streak(sessions: allSessions)))
                await RunReminderScheduler.shared.reschedule(prefs: prefs, sessions: allSessions)
            }
            .onChange(of: QuickStartRequests.shared.pending) { _, pending in
                QuickStartRequests.shared.note("change \(pending)")
                if pending { handleQuickStart() }
            }
            .onAppear {
                if ProgramRecommender.shouldOffer(answered: prefs.programPickerDone,
                                                  hasSessions: !allSessions.isEmpty,
                                                  hasProgram: prefs.lastProgramId != nil) {
                    showPicker = true
                }
                // A quick start that launched the app arrives before Home is on screen.
                QuickStartRequests.shared.note("appear \(QuickStartRequests.shared.pending)")
                if QuickStartRequests.shared.pending { handleQuickStart() }
            }
            .fullScreenCover(isPresented: $showPicker) {
                ProgramPickerView(
                    onChoose: { id in
                        prefs.programPickerDone = true
                        showPicker = false
                        path = [.program(programId: id)]
                    },
                    onSkip: {
                        prefs.programPickerDone = true
                        showPicker = false
                    }
                )
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                QuickStart.publish(QuickStart.snapshot(next: nextWorkout,
                                                       streakWeeks: WorkoutStats.streak(sessions: allSessions)))
                Task { await RunReminderScheduler.shared.reschedule(prefs: prefs, sessions: allSessions) }
            }
            .sessionActions(shareTarget: $shareTarget, deleteTarget: $deleteTarget)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { path.append(.contributors) } label: {
                        Image(systemName: "person.2")
                    }
                    .accessibilityIdentifier("nav-contributors")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { path.append(.guide) } label: {
                        Image(systemName: "book")
                    }
                    .accessibilityIdentifier("nav-guide")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { path.append(.history) } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .accessibilityIdentifier("nav-history")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { path.append(.settings) } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityIdentifier("nav-settings")
                }
            }
            .navigationDestination(for: AppRoute.self) { route in
                switch route {
                case .program(let id):
                    // Keyed by program, so a program opened from another's finished screen starts
                    // at the top instead of keeping the other's scroll position.
                    ProgramSelectView(programId: id, path: $path).id(id)
                case .workout(let id, let week, let day):
                    WorkoutView(programId: id, week: week, day: day, path: $path)
                case .history:
                    HistoryView()
                case .settings:
                    SettingsView()
                case .guide:
                    GuideView()
                case .contributors:
                    ContributorsView()
                case .customWorkout:
                    CustomWorkoutView(path: $path)
                }
            }
        }
    }

    private var recentSessions: [WorkoutSession] {
        Array(allSessions.prefix(5))
    }

    private var streak: Int {
        WorkoutStats.streak(sessions: allSessions)
    }

    private var streakText: String {
        String.localizedStringWithFormat(NSLocalizedString("home_streak", comment: ""), streak)
    }

    private func continueWorkoutText(_ next: NextWorkout) -> String {
        String(format: String(localized: "home_continue_workout"), next.displayName, next.week, next.day)
    }

    private var nextWorkout: NextWorkout? {
        prefs.nextWorkout(sessions: allSessions)
    }

    /// Goes to the workout a quick start asked for: the one running, else the next one, which
    /// starts as its screen opens. Without a program the runner stays on Home to pick one.
    private func handleQuickStart() {
        guard QuickStartRequests.shared.take() else { return }
        showPicker = false
        if let route = QuickStart.route(running: workoutManager.currentWorkoutInfo, next: nextWorkout) {
            QuickStartRequests.shared.note("route \(route)")
            path = [route]
        } else {
            path = []
        }
    }

    /// Changes whenever the reminders' or widget's text could: the settings, the program, a run.
    private var nextRunInputs: String {
        let latest = allSessions.first
        return [
            "\(prefs.remindersEnabled)", prefs.reminderWeekdays.sorted().description, "\(prefs.reminderMinuteOfDay)",
            prefs.lastProgramId ?? "", "\(prefs.repeatedWeek.map { "\($0.week)\($0.since)" } ?? "")",
            "\(allSessions.count)", "\(latest?.completedAt?.timeIntervalSince1970 ?? 0)", "\(latest?.completed ?? false)",
        ].joined(separator: "|")
    }
}

extension HomeView {
    private func progressionSuggestion(for next: NextWorkout) -> ProgressionSuggestion? {
        ProgressionAdvisor.suggest(plan: Programs.byId(next.programId), week: next.week, day: next.day,
                                   sessions: allSessions, dismissedAt: prefs.progressionDismissedAt)
    }

    private func accept(_ suggestion: ProgressionSuggestion, for next: NextWorkout) {
        switch suggestion {
        case .repeatWeek(let week, _):
            prefs.repeatedWeek = RepeatedWeek(programId: next.programId, week: week, since: .now)
        case .tryPreC25K:
            prefs.lastProgramId = Programs.idPreC25K
        }
    }
}

private struct ProgressionSuggestionCard: View {
    let suggestion: ProgressionSuggestion
    let onAccept: () -> Void
    let onDismiss: () -> Void

    private var message: String {
        let stops = String.localizedStringWithFormat(
            NSLocalizedString("progression_body_stops", comment: ""), suggestion.earlyStops)
        switch suggestion {
        case .repeatWeek(let week, _):
            return stops + " " + String(format: String(localized: "progression_body_repeat_week"), week)
        case .tryPreC25K:
            return stops + " " + String(localized: "progression_body_pre_c25k")
        }
    }

    private var action: String {
        switch suggestion {
        case .repeatWeek(let week, _):
            return String(format: String(localized: "progression_action_repeat_week"), week)
        case .tryPreC25K:
            return String(localized: "progression_action_pre_c25k")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("progression_title").font(.headline)
            Text(message).font(.subheadline)
            HStack {
                Spacer()
                Button("progression_action_dismiss", action: onDismiss)
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("progression-dismiss")
                Button(action, action: onAccept)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("progression-accept")
            }
        }
        .padding(.vertical, 4)
        // Keep the buttons as their own elements; without this the card's identifier replaces theirs.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progression-suggestion")
    }
}

private struct ProgramRow: View {
    let plan: WorkoutPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(plan.localizedName).font(.headline)
                Spacer()
                Text(String(format: String(localized: "home_program_weeks"), plan.totalWeeks))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if !plan.localizedDescription.isEmpty {
                Text(plan.localizedDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let prereq = plan.localizedPrerequisite {
                Text(prereq)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct RecentSessionRow: View {
    let session: WorkoutSession

    var body: some View {
        let displayName = Programs.localizedName(for: session.programId)
        let weekDay = Programs.weekDayLabel(programId: session.programId, week: session.week, day: session.day)
        HStack {
            Text(weekDay.map { "\($0)  ·  \(displayName)" } ?? displayName)
                .font(.subheadline)
            Spacer()
            Text(session.startedAt, style: .date)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

enum AppRoute: Hashable {
    case program(programId: String)
    case workout(programId: String, week: Int, day: Int)
    case history
    case settings
    case guide
    case contributors
    case customWorkout
}
