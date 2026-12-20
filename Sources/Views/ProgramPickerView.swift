import SwiftUI

/// Two quick questions that point a new runner at one program: how long they can run now and,
/// for someone who can already run 5K, what they want next. Shown on first launch and from the
/// home screen's "Help me choose".
struct ProgramPickerView: View {
    let onChoose: (String) -> Void
    let onSkip: () -> Void

    @State private var level: RunningLevel?
    @State private var goal: RunningGoal?

    private enum Step { case level, goal, result }

    private var step: Step {
        guard let level else { return .level }
        return ProgramRecommender.needsGoal(level) && goal == nil ? .goal : .result
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch step {
                    case .level:
                        question("picker_level_question")
                        answer("picker_level_none", id: "picker-level-none") { level = RunningLevel.none }
                        answer("picker_level_minutes", id: "picker-level-minutes") { level = .minutes }
                        answer("picker_level_half_hour", id: "picker-level-half-hour") { level = .halfHour }
                        answer("picker_level_hour", id: "picker-level-hour") { level = .hour }
                    case .goal:
                        question("picker_goal_question")
                        answer("picker_goal_further", id: "picker-goal-further") { goal = .further }
                        answer("picker_goal_longer", id: "picker-goal-longer") { goal = .longer }
                        answer("picker_goal_faster", id: "picker-goal-faster") { goal = .faster }
                    case .result:
                        recommendation(ProgramRecommender.recommend(level!, goal: goal))
                    }
                    Button("picker_see_all", action: onSkip)
                        .padding(.top, 8)
                        .accessibilityIdentifier("picker-skip")
                }
                .padding()
                .animation(.default, value: step)
            }
            .navigationTitle(Text("picker_title"))
            .toolbar {
                if step != .level {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button {
                            if goal != nil { goal = nil } else { level = nil }
                        } label: {
                            Image(systemName: "chevron.backward")
                        }
                        .accessibilityLabel(Text("picker_back"))
                        .accessibilityIdentifier("picker-back")
                    }
                }
            }
        }
    }

    private func question(_ key: LocalizedStringKey) -> some View {
        Text(key).font(.title2.weight(.semibold)).padding(.bottom, 4)
    }

    private func answer(_ key: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(key)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.4)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func recommendation(_ programId: String) -> some View {
        let plan = Programs.byId(programId)
        return VStack(alignment: .leading, spacing: 12) {
            Text("picker_result_intro").font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                Text(plan.localizedName).font(.title.weight(.bold))
                if !plan.localizedDescription.isEmpty {
                    Text(plan.localizedDescription).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.12)))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("picker-result-\(programId)")
            Button {
                onChoose(programId)
            } label: {
                Text("picker_choose").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("picker-choose")
        }
    }
}
