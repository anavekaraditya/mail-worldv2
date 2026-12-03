import Foundation

struct MailMessage: Identifiable, Codable, Equatable {
    let id: String
    let threadId: String
    let category: String
    let senderName: String
    let senderInitials: String
    let subject: String
    let summary: String
    let nextAction: String
    let dueDate: String?
    let urgent: Bool
}

@MainActor
final class MailroomStore: ObservableObject {
    @Published var selectedAgent: String?
    @Published var deliveredCount = 0
    @Published var routedCount = 0
    @Published var latestMessage: MailMessage?
    @Published var messages: [MailMessage] = FixtureMessages.all
    private var routedMessageIDs: Set<String> = []

    func receiveNextMail() {
        guard let next = messages.first else { return }
        messages.removeFirst()
        deliveredCount += 1
        latestMessage = next
    }

    func routeLatest(to agent: String) {
        guard let latestMessage, !routedMessageIDs.contains(latestMessage.id) else { return }
        routedCount += 1
        routedMessageIDs.insert(latestMessage.id)
        selectedAgent = agent
    }

    func isLatestRouted() -> Bool {
        guard let latestMessage else { return false }
        return routedMessageIDs.contains(latestMessage.id)
    }
}

enum FixtureMessages {
    static let all: [MailMessage] = [
        .init(id: "msg_payment_001", threadId: "thread_payment_001", category: "payments", senderName: "Northstar Utilities", senderInitials: "NU", subject: "Your monthly statement is ready", summary: "An $84.20 utility bill is due September 5.", nextAction: "Review and pay the statement.", dueDate: "Sep 5", urgent: false),
        .init(id: "msg_scheduling_001", threadId: "thread_scheduling_001", category: "scheduling", senderName: "Rina Patel", senderInitials: "RP", subject: "Can we move our design review?", summary: "Rina proposes Tuesday at 2:30 PM instead of Monday.", nextAction: "Accept, decline, or suggest another time.", dueDate: nil, urgent: false),
        .init(id: "msg_applications_001", threadId: "thread_applications_001", category: "applications", senderName: "Brightline Hiring", senderInitials: "BH", subject: "Application update: Product Designer", summary: "Your application advanced to a recruiter call.", nextAction: "Choose a call time before Friday.", dueDate: "Aug 29", urgent: false),
        .init(id: "msg_todos_001", threadId: "thread_todos_001", category: "todos", senderName: "Alex Morgan", senderInitials: "AM", subject: "Three follow-ups from today", summary: "This email contains three action items for this week.", nextAction: "Add the items to your task list.", dueDate: "Sep 2", urgent: false),
        .init(id: "msg_urgent_001", threadId: "thread_urgent_001", category: "urgent", senderName: "Account Security", senderInitials: "AS", subject: "New sign-in detected", summary: "A new sign-in was detected from an unrecognized device.", nextAction: "Review the sign-in and secure the account.", dueDate: nil, urgent: true),
        .init(id: "msg_general_001", threadId: "thread_general_001", category: "general", senderName: "Studio Mail", senderInitials: "SM", subject: "August community notes", summary: "A monthly roundup of community updates and links.", nextAction: "Read later or archive.", dueDate: nil, urgent: false)
    ]
}
