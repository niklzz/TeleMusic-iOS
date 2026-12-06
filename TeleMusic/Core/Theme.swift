import SwiftUI

extension Color {
    /// The one app-wide accent.
    static let accentPink = Color(red: 0xE6 / 255, green: 0x43 / 255, blue: 0x66 / 255)
    static let card = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
    static let raised = Color(red: 0x2C / 255, green: 0x2C / 255, blue: 0x2E / 255)
    static let secondaryText = Color(red: 0x8E / 255, green: 0x8D / 255, blue: 0x93 / 255)
    static let hairline = Color.white.opacity(0.12)
}

enum Format {
    static func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    static func songCount(_ count: Int) -> String { count == 1 ? "1 song" : "\(count) songs" }

    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}

/// Keeps the bottom of scrolling pages clear of the floating dock.
struct DockSpace: ViewModifier {
    @EnvironmentObject private var player: PlayerController

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: player.current == nil ? 76 : 140)
        }
    }
}

extension View {
    func dockSpace() -> some View { modifier(DockSpace()) }

    /// The dark list look used across the app.
    func darkList() -> some View {
        self.listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.black)
    }
}
