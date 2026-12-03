import Foundation

public enum DemoMail {
    private static let pool: [(String, String, String)] = [
        ("Northstar Utilities", "Your monthly statement is ready", "Your statement total is $84.20. Payment is due Friday."),
        ("Rina Patel", "Can we move our design review?", "Could we reschedule the meeting to Tuesday at 2:30? Please reply when you can."),
        ("Brightline Hiring", "Application update: Product Designer", "Your application moved forward. The recruiter would like to book an interview."),
        ("Alex Morgan", "Three actions from today", "Sending the follow-up list. Please take the first action by Thursday."),
        ("Account Safety", "New sign-in detected", "A sign-in from a new device was detected. Review your security settings."),
        ("Studio Letters", "The August roundup", "This edition of the newsletter collects community notes and links."),
        ("Harbor Air", "Your boarding pass", "Flight HA 218 departs at 9:40. Your itinerary is attached."),
        ("Meridian Card", "Urgent: payment overdue", "Your card payment is overdue. This is urgent. Please review the bill."),
        ("Mom", "Sunday dinner?", "Are you free for dinner this weekend? Bring the photos."),
        ("Paper & Pine", "Order shipped", "Your order has shipped. The receipt is attached."),
        ("Dev Shah", "Quick thought", "Saw this and it reminded me of you. Talk soon."),
        ("Lumen Labs Hiring", "Interview availability", "Share your availability for an interview about the design role."),
        ("Cedar Hotel", "Booking confirmed", "Your hotel booking for two nights is confirmed."),
        ("Priya N", "Calendar invite: planning", "You have an invitation to a planning meeting on Monday.")
    ]
    public static var count: Int { pool.count }
    public static func message(_ n: Int, date: Date = Date()) -> Message {
        let (who, subject, body) = pool[n % pool.count]
        let slug = who.lowercased().filter(\.isLetter)
        return Message(id: "demo-\(n)", threadId: "demo-\(n)", from: "\(who) <\(slug)@example.com>", subject: subject, snippet: body, excerpt: body, date: date)
    }
    public static let people: [Person] = [
        Person(name: "Fin", category: "Payments", details: Preset.all[0].details, look: Look(skin: 0x8A5536, hair: .curls, hairColor: 0x22141A, outfit: .shirt, accent: 0xE2A23B)),
        Person(name: "Cleo", category: "Scheduling", details: Preset.all[1].details, look: Look(skin: 0xF0C6A2, hair: .bob, hairColor: 0x7A2E1E, outfit: .hoodie, accent: 0x4FA39A)),
        Person(name: "Toby", category: "To-dos", details: Preset.all[3].details, look: Look(skin: 0xE0A97E, hair: .crop, hairColor: 0x2A1A1E, outfit: .overalls, accent: 0x7C6BB0, accessory: .headphones)),
        Person(name: "June", category: "Job applications", details: Preset.all[2].details, look: Look(skin: 0xD79A72, hair: .long, hairColor: 0x2E1C24, outfit: .cardigan, accent: 0x6FA05A))
    ]
}
