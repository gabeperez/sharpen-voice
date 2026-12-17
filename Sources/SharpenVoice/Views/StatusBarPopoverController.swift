import AppKit
import SwiftUI

private final class PopoverPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Native NSStatusItem + borderless Liquid Glass NSPanel so the menu bar popover renders
/// true 24pt continuous superellipse corners without MenuBarExtra's tight square system frame.
@MainActor
final class StatusBarPopoverController: NSObject {
    private let statusItem: NSStatusItem
    private let appState: AppState
    private var panel: PopoverPanel?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?

    var onOpenSettings: (() -> Void)?
    var onOpenHistory: (() -> Void)?

    init(appState: AppState) {
        self.appState = appState
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: DesignTokens.Icon.app, accessibilityDescription: "SharpenVoice")
            button.image?.isTemplate = true
            button.target = self
            button.action = #selector(togglePopover)
        }
    }

    func updateIcon(for phase: HUDPhase) {
        let symbolName: String
        switch phase {
        case .recording: symbolName = DesignTokens.Icon.recording
        case .processing: symbolName = DesignTokens.Icon.processing
        default: symbolName = DesignTokens.Icon.app
        }
        statusItem.button?.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "SharpenVoice")
        statusItem.button?.image?.isTemplate = true
    }

    @objc func togglePopover() {
        if let panel, panel.isVisible {
            close()
        } else {
            open()
        }
    }

    func open() {
        let popoverPanel = ensurePanel()
        positionBelowStatusButton(popoverPanel)
        popoverPanel.orderFrontRegardless()
        popoverPanel.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        installDismissMonitors()
    }

    func close() {
        panel?.orderOut(nil)
        removeDismissMonitors()
    }

    private func ensurePanel() -> PopoverPanel {
        if let existing = panel {
            return existing
        }

        let content = MenuBarView(
            appState: appState,
            onDismissPopover: { [weak self] in self?.close() },
            onOpenSettings: { [weak self] in
                self?.close()
                self?.onOpenSettings?()
            },
            onOpenHistory: { [weak self] in
                self?.close()
                self?.onOpenHistory?()
            }
        )

        let hosting = NSHostingView(rootView: content)
        hosting.sizingOptions = [.intrinsicContentSize]

        let popoverPanel = PopoverPanel(
            contentRect: NSRect(x: 0, y: 0, width: 316, height: 280),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        popoverPanel.isFloatingPanel = true
        popoverPanel.level = .statusBar
        popoverPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        popoverPanel.backgroundColor = .clear
        popoverPanel.isOpaque = false
        popoverPanel.hasShadow = false
        popoverPanel.contentView = hosting

        self.panel = popoverPanel
        return popoverPanel
    }

    private func positionBelowStatusButton(_ popoverPanel: NSPanel) {
        guard let hosting = popoverPanel.contentView else { return }
        hosting.layoutSubtreeIfNeeded()
        let fitting = hosting.fittingSize
        let width = max(316, ceil(fitting.width))
        let height = max(180, ceil(fitting.height))

        guard let button = statusItem.button, let buttonWindow = button.window else {
            popoverPanel.setContentSize(NSSize(width: width, height: height))
            popoverPanel.center()
            return
        }

        let buttonRectInScreen = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let idealX = buttonRectInScreen.midX - width / 2
        let clampedX = min(max(visibleFrame.minX + 8, idealX), visibleFrame.maxX - width - 8)
        let y = buttonRectInScreen.minY - height - 6

        popoverPanel.setFrame(NSRect(x: clampedX, y: max(visibleFrame.minY + 8, y), width: width, height: height), display: true)
    }

    private func installDismissMonitors() {
        removeDismissMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.close()
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.close()
                return nil
            }
            return event
        }
    }

    private func removeDismissMonitors() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
    }
}
