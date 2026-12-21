import SwiftUI

/// Deep aurora backdrop shared by every screen. Liquid Glass needs
/// something behind it to refract, so the base is never flat black:
/// indigo light from the top-left, teal from the bottom-right,
/// matching the app icon's palette.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Color(red: 0.02, green: 0.03, blue: 0.08)
            RadialGradient(
                colors: [Color.indigo.opacity(0.55), .clear],
                center: .topLeading, startRadius: 0, endRadius: 430)
            RadialGradient(
                colors: [Color.teal.opacity(0.38), .clear],
                center: .bottomTrailing, startRadius: 0, endRadius: 470)
            RadialGradient(
                colors: [Color.purple.opacity(0.22), .clear],
                center: .center, startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

extension View {
    func appBackground() -> some View {
        background(AppBackground())
    }

    /// The standard Liquid Glass card used across the app.
    func glassCard(cornerRadius: CGFloat = 26) -> some View {
        glassEffect(
            .regular,
            in: RoundedRectangle(
                cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Icon-over-label tool button: fixed geometry, so labels can never
/// be squeezed into vertical wrapping the way a plain HStack did.
struct ToolButton: View {
    let title: String
    let systemImage: String
    var tint: Color = .primary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .glassEffect(.regular.interactive(), in: Circle())
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// Small horizontal glass chip button (icon + label) for card actions.
struct ChipButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Small caps section label placed above a glass card.
struct SectionLabel: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.footnote.bold())
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 6)
    }
}
