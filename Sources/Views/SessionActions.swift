import SwiftUI
import SwiftData

/// Share, export the GPX route (when there is one) and delete: what can be done with one past run,
/// from History or Home's recent runs (issue #56). Matches the Android app's SessionMenu.
struct SessionMenuItems: View {
    let session: WorkoutSession
    @Binding var shareTarget: WorkoutSession?
    @Binding var deleteTarget: WorkoutSession?

    @Environment(\.modelContext) private var context

    var body: some View {
        Button {
            shareTarget = session
        } label: {
            Label("share_card_title", systemImage: "square.and.arrow.up")
        }
        .accessibilityIdentifier("session-share")
        if session.distanceMeters > 0 {
            Button {
                presentGpxExport(session: session, context: context)
            } label: {
                Label("history_export_gpx", systemImage: "map")
            }
            .accessibilityIdentifier("session-export-gpx")
        }
        Button(role: .destructive) {
            deleteTarget = session
        } label: {
            Label("Delete", systemImage: "trash")
        }
        .accessibilityIdentifier("session-delete")
    }
}

extension View {
    /// The share sheet and delete confirmation that `SessionMenuItems` and swipe-to-delete open.
    func sessionActions(shareTarget: Binding<WorkoutSession?>, deleteTarget: Binding<WorkoutSession?>) -> some View {
        modifier(SessionActionsModifier(shareTarget: shareTarget, deleteTarget: deleteTarget))
    }
}

private struct SessionActionsModifier: ViewModifier {
    @Binding var shareTarget: WorkoutSession?
    @Binding var deleteTarget: WorkoutSession?

    @Environment(\.modelContext) private var context
    @Environment(UserPreferences.self) private var prefs

    func body(content: Content) -> some View {
        content
            .sheet(item: $shareTarget) { session in
                ShareCardSheet(stats: .of(session: session),
                               route: RouteOutline.normalized(
                                   SessionRepository(context: context).routePoints(sessionId: session.id)))
            }
            .confirmationDialog("Delete workout?",
                                isPresented: Binding(get: { deleteTarget != nil },
                                                     set: { if !$0 { deleteTarget = nil } }),
                                titleVisibility: .visible,
                                presenting: deleteTarget) { session in
                Button("Delete", role: .destructive) {
                    SessionRepository(context: context).deleteSession(session, prefs: prefs)
                    deleteTarget = nil
                }
                Button("Cancel", role: .cancel) { deleteTarget = nil }
            } message: { _ in
                Text("This will permanently remove this session from your history.")
            }
    }
}

/// Writes the run's route to a .gpx file and offers it to other apps. Does nothing without GPS.
@MainActor
func presentGpxExport(session: WorkoutSession, context: ModelContext) {
    let points = SessionRepository(context: context).routePoints(sessionId: session.id)
    guard !points.isEmpty else { return }
    guard let file = try? GpxExport.writeFile(session: session, points: points) else { return }
    let av = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
       let root = scene.windows.first?.rootViewController {
        // A sheet may already be up (the menu itself on iPad); present over the topmost.
        var top = root
        while let presented = top.presentedViewController { top = presented }
        top.present(av, animated: true)
    }
}
