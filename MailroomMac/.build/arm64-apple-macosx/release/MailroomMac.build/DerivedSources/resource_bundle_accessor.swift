import Foundation

extension Foundation.Bundle {
    static let module: Bundle = {
        let mainPath = Bundle.main.bundleURL.appendingPathComponent("MailroomMac_MailroomMac.bundle").path
        let buildPath = "/Users/adityaanavekar/Projects/mail-worldv2/MailroomMac/.build/arm64-apple-macosx/release/MailroomMac_MailroomMac.bundle"

        let preferredBundle = Bundle(path: mainPath)

        guard let bundle = preferredBundle ?? Bundle(path: buildPath) else {
            // Users can write a function called fatalError themselves, we should be resilient against that.
            Swift.fatalError("could not load resource bundle: from \(mainPath) or \(buildPath)")
        }

        return bundle
    }()
}