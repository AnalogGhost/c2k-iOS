import SwiftUI

/// Builds a run/walk workout of the runner's own (issue #54) and lists the ones they've run.
/// Matches the Android app's CustomWorkoutScreen.
struct CustomWorkoutView: View {
    @Binding var path: [AppRoute]

    @Environment(UserPreferences.self) private var prefs

    @State private var draft = CustomWorkout.standard

    var body: some View {
        List {
            Section {
                stepper(String(localized: "custom_workout_run"), value: CustomWorkout.clock(draft.runSeconds), id: "run",
                        canDecrease: draft.runSeconds > CustomWorkout.runSteps.first!,
                        canIncrease: draft.runSeconds < CustomWorkout.runSteps.last!) { up in
                    draft = draft.with(runSeconds: CustomWorkout.step(CustomWorkout.runSteps, from: draft.runSeconds, up: up))
                }
                stepper(String(localized: "custom_workout_walk"),
                        value: draft.walkSeconds == 0 ? String(localized: "custom_workout_walk_none")
                            : CustomWorkout.clock(draft.walkSeconds),
                        id: "walk",
                        canDecrease: draft.walkSeconds > CustomWorkout.walkSteps.first!,
                        canIncrease: draft.walkSeconds < CustomWorkout.walkSteps.last!) { up in
                    let walk = CustomWorkout.step(CustomWorkout.walkSteps, from: draft.walkSeconds, up: up)
                    // With no walk the workout is one continuous run, so there's nothing to repeat.
                    draft = draft.with(walkSeconds: walk, repeats: walk == 0 ? 1 : draft.repeats)
                }
                stepper(String(localized: "custom_workout_repeats"), value: "× \(draft.repeats)", id: "repeats",
                        canDecrease: draft.walkSeconds > 0 && draft.repeats > CustomWorkout.repeatRange.lowerBound,
                        canIncrease: draft.walkSeconds > 0 && draft.repeats < CustomWorkout.repeatRange.upperBound) { up in
                    draft = draft.with(repeats: draft.repeats + (up ? 1 : -1))
                }
                Toggle("custom_workout_warmup", isOn: Binding(
                    get: { draft.warmup }, set: { draft = draft.with(warmup: $0) }))
                    .accessibilityIdentifier("custom-warmup")
                Toggle("custom_workout_cooldown", isOn: Binding(
                    get: { draft.cooldown }, set: { draft = draft.with(cooldown: $0) }))
                    .accessibilityIdentifier("custom-cooldown")
            }

            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.localizedName).font(.headline)
                    Text(durationText(draft)).font(.subheadline).foregroundStyle(.secondary)
                }
                Button {
                    start(draft)
                } label: {
                    Text("Start").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("custom-start")
            }

            if !prefs.customWorkouts.isEmpty {
                Section("custom_workout_saved") {
                    ForEach(prefs.customWorkouts, id: \.id) { workout in
                        HStack {
                            Button {
                                draft = workout
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(workout.localizedName).font(.body)
                                    Text(durationText(workout)).font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Button {
                                start(workout)
                            } label: {
                                Image(systemName: "play.fill")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text("Start"))
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                prefs.deleteCustomWorkout(workout)
                            } label: {
                                Label("custom_workout_delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(String(localized: "custom_workout_title"))
    }

    private func start(_ workout: CustomWorkout) {
        prefs.saveCustomWorkout(workout)
        path.append(.workout(programId: workout.id, week: 1, day: 1))
    }

    private func durationText(_ workout: CustomWorkout) -> String {
        String.localizedStringWithFormat(NSLocalizedString("program_preview_duration", comment: ""),
                                         workout.totalSeconds / 60)
    }

    private func stepper(_ label: String, value: String, id: String, canDecrease: Bool, canIncrease: Bool,
                         onStep: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(label)
            Spacer()
            Button { onStep(false) } label: { Image(systemName: "minus.circle.fill").font(.title2) }
                .buttonStyle(.borderless)
                .disabled(!canDecrease)
                .accessibilityLabel(Text(String(format: String(localized: "custom_workout_less"), label)))
                .accessibilityIdentifier("custom-\(id)-less")
            Text(value)
                .font(.headline.monospacedDigit())
                .frame(minWidth: 64)
                .accessibilityIdentifier("custom-\(id)-value")
            Button { onStep(true) } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                .buttonStyle(.borderless)
                .disabled(!canIncrease)
                .accessibilityLabel(Text(String(format: String(localized: "custom_workout_more"), label)))
                .accessibilityIdentifier("custom-\(id)-more")
        }
    }
}
