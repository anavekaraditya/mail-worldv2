import SwiftUI
import MailroomCore

/// Who writes summaries. The choice applies to the demo and the real office alike.
struct SummarySettings: View {
    @ObservedObject var model: OfficeModel
    var app: AppSession?
    var makeClaude: (String) -> ClaudeSummarizer = { ClaudeSummarizer(key: $0) }
    @State private var key = ""
    @State private var checking = false
    @State private var error: String?
    @State private var showKey = false

    private var offices: [OfficeModel] { [model] + [app?.demo, app?.gmail.model].compactMap { $0 }.filter { $0 !== model } }
    private func small(_ s: String) -> some View { Text(s).font(.system(size: 13)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }

    var body: some View {
        let mode = model.summaryMode == "auto" ? (model.summarizer == nil ? "off" : "apple") : model.summaryMode
        VStack(alignment: .leading, spacing: 12) {
            Text("Summaries").font(.title(15))
            small("A short brief at the top of each desk, and one line per email, so the important parts are hard to miss.")
            HStack(spacing: 6) {
                ForEach([("apple", "On this Mac"), ("claude", "Claude"), ("off", "Off")], id: \.0) { id, name in
                    Button(name) { choose(id) }.buttonStyle(Chip(on: mode == id)).accessibilityAddTraits(mode == id ? .isSelected : [])
                }
            }
            switch mode {
            case "apple":
                if let why = OnDevice.problem {
                    Label(why, systemImage: "exclamationmark.circle.fill").font(.system(size: 13)).foregroundStyle(Color.danger).fixedSize(horizontal: false, vertical: true)
                    Button("Open System Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension")!) }.buttonStyle(PaperButton())
                    small("Then come back and choose On this Mac again.")
                } else {
                    small("Written by Apple's model on this Mac. Your mail is not sent anywhere for this, and it costs nothing. It is a small model, so summaries are short and plain.")
                }
            case "claude":
                if model.summarizer is ClaudeSummarizer && !showKey {
                    Label("Connected. Your key is in Keychain.", systemImage: "checkmark.circle.fill").font(.system(size: 13))
                    small("Uses \(ClaudeSummarizer.modelID). So far: \(model.claudeTokens.input.formatted()) tokens in, \(model.claudeTokens.output.formatted()) out, about \(model.claudeCost.formatted(.currency(code: "USD").precision(.fractionLength(2)))) at the published price.")
                    Button("Change key…") { showKey = true }.buttonStyle(PaperButton())
                } else {
                    SecureField("Anthropic key", text: $key, prompt: Text("Anthropic API key").foregroundStyle(Color.soft.opacity(0.8)))
                        .textFieldStyle(.plain).font(.system(size: 14)).padding(10).well(8).onSubmit(connect)
                    HStack(spacing: 12) {
                        Button(checking ? "Checking…" : "Use Claude", action: connect).buttonStyle(PaperButton(prominent: true)).disabled(key.isEmpty || checking)
                        Link("Get a key", destination: URL(string: "https://platform.claude.com/settings/keys")!).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.paper)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("What leaves your Mac").font(.system(size: 13, weight: .semibold))
                    small("For each email you open a desk for: sender, subject, date and up to 4,000 characters of text go to Anthropic. Briefs send the one-line summaries, not whole emails.")
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).well(10)
            default:
                small("Desks show Gmail's preview line for each email.")
            }
            if let error { Label(error, systemImage: "exclamationmark.circle.fill").font(.system(size: 13)).foregroundStyle(Color.danger) }
        }
        .onDisappear { key = "" }
    }

    private func choose(_ id: String) {
        error = nil
        switch id {
        case "off": offices.forEach { $0.setSummaries("off", nil) }
        case "apple":
            offices.forEach { $0.setSummaries("apple", nil) }
            if OnDevice.problem == nil { offices.forEach { $0.restoreSummaries() } }
        default:
            if ((try? model.secrets.read("anthropic")) ?? nil) != nil { offices.forEach { $0.setSummaries("claude", nil); $0.restoreSummaries() } }
            else { offices.forEach { $0.setSummaries("claude", nil) } }
        }
    }
    private func connect() {
        guard !key.isEmpty, !checking else { return }
        checking = true; error = nil
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                try await makeClaude(k).verify()
                try model.secrets.write("anthropic", k)
                offices.forEach { $0.setSummaries("claude", nil); $0.restoreSummaries() }
                key = ""; showKey = false
            } catch { self.error = (error as? SummaryError)?.message ?? "The key could not be saved. \(error)" }
            checking = false
        }
    }
}
