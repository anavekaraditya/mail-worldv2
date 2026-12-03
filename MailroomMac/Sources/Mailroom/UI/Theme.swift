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
    /// Headers, in Handjet. It sets small and narrow for its point size, so it is scaled up to sit level with the system text around it.
    /// Falls back to the rounded system face if the font could not be loaded.
    static func title(_ size: CGFloat) -> Font {
        DisplayFont.ready ? .custom(DisplayFont.family, size: size * 1.35).weight(.bold) : .system(size: size, weight: .heavy, design: .rounded)
    }
    /// Small uppercase section labels, such as WHAT MATTERS or a day in the list.
    static func label(_ size: CGFloat = 11) -> Font {
        DisplayFont.ready ? .custom(DisplayFont.family, size: size * 1.45).weight(.semibold) : .system(size: size, weight: .heavy, design: .rounded)
    }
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
    /// For buttons inside a settings row, where a full-size button would crowd the label.
    var compact = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        let down = c.isPressed && enabled
        return c.label.font(.system(size: compact ? 12 : 13, weight: .bold, design: .rounded)).lineLimit(1)
            .padding(.horizontal, compact ? 10 : 12).frame(minHeight: compact ? 26 : 30)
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
    func makeBody(configuration c: Configuration) -> some View { Hovering(c: c) }
    private struct Hovering: View {
        let c: Configuration
        @State private var hover = false
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            c.label.font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.paper)
                .frame(width: 32, height: 32)
                .background(c.isPressed ? Color.raised : hover && enabled ? Color.raised.opacity(0.55) : .clear, in: RoundedRectangle(cornerRadius: 8))
                .opacity(enabled ? 1 : 0.4)
                .contentShape(Rectangle()).onHover { hover = $0 }
        }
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

/// A count or state in the top bar that can be clicked, but should not shout like a button.
struct QuietPill: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 12, weight: .semibold)).lineLimit(1)
            .padding(.horizontal, 10).frame(height: 36)
            .foregroundStyle(Color.paper)
            .background(c.isPressed ? Color.raised : Color.well, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.edge, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: Settings building blocks
/// A titled group of rows in one recessed box, like a section of a Mac settings window.
struct SettingsGroup<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title.uppercased()).font(.label()).kerning(0.8)
                    .foregroundStyle(Color.soft).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) { content }.frame(maxWidth: .infinity, alignment: .leading).well(12)
            if let footer {
                Text(footer).font(.system(size: 12)).foregroundStyle(Color.soft).padding(.horizontal, 4).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Label and explanation on the left, the control on the right.
struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    var icon: String? = nil
    var tint: Color = .soft
    @ViewBuilder var control: Control
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if let icon { Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint).frame(width: 18).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}
extension SettingsRow where Control == EmptyView {
    init(title: String, detail: String? = nil, icon: String? = nil, tint: Color = .soft) { self.init(title: title, detail: detail, icon: icon, tint: tint) { EmptyView() } }
}

/// Free-form content inside a group, padded like a row.
struct SettingsBlock<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { VStack(alignment: .leading, spacing: 10) { content }.padding(14).frame(maxWidth: .infinity, alignment: .leading) }
}

struct RowDivider: View {
    var body: some View { Rectangle().fill(Color.edge.opacity(0.55)).frame(height: 1).padding(.leading, 14) }
}

/// What a service receives, folded away until someone wants to read it.
struct PrivacyNote: View {
    var title = "What leaves your Mac"
    let lines: [String]
    var link: (String, URL)? = nil
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { open.toggle() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.soft).frame(width: 18)
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.soft).rotationEffect(.degrees(open ? 90 : 0))
                }.padding(.horizontal, 14).padding(.vertical, 11).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityValue(open ? "Shown" : "Hidden")
            if open {
                RowDivider()
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(lines, id: \.self) { Text($0).font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
                    if let link { Link(link.0, destination: link.1).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.paper) }
                }.padding(.horizontal, 14).padding(.vertical, 11).padding(.leading, 28)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).well(12)
    }
}

/// A key typed into a settings group, with its action beside it.
struct KeyField: View {
    let prompt: String
    @Binding var text: String
    let action: String
    var busy = false
    var submit: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            SecureField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Color.soft.opacity(0.8)))
                .textFieldStyle(.plain).font(.system(size: 13)).padding(.horizontal, 10).frame(height: 30)
                .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.edge, lineWidth: 1))
                .onSubmit(submit)
            Button(busy ? "Checking…" : action, action: submit).buttonStyle(PaperButton(prominent: true, compact: true)).disabled(text.isEmpty || busy)
        }
    }
}

struct ErrorLine: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.circle.fill").font(.system(size: 12)).foregroundStyle(Color.danger).fixedSize(horizontal: false, vertical: true)
    }
}
