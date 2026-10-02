import SwiftUI

enum ReaderButtonEmphasis {
    case prominent
    case secondary
}

struct ReaderButtonStyle: ButtonStyle {
    let theme: ReaderTheme
    var emphasis: ReaderButtonEmphasis = .secondary
    var compact = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(emphasis == .prominent ? .semibold : .medium)
            .foregroundStyle(emphasis == .prominent ? theme.background : theme.foreground)
            .padding(.horizontal, compact ? 7 : 12)
            .padding(.vertical, 7)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(emphasis == .prominent ? theme.foreground : theme.controlSurface)
            }
            .overlay {
                if emphasis == .secondary {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(theme.controlBorder, lineWidth: 1)
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.72 : 1) : 0.42)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
