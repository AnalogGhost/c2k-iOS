import ActivityKit
import SwiftUI
import WidgetKit

/// The running workout on the Lock Screen and in the Dynamic Island: the interval, its countdown,
/// and how far through the workout the runner is.
struct WorkoutLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(name: context.attributes.workoutName, state: context.state)
                .padding(16)
                .activityBackgroundTint(Color.black.opacity(0.75))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(state.title, systemImage: state.symbol)
                        .font(.headline)
                        .foregroundStyle(state.tint)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Countdown(state: state).font(.title2.monospacedDigit().weight(.semibold))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: state.workoutProgress).tint(state.tint)
                        Text(state.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            } compactLeading: {
                Image(systemName: state.symbol).foregroundStyle(state.tint)
            } compactTrailing: {
                Countdown(state: state)
                    .font(.caption.monospacedDigit())
                    .frame(maxWidth: 48)
            } minimal: {
                Image(systemName: state.symbol).foregroundStyle(state.tint)
            }
        }
    }
}

private struct LockScreenView: View {
    let name: String
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                // The interval's name stays whole on one line ("Calentamiento", "Échauffement"):
                // a running timer's Text takes all the width it's offered, so it's capped.
                Label(state.title, systemImage: state.symbol)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(state.tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                Countdown(state: state).font(.title2.monospacedDigit().weight(.semibold)).foregroundStyle(.white)
                    .frame(maxWidth: 96, alignment: .trailing)
            }
            ProgressView(value: state.workoutProgress).tint(state.tint)
            HStack {
                Text(name).lineLimit(1)
                Spacer()
                Text(state.subtitle).lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(.white.opacity(0.75))
        }
    }
}

/// Counts down to the interval's end on its own; stands still and says "Paused" while paused.
private struct Countdown: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        if state.kind == .complete {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(state.tint)
        } else if let remaining = state.pausedRemainingSeconds {
            VStack(alignment: .trailing, spacing: 0) {
                Text(String(format: "%d:%02d", remaining / 60, remaining % 60))
                Text(state.pausedLabel).font(.caption2).foregroundStyle(.secondary)
            }
        } else {
            Text(timerInterval: state.intervalStart...max(state.intervalStart, state.intervalEnd), countsDown: true)
                .multilineTextAlignment(.trailing)
        }
    }
}

private extension WorkoutActivityAttributes.ContentState {
    var symbol: String {
        switch kind {
        case .run: return "figure.run"
        case .walk, .warmup, .cooldown: return "figure.walk"
        case .complete: return "flag.checkered"
        }
    }

    // The app's run orange, walk blue and warm-up/cool-down green.
    var tint: Color {
        switch kind {
        case .run: return Color(red: 1.00, green: 0.42, blue: 0.21)
        case .walk: return Color(red: 0.29, green: 0.56, blue: 0.85)
        case .warmup, .cooldown, .complete: return Color(red: 0.48, green: 0.78, blue: 0.49)
        }
    }
}
