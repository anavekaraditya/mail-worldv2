import SwiftUI
import SpriteKit

/// Hosts the office. Unlike SpriteView it acts on the first click when another app is in front.
struct OfficeCanvas: NSViewRepresentable {
    let scene: OfficeScene
    final class Canvas: SKView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var acceptsFirstResponder: Bool { true }
        override func mouseDown(with e: NSEvent) { window?.makeFirstResponder(self); super.mouseDown(with: e) }
    }
    func makeNSView(context: Context) -> Canvas {
        let v = Canvas(); v.preferredFramesPerSecond = 60; v.presentScene(scene); return v
    }
    func updateNSView(_ v: Canvas, context: Context) {}
}
