import AppKit
import SwiftUI

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Floating NSPanel that lets the user click-and-drag from ANYWHERE on the pill
/// (movement >= 4pt drags smoothly without triggering buttons; clicks < 4pt pass through normally).
private final class MorphingPillPanel: NSPanel {
    var allowsKeyFocus = false
    var onDragFinished: ((NSPoint) -> Void)?

    private var dragStartScreenPoint: NSPoint?
    private var dragStartWindowOrigin: NSPoint?
    private var didDrag = false
    private let dragThreshold: CGFloat = 4.0

    override var canBecomeKey: Bool { allowsKeyFocus }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        // In preview card mode, let normal TextEditor selection/clicks work without intercepting drags
        guard !allowsKeyFocus else {
            super.sendEvent(event)
            return
        }

        switch event.type {
        case .leftMouseDown:
            dragStartScreenPoint = NSEvent.mouseLocation
            dragStartWindowOrigin = frame.origin
            didDrag = false
            super.sendEvent(event)

        case .leftMouseDragged:
            guard let startPoint = dragStartScreenPoint, let startOrigin = dragStartWindowOrigin else {
                super.sendEvent(event)
                return
            }
            let current = NSEvent.mouseLocation
            let dx = current.x - startPoint.x
            let dy = current.y - startPoint.y

            if !didDrag && hypot(dx, dy) >= dragThreshold {
                didDrag = true
                // Cancel any pressed SwiftUI button state by sending a synthetic mouseExited/up off-bounds
                NSCursor.closedHand.push()
            }

            if didDrag {
                let newOrigin = NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy)
                setFrameOrigin(newOrigin)
                return
            }
            super.sendEvent(event)

        case .leftMouseUp:
            if didDrag {
                NSCursor.pop()
                didDrag = false
                dragStartScreenPoint = nil
                dragStartWindowOrigin = nil
                onDragFinished?(frame.origin)
                return
            }
            dragStartScreenPoint = nil
            dragStartWindowOrigin = nil
            super.sendEvent(event)

        default:
            super.sendEvent(event)
        }
    }
}

@MainActor
final class MorphingPillController: NSObject, NSWindowDelegate {
    private var panel: MorphingPillPanel?
    private let appState: AppState
    private let positionDefaultsKey = "sharpen.pillOrigin"

    init(appState: AppState) {
        self.appState = appState
        super.init()
    }

    func update(visible: Bool, interactive: Bool) {
        if !visible {
            panel?.orderOut(nil)
            return
        }

        let pill = ensurePanel()
        pill.allowsKeyFocus = interactive
        resizeKeepingBottomAnchor(pill, animated: pill.isVisible)
        pill.orderFrontRegardless()

        if interactive {
            pill.makeKey()
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func ensurePanel() -> MorphingPillPanel {
        if let existing = panel {
            return existing
        }

        let hosting = FirstMouseHostingView(rootView: MorphingPillView(appState: appState))
        hosting.sizingOptions = [.intrinsicContentSize]

        let pill = MorphingPillPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 42),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        pill.isFloatingPanel = true
        pill.level = .floating
        pill.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        pill.backgroundColor = .clear
        pill.isOpaque = false
        pill.hasShadow = false
        pill.isMovableByWindowBackground = true
        pill.delegate = self
        pill.onDragFinished = { [weak self] origin in
            guard let self else { return }
            UserDefaults.standard.set(NSStringFromPoint(origin), forKey: self.positionDefaultsKey)
        }
        pill.contentView = hosting

        restoreOrDefaultPosition(pill)
        self.panel = pill
        return pill
    }

    private func resizeKeepingBottomAnchor(_ pill: NSPanel, animated: Bool) {
        guard let hosting = pill.contentView else { return }
        hosting.layoutSubtreeIfNeeded()
        let fitting = hosting.fittingSize
        let targetWidth = max(180, ceil(fitting.width) + 32)
        let targetHeight = max(46, ceil(fitting.height) + 24)

        let oldFrame = pill.frame
        let newX = oldFrame.midX - targetWidth / 2
        let newY = oldFrame.minY

        let screenFrame = (pill.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let clampedX = min(max(screenFrame.minX + 12, newX), screenFrame.maxX - targetWidth - 12)
        let clampedY = min(max(screenFrame.minY + 12, newY), screenFrame.maxY - targetHeight - 12)
        let targetRect = NSRect(x: clampedX, y: clampedY, width: targetWidth, height: targetHeight)

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                pill.animator().setFrame(targetRect, display: true)
            }
        } else {
            pill.setFrame(targetRect, display: true, animate: false)
        }
    }

    private func restoreOrDefaultPosition(_ pill: NSPanel) {
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if let saved = UserDefaults.standard.string(forKey: positionDefaultsKey) {
            let point = NSPointFromString(saved)
            if screenFrame.insetBy(dx: -40, dy: -40).contains(point) {
                pill.setFrameOrigin(point)
                return
            }
        }
        let x = screenFrame.midX - pill.frame.width / 2
        let y = screenFrame.minY + 16
        pill.setFrameOrigin(NSPoint(x: x, y: y))
    }

    func windowDidMove(_ notification: Notification) {
        guard let pill = panel else { return }
        if case .preview = appState.phase { return }
        UserDefaults.standard.set(NSStringFromPoint(pill.frame.origin), forKey: positionDefaultsKey)
    }
}
