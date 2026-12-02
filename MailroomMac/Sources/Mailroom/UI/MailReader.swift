import SwiftUI
import MailroomCore

/// One email, read in a popup in the middle of the room. The desk's list stays open beside it.
struct MailReader: View {
    @ObservedObject var model: OfficeModel
    let person: Person
    let letter: Letter
    var close: () -> Void

    var body: some View {
        let l = letter
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(MailDrawer.sender(l)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text("·").foregroundStyle(Color.soft).accessibilityHidden(true)
                Text(l.message.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()).font(.system(size: 12)).foregroundStyle(Color.soft).lineLimit(1)
                Spacer(minLength: 8)
                Button { MacBridge.shared.commands.send(.previousMail) } label: { Image(systemName: "chevron.up") }.buttonStyle(IconButton()).help("Previous email").accessibilityLabel("Previous email")
                Button { MacBridge.shared.commands.send(.nextMail) } label: { Image(systemName: "chevron.down") }.buttonStyle(IconButton()).help("Next email").accessibilityLabel("Next email")
                Button(action: close) { Image(systemName: "xmark") }.buttonStyle(IconButton()).help("Close").accessibilityLabel("Close email")
                    .keyboardShortcut(.cancelAction)
            }.padding(.leading, 20).padding(.trailing, 10).frame(height: 48)
            Rectangle().fill(Color.ink).frame(height: 2)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(l.message.subject.isEmpty ? "(no subject)" : l.message.subject).font(.title(20)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)
                    Text(l.message.from).font(.system(size: 12)).foregroundStyle(Color.soft).textSelection(.enabled)
                    if let line = model.lines[l.id] {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "sparkles").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.newMail).accessibilityHidden(true)
                            Text(line).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                        }.padding(10).frame(maxWidth: .infinity, alignment: .leading).well(8).accessibilityLabel("Summary: \(line)")
                    }
                    Text(l.message.excerpt.isEmpty ? l.message.snippet : l.message.excerpt).font(.system(size: 14)).lineSpacing(4).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    Text(why(l)).font(.system(size: 12)).foregroundStyle(Color.soft)
                    if !model.isDemo, let u = link(l) { Link("Open in Gmail", destination: u).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.paper) }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
            Rectangle().fill(Color.ink).frame(height: 2)
            HStack(spacing: 8) {
                Button(l.message.done ? "Not done" : "Mark done") { close(); model.setDone(l, !l.message.done) }.buttonStyle(PaperButton(prominent: true))
                if let s = model.suggestion(l) { Button { close(); model.move(l, to: s) } label: { Label("Give to \(s.name)", systemImage: "arrow.right") }.buttonStyle(PaperButton()) }
                Menu {
                    ForEach(model.people.filter { $0.id != person.id }) { p in Button("\(p.name), \(p.isManager ? "Manager" : p.category)") { close(); model.move(l, to: p) } }
                    if l.assignment.source == .unsorted { Divider(); Button("Keep with \(person.name)") { model.move(l, to: person) } }
                } label: { Label("Move to", systemImage: "chevron.down") }.menuStyle(.button).buttonStyle(PaperButton()).fixedSize()
                Spacer()
            }.padding(.horizontal, 20).padding(.vertical, 12)
        }
        .frame(maxWidth: 620).frame(minHeight: 280, maxHeight: 640).fixedSize(horizontal: false, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: 14)).inked(14).foregroundStyle(Color.paper)
        .accessibilityElement(children: .contain).accessibilityLabel("Email from \(MailDrawer.sender(l))")
    }

    private func why(_ l: Letter) -> String {
        switch l.assignment.source {
        case .user: return "You placed this with \(person.name)."
        case .jev: return "\(l.assignment.judgment?.model == "demo" ? "Demo keyword match" : "Jev"), \(Int((l.assignment.judgment?.confidence ?? 0) * 100))% sure."
        case .unsorted: return model.suggestion(l).map { "Not sure. Closest match is \($0.name)." } ?? "No desk matched this."
        }
    }

    private func link(_ l: Letter) -> URL? {
        guard let a = (try? model.store.state("gmailAccount")) ?? nil, l.message.threadId.allSatisfy(\.isHexDigit) else { return nil }
        var c = URLComponents(string: "https://mail.google.com/mail/")!
        c.queryItems = [URLQueryItem(name: "authuser", value: a)]; c.fragment = "all/\(l.message.threadId)"
        return c.url
    }
}
