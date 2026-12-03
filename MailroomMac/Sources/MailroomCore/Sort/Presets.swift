import Foundation

public struct Preset: Identifiable, Equatable, Sendable {
    public let id: String, details: String, keywords: [String]
    public static let all: [Preset] = [
        .init(id: "Payments", details: "Bills, invoices, statements and anything I need to pay.", keywords: ["bill", "invoice", "payment", "statement", "overdue", "autopay"]),
        .init(id: "Scheduling", details: "Meetings, invitations, reschedules and time proposals.", keywords: ["meeting", "reschedule", "calendar", "invite", "invitation", "availability"]),
        .init(id: "Job applications", details: "Applications, recruiters, interviews and offers.", keywords: ["application", "recruiter", "interview", "hiring", "role"]),
        .init(id: "To-dos", details: "Requests and follow-ups that need me to do something.", keywords: ["follow-up", "action", "deadline", "please", "reminder"]),
        .init(id: "Receipts", details: "Order confirmations, receipts and delivery updates.", keywords: ["receipt", "order", "shipped", "delivered", "purchase"]),
        .init(id: "Newsletters", details: "Newsletters, digests and product announcements.", keywords: ["newsletter", "digest", "roundup", "edition", "unsubscribe"]),
        .init(id: "Travel", details: "Flights, hotels, bookings and itinerary changes.", keywords: ["flight", "hotel", "itinerary", "boarding", "booking"]),
        .init(id: "Personal", details: "Mail from friends and family.", keywords: ["dinner", "birthday", "weekend", "family", "photos"]),
        .init(id: "Security", details: "Sign-in alerts, verification and account safety.", keywords: ["sign-in", "password", "verification", "security", "device"])
    ]
}
