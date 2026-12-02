import AppKit

/// `Mailroom --snapshot-check <reference folder>`: renders every screen again and compares it with the saved references.
/// Catches unintended visual changes. After an intended change, refresh the references with `snapshot.sh update`.
@MainActor
enum SnapshotCheck {
    /// A pixel counts as changed when any channel moves by more than this, out of 255. Absorbs anti-aliasing noise.
    static let channelTolerance = 24
    /// Share of changed pixels allowed. The room's wall clock shows the real time, and the room renders at the display's scale, so it moves a little between runs. A desk light changing moves several percent.
    /// Settings shows the time of the last Gmail check.
    static let allowed: [String: Double] = ["room.png": 0.008, "wide.png": 0.008, "spotlight.png": 0.008, "settings-gmail-on.png": 0.012]
    static let defaultAllowed = 0.0005

    static func run(_ reference: String) async -> Bool {
        let ref = URL(fileURLWithPath: reference)
        let out = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("mailroom-snapshot-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        await Snapshot.run(out.path)
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: ref.path)) ?? []).filter { $0.hasSuffix(".png") && !$0.hasSuffix(".diff.png") }.sorted()
        guard !names.isEmpty else { print("No reference images in \(ref.path). Run snapshot.sh update first."); return false }
        var failed: [String] = []
        for n in names {
            let a = ref.appendingPathComponent(n), b = out.appendingPathComponent(n)
            guard let old = image(a) else { continue }
            guard var new = image(b) else { print("MISSING \(n): no longer rendered"); failed.append(n); continue }
            // SpriteKit renders at the display's scale, so the room can come out at 1× or 2×. Compare at the reference size.
            if new.width != old.width, new.width % old.width == 0, new.height * old.width == old.height * new.width, let s = resized(new, old.width, old.height) { new = s }
            guard old.width == new.width, old.height == new.height else {
                print("CHANGED \(n): size \(old.width)×\(old.height) → \(new.width)×\(new.height)"); failed.append(n); continue
            }
            let (share, diff) = compare(old, new)
            let limit = allowed[n] ?? defaultAllowed
            if share > limit {
                let path = out.appendingPathComponent(n.replacingOccurrences(of: ".png", with: ".diff.png"))
                if let diff { try? NSBitmapImageRep(cgImage: diff).representation(using: .png, properties: [:])?.write(to: path) }
                print("CHANGED \(n): \(String(format: "%.2f", share * 100))% of pixels. New render: \(b.path). Changes in red: \(path.path)")
                failed.append(n)
            } else { print("same    \(n)" + (share > 0 ? String(format: " (%.3f%% moved, %.2f%% allowed)", share * 100, limit * 100) : "")) }
        }
        let added = ((try? FileManager.default.contentsOfDirectory(atPath: out.path)) ?? []).filter { $0.hasSuffix(".png") && !$0.hasSuffix(".diff.png") && !names.contains($0) }
        for n in added.sorted() { print("NEW     \(n): no reference yet") }
        print(failed.isEmpty ? "ALL SCREENS MATCH (\(names.count))" : "\(failed.count) of \(names.count) screens changed")
        if failed.isEmpty { try? FileManager.default.removeItem(at: out) }
        return failed.isEmpty
    }

    private static func resized(_ i: CGImage, _ w: Int, _ h: Int) -> CGImage? {
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        c?.interpolationQuality = .high; c?.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c?.makeImage()
    }

    private static func image(_ u: URL) -> CGImage? {
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(s, 0, nil)
    }

    private static func pixels(_ i: CGImage) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: i.width * i.height * 4)
        buf.withUnsafeMutableBytes { p in
            let c = CGContext(data: p.baseAddress, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
        }
        return buf
    }

    /// Share of changed pixels, and the new render faded with changes painted red.
    static func compare(_ old: CGImage, _ new: CGImage) -> (Double, CGImage?) {
        let a = pixels(old), b = pixels(new)
        var out = [UInt8](repeating: 0, count: b.count), changed = 0
        for p in stride(from: 0, to: a.count, by: 4) {
            var moved = false
            for k in 0..<4 where abs(Int(a[p + k]) - Int(b[p + k])) > channelTolerance { moved = true; break }
            if moved { changed += 1; out[p] = 255; out[p + 1] = 0; out[p + 2] = 0; out[p + 3] = 255 }
            else { for k in 0..<3 { out[p + k] = UInt8(Int(b[p + k]) / 4 + 96) }; out[p + 3] = 255 }
        }
        let w = new.width, h = new.height
        let img = out.withUnsafeMutableBytes { p in
            CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
        return (Double(changed) / Double(max(1, w * h)), img)
    }
}
