import AppKit
import CoreText

/// Handjet, the dot-matrix face used for headers and section labels. Licensed under the SIL OFL (Fonts/OFL.txt).
enum DisplayFont {
    static let family = "Handjet"
    private(set) static var ready = false

    /// The packaged app carries the font in Resources. Builds run from the source tree read it next to this file.
    static func register() {
        guard !ready else { return }
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fonts/Handjet.ttf")
        guard let url = Bundle.main.url(forResource: "Handjet", withExtension: "ttf") ?? (FileManager.default.fileExists(atPath: source.path) ? source : nil) else { return }
        var error: Unmanaged<CFError>?
        ready = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) || NSFont(name: "Handjet-Regular", size: 12) != nil
    }
}
