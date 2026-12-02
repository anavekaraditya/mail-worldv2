import SwiftUI

@main
struct MailroomMacApp: App {
    @StateObject private var store = MailroomStore()

    var body: some Scene {
        WindowGroup("Mailroom") {
            ContentView(store: store)
                .frame(minWidth: 960, minHeight: 640)
        }
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.automatic)
    }
}
