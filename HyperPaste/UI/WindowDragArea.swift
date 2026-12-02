import AppKit
import SwiftUI

/// A transparent surface that moves its window when dragged.
///
/// The history panel is borderless, so it has no title bar to grab.
/// `isMovableByWindowBackground` alone stopped working for the SwiftUI
/// hosting view on macOS 27; this view starts the window drag itself
/// instead of relying on the hosting view to forward the mouse-down.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window else {
                super.mouseDown(with: event)
                return
            }
            window.performDrag(with: event)
        }
    }
}
