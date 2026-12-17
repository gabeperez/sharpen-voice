import SwiftUI

enum DesignTokens {
    enum Spacing {
        static let xs: CGFloat = 6
        static let sm: CGFloat = 10
        static let md: CGFloat = 12
        static let lg: CGFloat = 20
        static let xl: CGFloat = 28
    }

    /// Apple HIG Concentricity: R_inner = R_outer - padding (24 - 12 = 12)
    enum Radius {
        static let outerPanel: CGFloat = 24
        static let card: CGFloat = 12
        static let control: CGFloat = 10
        static let small: CGFloat = 8
    }

    enum Icon {
        static let app = "waveform.badge.mic"
        static let recording = "waveform.circle.fill"
        static let processing = "ellipsis.circle"
        static let agentMode = "scope"
        static let proseMode = "text.alignleft"
        static let overlay = "text.cursor"
    }
}

struct KeycapBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.caption, design: .rounded).weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.quaternary.opacity(0.85), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
            )
            .lineLimit(1)
            .fixedSize()
    }
}

struct HoverSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    var isSelected: Bool = false
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(
                backgroundStyle,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .onHover { hovering in
                isHovered = hovering
            }
    }

    private var backgroundStyle: Color {
        if isSelected {
            return Color.accentColor.opacity(isHovered ? 0.18 : 0.13)
        }
        return isHovered ? Color.primary.opacity(0.07) : Color.clear
    }
}

extension View {
    func macOSHoverSurface(cornerRadius: CGFloat = DesignTokens.Radius.control, isSelected: Bool = false) -> some View {
        modifier(HoverSurfaceModifier(cornerRadius: cornerRadius, isSelected: isSelected))
    }

    @ViewBuilder
    func liquidGlassSurface<S: InsettableShape>(in shape: S, strokeOpacity: Double = 0.16) -> some View {
        if #available(macOS 26.0, *) {
            self
                .background(Color(nsColor: .windowBackgroundColor).opacity(0.62), in: shape)
                .glassEffect(.regular, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(strokeOpacity), lineWidth: 0.75))
                .clipShape(shape)
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(strokeOpacity), lineWidth: 0.75))
        }
    }
}
