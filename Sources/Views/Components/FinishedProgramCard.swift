import SwiftUI

/// Home's card once the runner's program is finished: congratulations, and the programs that
/// follow on from it, so they don't have to find their next step in the list. Hiding it clears
/// the program, as hiding the Continue card does.
struct FinishedProgramCard: View {
    let finished: FinishedProgram
    let onSelectProgram: (String) -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Image(systemName: "trophy.fill").foregroundStyle(.orange)
                Text(String(format: String(localized: "celebration_title"), Programs.localizedName(for: finished.programId)))
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onDismiss) {
                    Image(systemName: "xmark").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("home_continue_dismiss"))
                .accessibilityIdentifier("home-finished-dismiss")
            }
            if finished.nextPrograms.isEmpty {
                Text("home_finished_no_next").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text("celebration_next_title").font(.subheadline).foregroundStyle(.secondary)
                ForEach(finished.nextPrograms, id: \.self) { id in
                    Button { onSelectProgram(id) } label: {
                        Text(Programs.localizedName(for: id)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("home-finished-next-\(id)")
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-finished-program")
    }
}
