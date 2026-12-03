import SwiftUI
import SpriteKit

struct ContentView: View {
    @ObservedObject var store: MailroomStore
    @State private var scene = MailroomScene(size: CGSize(width: 1280, height: 800))

    var body: some View {
        ZStack {
            SpriteView(scene: scene, options: [.allowsTransparency])
                .ignoresSafeArea()
                .accessibilityLabel("Interactive mailroom")
                .accessibilityHint("Use arrow keys or click a floor tile to move through the room")
            VStack {
                HStack {
                    Label("MAILROOM", systemImage: "envelope.fill")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                    Spacer()
                    Text("\(store.deliveredCount) delivered  •  \(store.routedCount) routed")
                        .font(.system(.caption, design: .monospaced))
                    Button { store.receiveNextMail(); scene.triggerDelivery() } label: {
                        Label("Simulate delivery", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(16)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                Spacer()
            }
            .padding(18)
            VStack(alignment: .leading, spacing: 4) {
                Label("Arrow keys / WASD", systemImage: "keyboard")
                Label("Click a tile or character to walk", systemImage: "cursorarrow.click")
            }
            .font(.system(.caption, design: .rounded).weight(.semibold))
            .foregroundStyle(.white.opacity(0.88))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
            .padding(.leading, 22)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .allowsHitTesting(false)
            if let agent = store.selectedAgent {
                VStack(alignment: .leading, spacing: 12) {
                    HStack { Text(agent.capitalized).font(.title3.weight(.bold)); Spacer(); Button { store.selectedAgent = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain) }
                    Text(role(for: agent)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Divider()
                    Text(store.latestMessage?.category == agent ? (store.latestMessage?.summary ?? "No new summary") : "Working through the latest routed messages.")
                        .font(.body)
                    Spacer()
                    Label("Click the room to walk here", systemImage: "figure.walk")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(18)
                .frame(minWidth: 220, idealWidth: 280, maxWidth: 280,
                       minHeight: 240, idealHeight: 300, maxHeight: 300)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                .padding(.trailing, 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if let message = store.latestMessage {
                VStack {
                    Spacer()
                    HStack(alignment: .top, spacing: 12) {
                        Text(message.senderInitials).font(.headline).frame(width: 40, height: 40).background(Color(red: 0.95, green: 0.65, blue: 0.55), in: Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text(message.subject).font(.headline)
                            Text(message.summary).font(.subheadline)
                            Text(message.nextAction).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(store.isLatestRouted() ? "Routed" : "Route") {
                            guard !store.isLatestRouted() else { return }
                            store.routeLatest(to: message.category)
                            scene.triggerRoute(category: message.category)
                        }
                        .disabled(store.isLatestRouted())
                    }
                    .padding(16)
                    .frame(maxWidth: 650)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(22)
            }
        }
        .onAppear { scene.store = store }
    }

    private func role(for agent: String) -> String {
        ["mara": "Manager · triage & routing", "fin": "Payments · invoices & receipts", "cleo": "Scheduling · meetings & calendar", "toby": "Tasks · follow-ups & to-dos", "june": "Applications · job updates"][agent] ?? "Mailroom specialist"
    }
}
