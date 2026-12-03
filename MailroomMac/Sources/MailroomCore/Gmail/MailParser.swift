import Foundation

/// Turns Gmail's message format into plain text. HTML is reduced to words, never rendered, and nothing is downloaded.
enum MailParser {
    static let keep = 4000

    static func message(_ o: [String: Any]) -> (message: Message, labels: Set<String>)? {
        guard let id = o["id"] as? String, let thread = o["threadId"] as? String else { return nil }
        // A strange email still arrives, with whatever could be read. One bad email must not block the rest.
        let payload = o["payload"] as? [String: Any] ?? [:]
        let ms = (o["internalDate"] as? String).flatMap(Double.init).flatMap { $0.isFinite ? $0 : nil } ?? Date().timeIntervalSince1970 * 1000
        let labels = Set(o["labelIds"] as? [String] ?? [])
        var h: [String: String] = [:]
        for x in payload["headers"] as? [[String: Any]] ?? [] { if let n = (x["name"] as? String)?.lowercased(), let v = x["value"] as? String, h[n] == nil { h[n] = v } }
        let snippet = tidy(entities(o["snippet"] as? String ?? ""))
        var budget = 200
        let plain = find("text/plain", payload, &budget).map(tidy) ?? ""
        budget = 200
        let body = plain.isEmpty ? (find("text/html", payload, &budget).map { tidy(strip($0)) } ?? "") : plain
        return (Message(id: id, threadId: thread, from: line(h["from"]), to: line(h["to"]), subject: line(h["subject"]), snippet: snippet,
                        excerpt: String((body.isEmpty ? snippet : body).prefix(keep)), date: Date(timeIntervalSince1970: ms / 1000),
                        hasUnsubscribe: h["list-unsubscribe"] != nil, seen: !labels.contains("UNREAD")), labels)
    }

    private static func line(_ s: String?) -> String { String(tidy(s ?? "").replacingOccurrences(of: "\n", with: " ").prefix(500)) }

    /// First body part of that type. Attachments are skipped, and the part count is bounded.
    private static func find(_ type: String, _ part: [String: Any], _ budget: inout Int, _ depth: Int = 0) -> String? {
        budget -= 1
        guard budget > 0, depth < 20 else { return nil }
        if (part["mimeType"] as? String)?.lowercased() == type, (part["filename"] as? String ?? "").isEmpty,
           let data = ((part["body"] as? [String: Any])?["data"] as? String).flatMap(base64url), !data.isEmpty { return text(data, part) }
        for p in part["parts"] as? [[String: Any]] ?? [] { if let t = find(type, p, &budget, depth + 1), !tidy(t).isEmpty { return t } }
        return nil
    }

    static func base64url(_ s: String) -> Data? {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        return Data(base64Encoded: b)
    }

    private static func text(_ data: Data, _ part: [String: Any]) -> String {
        let type = (part["headers"] as? [[String: Any]] ?? []).first { ($0["name"] as? String)?.lowercased() == "content-type" }?["value"] as? String ?? ""
        var named: String.Encoding?
        if let r = type.range(of: "charset=", options: .caseInsensitive) {
            let name = type[r.upperBound...].prefix { $0 != ";" }.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
            let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            if cf != kCFStringEncodingInvalidId { named = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf)) }
        }
        // Escape-based charsets look like valid UTF-8, so their label wins.
        if data.contains(0x1B), let named, let s = String(data: data, encoding: named) { return s }
        return String(data: data, encoding: .utf8) ?? named.flatMap { String(data: data, encoding: $0) } ?? String(data: data, encoding: .isoLatin1) ?? ""
    }

    static func strip(_ html: String) -> String {
        let c = Array(html.utf8.prefix(400_000))
        var out: [UInt8] = [], i = 0, skip: String?
        func lower(_ a: Int, _ b: Int) -> String { String(decoding: c[a..<b], as: UTF8.self).lowercased() }
        while i < c.count {
            guard c[i] == 60 else { if skip == nil { out.append(c[i]) }; i += 1; continue }
            if i + 3 < c.count, c[i+1] == 33, c[i+2] == 45, c[i+3] == 45 {
                i += 4; while i < c.count, !(c[i] == 62 && c[i-1] == 45 && c[i-2] == 45) { i += 1 }
                i += 1; continue
            }
            var j = i + 1; let closing = j < c.count && c[j] == 47; if closing { j += 1 }
            let start = j
            while j < c.count, (c[j] >= 65 && c[j] <= 90) || (c[j] >= 97 && c[j] <= 122) || (c[j] >= 48 && c[j] <= 57) { j += 1 }
            if j == start, !closing, start >= c.count || c[start] != 33 { if skip == nil { out.append(60) }; i += 1; continue }
            let name = lower(start, j)
            if let s = skip, !(closing && name == s) { i = start; continue }
            var quote: UInt8 = 0
            while j < c.count, skip != nil ? c[j] != 62 : (quote != 0 || c[j] != 62) {
                if quote != 0 { if c[j] == quote { quote = 0 } } else if c[j] == 34 || c[j] == 39 { quote = c[j] }
                j += 1
            }
            i = min(j + 1, c.count)
            if skip != nil { skip = nil; continue }
            if !closing, ["script", "style", "title", "noscript", "template"].contains(name) { skip = name; continue }
            if ["p", "div", "br", "tr", "li", "h1", "h2", "h3", "h4", "table", "ul", "ol", "blockquote"].contains(name) { out.append(10) } else if ["td", "th"].contains(name) { out.append(32) }
        }
        return entities(String(decoding: out, as: UTF8.self))
    }

    private static let named: [String: String] = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "rsquo": "’", "lsquo": "‘", "ldquo": "“", "rdquo": "”",
        "ndash": "–", "mdash": "—", "hellip": "…", "euro": "€", "pound": "£", "copy": "©", "reg": "®", "trade": "™", "bull": "•", "middot": "·", "eacute": "é", "zwnj": "", "shy": "", "zwj": ""]
    static func entities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = "", rest = s[...]
        while let a = rest.firstIndex(of: "&") {
            out += rest[..<a]
            let after = rest.index(after: a), window = rest[after...].prefix(12)
            if let e = window.firstIndex(of: ";"), let v = entity(String(rest[after..<e])) { out += v; rest = rest[rest.index(after: e)...] }
            else { out += "&"; rest = rest[after...] }
        }
        return out + rest
    }
    private static func entity(_ n: String) -> String? {
        if n.hasPrefix("#") {
            let d = n.dropFirst(), hex = d.hasPrefix("x") || d.hasPrefix("X")
            return UInt32(hex ? d.dropFirst() : d, radix: hex ? 16 : 10).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        return named[n]
    }

    /// Drops control and invisible characters, which senders use to pad previews or hide text.
    static func tidy(_ s: String) -> String {
        var out = String.UnicodeScalarView(), newlines = 0, space = false
        for u in s.unicodeScalars.prefix(200_000) {
            if u == "\n" || u == "\r\n".unicodeScalars.first || u == "\u{2028}" || u == "\u{2029}" { if u == "\n" || u.value > 0x2000 { newlines += 1 }; continue }
            if u.properties.isWhitespace { space = true; continue }
            if u.properties.generalCategory == .control || (u.properties.generalCategory == .format && u.value != 0x200D) || u.value == 0x034F { continue }
            if !out.isEmpty { if newlines > 0 { out.append("\n"); if newlines > 1 { out.append("\n") } } else if space { out.append(" ") } }
            newlines = 0; space = false
            out.append(u)
        }
        return String(out)
    }
}
