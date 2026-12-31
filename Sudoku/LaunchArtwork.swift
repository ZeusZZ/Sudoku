import SwiftUI

struct LaunchArtwork: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let startedAt: Date?
    let duration: TimeInterval

    var body: some View {
        ZStack {
            Color(.systemBackground)
            TimelineView(.animation(paused: reduceMotion || startedAt == nil)) { context in
                let elapsed = startedAt.map { context.date.timeIntervalSince($0) } ?? 0
                let progress = min(1, max(0, elapsed / duration))
                Image("LaunchMark")
                    .resizable()
                    .frame(width: 112, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
                    .scaleEffect(reduceMotion ? 1 : 0.98 - 0.06 * cos(2 * .pi * progress))
                    .accessibilityLabel(Text(Consts.displayName))
            }
        }
        .ignoresSafeArea()
    }
}
