import SwiftUI
import SwiftData

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Environment(UserPreferences.self) private var prefs

    @Query(sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]

    @State private var deleteTarget: WorkoutSession?
    @State private var showDeleteConfirm = false
    @State private var shareTarget: WorkoutSession?

    var body: some View {
        Group {
            if sessions.isEmpty {
                ContentUnavailableView("No workouts yet", systemImage: "figure.run",
                                       description: Text("Complete a workout to see your history here."))
            } else {
                List {
                    let weekly = WorkoutStats.weeklySummary(sessions: sessions, weightKg: prefs.weightKg)
                    let monthly = WorkoutStats.monthlySummary(sessions: sessions, weightKg: prefs.weightKg)
                    let streak = WorkoutStats.streak(sessions: sessions)

                    // Same line as Home, from the same calculation, so the two never disagree.
                    if streak > 0 {
                        Section {
                            Text(String.localizedStringWithFormat(NSLocalizedString("home_streak", comment: ""), streak))
                                .foregroundColor(.runOrangeText)
                                .font(.subheadline)
                                .listRowBackground(Color.clear)
                                .accessibilityIdentifier("history-streak")
                        }
                    }

                    Section {
                        PeriodSummaryCard(
                            sectionLabel: String(localized: "history_week_section_this_week"),
                            totals: weekly.thisWeek,
                            comparisonKey: "history_week_last_week",
                            previous: weekly.lastWeek
                        )
                    }

                    Section {
                        PeriodSummaryCard(
                            sectionLabel: String(localized: "history_month_section_this_month"),
                            totals: monthly.thisMonth,
                            comparisonKey: "history_month_last_month",
                            previous: monthly.lastMonth
                        )
                    }

                    Section {
                        StatsCard(sessions: sessions, weightKg: prefs.weightKg)
                    }

                    Section("Sessions") {
                        ForEach(sessions, id: \.id) { session in
                            SessionRow(session: session,
                                       onExportGpx: { exportGpx(session: session) },
                                       onShare: { shareTarget = session })
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    deleteTarget = session
                                    showDeleteConfirm = true
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("History")
        .accessibilityIdentifier("screen-history")
        .toolbar {
            if !sessions.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    ShareLink(item: buildCsv(sessions: sessions),
                              subject: Text("history_export_chooser"),
                              message: Text("")) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(Text("history_export"))
                }
            }
        }
        .sheet(item: $shareTarget) { session in
            ShareCardSheet(stats: .of(session: session),
                           route: RouteOutline.normalized(SessionRepository(context: context).routePoints(sessionId: session.id)))
        }
        .confirmationDialog("Delete workout?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let session = deleteTarget {
                    SessionRepository(context: context).deleteSession(id: session.id)
                }
                deleteTarget = nil
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("This will permanently remove this session from your history.")
        }
    }

    private func exportGpx(session: WorkoutSession) {
        let points = SessionRepository(context: context).routePoints(sessionId: session.id)
        guard !points.isEmpty else { return }
        guard let file = try? GpxExport.writeFile(session: session, points: points) else { return }
        let av = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            root.present(av, animated: true)
        }
    }
}

private struct PeriodSummaryCard: View {
    let sectionLabel: String
    let totals: PeriodTotals
    let comparisonKey: String
    let previous: PeriodTotals

    var body: some View {
        VStack(spacing: 4) {
            Text(sectionLabel).font(.caption.bold()).foregroundStyle(.secondary)
            HStack {
                Spacer()
                StatItem(value: "\(totals.completedSessions)", label: workoutsLabel(count: totals.completedSessions))
                Spacer()
                StatItem(value: String(format: "%.1f", totals.totalKm), label: String(localized: "km"))
                Spacer()
                StatItem(value: formatDuration(totals.totalTimeSeconds), label: String(localized: "time"))
                Spacer()
                if let kcal = totals.totalCalories {
                    StatItem(value: "\(kcal)", label: String(localized: "kcal"))
                    Spacer()
                }
            }
            if previous.hasActivity {
                Text(String(format: NSLocalizedString(comparisonKey, comment: ""),
                            String(format: "%.1f", previous.totalKm), formatDuration(previous.totalTimeSeconds)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            }
        }
        .padding(.vertical, 8)
    }
}

private struct StatsCard: View {
    let sessions: [WorkoutSession]
    let weightKg: Double?

    private var completed: [WorkoutSession] { sessions.filter { $0.completed } }
    private var totalKm: Double { sessions.reduce(0) { $0 + $1.distanceMeters } / 1000 }
    private var totalSeconds: Int { sessions.reduce(0) { $0 + $1.durationSeconds } }

    private var totalCalories: Int? {
        WorkoutStats.totalCalories(sessions: sessions, weightKg: weightKg)
    }

    private var fastestPaceSecPerKm: Double? {
        WorkoutStats.fastestPaceSecPerKm(sessions: sessions)
    }

    private var longestRunMeters: Double? {
        WorkoutStats.longestRunMeters(sessions: sessions)
    }

    var body: some View {
        VStack(spacing: 4) {
            Text("Totals").font(.caption.bold()).foregroundStyle(.secondary)
            HStack {
                Spacer()
                StatItem(value: "\(completed.count)", label: workoutsLabel(count: completed.count))
                Spacer()
                StatItem(value: String(format: "%.1f", totalKm), label: String(localized: "km"))
                Spacer()
                StatItem(value: formatDuration(totalSeconds), label: String(localized: "time"))
                Spacer()
            }

            if totalCalories != nil || fastestPaceSecPerKm != nil || longestRunMeters != nil {
                Divider().padding(.vertical, 8)
                Text("Personal bests").font(.caption.bold()).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    if let totalCalories {
                        StatItem(value: "\(totalCalories)", label: String(localized: "kcal"))
                        Spacer()
                    }
                    if let pace = fastestPaceSecPerKm {
                        StatItem(value: String(format: String(localized: "workout_pace"),
                                                String(format: "%d:%02d", Int(pace) / 60, Int(pace) % 60)),
                                 label: String(localized: "pace"))
                        Spacer()
                    }
                    if let longest = longestRunMeters {
                        StatItem(value: String(format: "%.2f %@", longest / 1000, String(localized: "km")),
                                 label: String(localized: "longest"))
                        Spacer()
                    }
                }
            }
        }
        .padding(.vertical, 8)
    }
}

// The count is shown above the label, but the label still has to agree with it (Russian
// needs "2 тренировки" vs "5 тренировок"). String Catalog plurals must contain the number,
// so every form is "%lld <label>" and the number is dropped again here.
func workoutsLabel(count: Int) -> String {
    let counted = String.localizedStringWithFormat(NSLocalizedString("history_stats_workouts", comment: ""), count)
    guard let space = counted.firstIndex(of: " ") else { return counted }
    return String(counted[counted.index(after: space)...])
}

struct StatItem: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.bold())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct SessionRow: View {
    let session: WorkoutSession
    let onExportGpx: () -> Void
    let onShare: () -> Void

    private var displayName: String {
        Programs.localizedName(for: session.programId)
    }

    var body: some View {
        let weekDay = Programs.weekDayLabel(programId: session.programId, week: session.week, day: session.day)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                if session.completed {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.greenText)
                }
                Text(weekDay.map { "\(displayName)  ·  \($0)" } ?? displayName)
                    .font(.headline)
                Spacer()
                if session.distanceMeters > 0 {
                    Button(action: onExportGpx) {
                        Image(systemName: "map").foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 12)
                }
                Button(action: onShare) {
                    Image(systemName: "square.and.arrow.up").foregroundColor(.accentColor)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "share_card_title"))
                .accessibilityIdentifier("history-share")
            }
            Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.subheadline).foregroundStyle(.secondary)
            if session.distanceMeters > 0 {
                Text("\(distanceText(session.distanceMeters))  ·  \(formatDuration(session.durationSeconds))")
                    .font(.subheadline)
            } else {
                Text(formatDuration(session.durationSeconds)).font(.subheadline)
            }
        }
        .padding(.vertical, 4)
    }
}

func formatDuration(_ totalSeconds: Int) -> String {
    let h = totalSeconds / 3600
    let m = (totalSeconds % 3600) / 60
    let s = totalSeconds % 60
    return h > 0
        ? String(format: "%d:%02d:%02d", h, m, s)
        : String(format: "%d:%02d", m, s)
}

func buildCsv(sessions: [WorkoutSession]) -> String {
    let header = "Program,Week,Day,Date,Duration,Distance_m,Completed"
    let rows = sessions.map { s in
        let name = Programs.all().first(where: { $0.programId == s.programId })?.displayName
            ?? CustomWorkout.parse(s.programId).map { "\"\($0.englishName)\"" }
            ?? s.programId
        let date = s.startedAt.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
        return "\(name),\(s.week),\(s.day),\(date),\(formatDuration(s.durationSeconds)),\(Int(s.distanceMeters)),\(s.completed)"
    }
    return ([header] + rows).joined(separator: "\n")
}
