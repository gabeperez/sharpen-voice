import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let appState = AppState()
    private var statusBarController: StatusBarPopoverController?
    private var pillController: MorphingPillController?
    private var onboardingController: OnboardingWindowController?
    private var settingsWindow: NSWindow?
    private var historyWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let pill = MorphingPillController(appState: appState)
        let onboarding = OnboardingWindowController(appState: appState)
        let statusBar = StatusBarPopoverController(appState: appState)

        statusBar.onOpenSettings = { [weak self] in
            self?.showSettingsWindow()
        }
        statusBar.onOpenHistory = { [weak self] in
            self?.showHistoryWindow()
        }

        appState.onUpdatePill = { [pill] visible, interactive in
            pill.update(visible: visible, interactive: interactive)
        }
        appState.onPhaseChanged = { [statusBar] phase in
            statusBar.updateIcon(for: phase)
        }
        appState.onShowOnboarding = { [onboarding] in
            onboarding.show()
        }

        self.pillController = pill
        self.onboardingController = onboarding
        self.statusBarController = statusBar

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.appState.updateFloatingDockVisibility()
            if !self.appState.settings.hasCompletedOnboarding {
                onboarding.show()
            }
        }
    }

    private func showSettingsWindow() {
        if let existing = settingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hosting = NSHostingView(rootView: SettingsView(appState: appState))
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "SharpenVoice Settings"
        win.isReleasedWhenClosed = false
        win.center()
        win.contentView = hosting
        self.settingsWindow = win
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func showHistoryWindow() {
        if let existing = historyWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hosting = NSHostingView(rootView: HistoryView(appState: appState))
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 480),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "SharpenVoice History"
        win.isReleasedWhenClosed = false
        win.center()
        win.contentView = hosting
        self.historyWindow = win
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main
struct SharpenVoiceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView(appState: appDelegate.appState)
        }
    }
}
