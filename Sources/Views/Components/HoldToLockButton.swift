import SwiftUI
import UIKit

/// The workout screen's lock. Held for three seconds, with a ring filling round it as it's held,
/// it locks the screen's controls, or unlocks them again; let go early and nothing changes, but
/// `onTooShort` is told so the screen can say to hold it. VoiceOver activates it directly: the
/// hold guards against stray touches, which a VoiceOver double tap isn't. Port of Android's
/// HoldToLockButton.
struct HoldToLockButton: View {
    static let holdSeconds: TimeInterval = 3

    @Binding var locked: Bool
    let onTooShort: () -> Void

    @State private var progress: CGFloat = 0
    @State private var pressedAt: Date?

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.3), lineWidth: 3)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: locked ? "lock.fill" : "lock.open")
                .font(.title3)
                .foregroundStyle(locked ? Color.accentColor : Color.secondary)
        }
        .frame(width: 52, height: 52)
        .contentShape(Circle())
        // Changes the moment the ring is full, while the finger is still down.
        .onLongPressGesture(minimumDuration: Self.holdSeconds, maximumDistance: 40) {
            pressedAt = nil
            locked.toggle()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            progress = 0
        } onPressingChanged: { pressing in
            if pressing {
                pressedAt = .now
                withAnimation(.linear(duration: Self.holdSeconds)) { progress = 1 }
            } else {
                // Let go before the ring filled: says to hold it.
                if let pressedAt, Date.now.timeIntervalSince(pressedAt) < Self.holdSeconds { onTooShort() }
                pressedAt = nil
                withAnimation(.easeOut(duration: 0.15)) { progress = 0 }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(locked ? "workout_unlock" : "workout_lock"))
        .accessibilityValue(Text(locked ? "workout_locked" : "workout_unlocked"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { locked.toggle() }
        .accessibilityIdentifier("workout-lock")
    }
}
