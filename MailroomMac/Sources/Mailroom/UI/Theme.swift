import SwiftUI
import MailroomCore

extension Color {
    init(_ hex: UInt32, _ a: Double = 1) { self.init(cgColor: cg(hex, a)) }
    static let panel = Color(0x3A0A15), well = Color(0x24050D), raised = Color(0x5E1B2B)
    static let paper = Color(Palette.paper), soft = Color(0xD3B9B4), edge = Color(0x6B3340)
    static let newMail = Color(Palette.sky), danger = Color(0xFF9C8F)
}

extension Color { static let ink = Color(Palette.ink) }

extension Font {
    /// Rounded and heavy, like the lettering on the room's sign.
    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
}

/// The room's drawing style for the interface: flat fill, ink outline and a hard drop shadow, never a blur.
struct Inked: ViewModifier {
    var radius: CGFloat = 14, fill = Color.panel, lift: CGFloat = 5
    func body(content: Content) -> some View {
        content
            .background(fill, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Color.ink, lineWidth: 2.5))
            .background(RoundedRectangle(cornerRadius: radius).fill(Color.ink).offset(y: lift))
    }
}
/// A recessed box inside a panel: same outline, no lift.
struct Well: ViewModifier {
    var radius: CGFloat = 10
    func body(content: Content) -> some View {
        content.background(Color.well, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Color.ink.opacity(0.9), lineWidth: 1.5))
    }
}
extension View {
    func inked(_ radius: CGFloat = 14, fill: Color = .panel, lift: CGFloat = 5) -> some View { modifier(Inked(radius: radius, fill: fill, lift: lift)) }
    func well(_ radius: CGFloat = 10) -> some View { modifier(Well(radius: radius)) }
}

/// Pressable: it sits on its shadow and sinks onto it when pressed.
struct PaperButton: ButtonStyle {
    var prominent = false, danger = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        let down = c.isPressed && enabled
        return c.label.font(.system(size: 13, weight: .bold, design: .rounded))
            .padding(.horizontal, 12).frame(minHeight: 30)
            .foregroundStyle(prominent ? Color(Palette.black) : danger ? .danger : .paper)
            .background(prominent ? Color.paper : .raised, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.ink, lineWidth: 2))
            .offset(y: down ? 3 : 0)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.ink).offset(y: 3))
            .padding(.bottom, 3)
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.06), value: down)
    }
}
struct IconButton: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.paper)
            .frame(width: 32, height: 32).background(c.isPressed ? Color.raised : .clear, in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
    }
}

struct Portrait: View {
    let look: Look
    var size: CGFloat = 44
    var body: some View {
        Image(nsImage: PersonRenderer.image(look, .seated)).resizable().scaledToFit()
            .scaleEffect(1.75, anchor: .bottom).offset(y: size * 0.3)
            .frame(width: size, height: size).background(Color(0x7A0A1B)).clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.ink, lineWidth: 2))
            .accessibilityHidden(true)
    }
}

/// A small toggle in a row of filters.
struct Chip: ButtonStyle {
    var on: Bool
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 12, weight: .bold, design: .rounded)).lineLimit(1)
            .padding(.horizontal, 10).frame(height: 26)
            .foregroundStyle(on ? Color(Palette.black) : .paper)
            .background(on ? Color.paper : .raised, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.ink, lineWidth: 1.5))
            .opacity(c.isPressed ? 0.8 : 1).contentShape(Capsule())
    }
}
