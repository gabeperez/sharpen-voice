import AppKit
import ApplicationServices
import Foundation

enum CapturedTextSource: String, Sendable {
    case selection = "Selection"
    case activeField = "Dictated Field"
    case clipboard = "Clipboard"
}

struct CapturedSelection: Sendable {
    let text: String
    let source: CapturedTextSource
    let replaceEntireField: Bool
    let previousClipboardText: String?
}

@MainActor
final class SystemTextBridge {
    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPrompt() {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    func activeWindowTitle(for app: NSRunningApplication?) -> String {
        guard AXIsProcessTrusted(), let pid = app?.processIdentifier else { return "" }
        let appElement = AXUIElementCreateApplication(pid)
        var focusedWindowObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindowObj) == .success,
              let focusedWindowObj else {
            return ""
        }
        let windowElement = focusedWindowObj as! AXUIElement
        var titleObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(windowElement, kAXTitleAttribute as CFString, &titleObj) == .success,
              let title = titleObj as? String else {
            return ""
        }
        return String(title.prefix(100))
    }

    func captureTextFromFocusedApp(targetApp: NSRunningApplication?) async -> CapturedSelection? {
        // Only activate if another app is not already frontmost (nonactivating pill never steals focus)
        if let targetApp,
           let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != targetApp.processIdentifier,
           targetApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            targetApp.activate()
            try? await Task.sleep(for: .milliseconds(40))
        }

        let pasteboard = NSPasteboard.general
        let previousText = pasteboard.string(forType: .string)

        // 1. Instant 0ms Accessibility read of selected text
        if let axSelected = readAXAttribute(kAXSelectedTextAttribute as CFString),
           !axSelected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CapturedSelection(text: axSelected, source: .selection, replaceEntireField: false, previousClipboardText: previousText)
        }

        // 2. Instant 0ms Accessibility read of whole focused text field (native apps)
        if let fieldValue = readAXAttribute(kAXValueAttribute as CFString),
           !fieldValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           fieldValue.count <= 8_000 {
            return CapturedSelection(text: fieldValue, source: .activeField, replaceEntireField: true, previousClipboardText: previousText)
        }

        // 3. Fast polled Cmd+C for Electron / browsers / terminals (returns in ~15-30ms when selection exists)
        if AXIsProcessTrusted() {
            let beforeCopy = pasteboard.changeCount
            synthesizeCommandKey(virtualKey: 0x08) // Cmd+C
            if await waitForPasteboardChange(from: beforeCopy, maxWaitMs: 55),
               let copied = pasteboard.string(forType: .string),
               !copied.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return CapturedSelection(text: copied, source: .selection, replaceEntireField: false, previousClipboardText: previousText)
            }

            // 4. No selection: Cmd+A then Cmd+C to grab the active input box
            let beforeSelectAll = pasteboard.changeCount
            synthesizeCommandKey(virtualKey: 0x00) // Cmd+A
            try? await Task.sleep(for: .milliseconds(25))
            synthesizeCommandKey(virtualKey: 0x08) // Cmd+C
            if await waitForPasteboardChange(from: beforeSelectAll, maxWaitMs: 85),
               let fieldText = pasteboard.string(forType: .string),
               !fieldText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return CapturedSelection(text: fieldText, source: .activeField, replaceEntireField: true, previousClipboardText: previousText)
            }
        }

        // 5. Fallback to clipboard
        if let fallback = previousText, !fallback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CapturedSelection(text: fallback, source: .clipboard, replaceEntireField: false, previousClipboardText: nil)
        }

        return nil
    }

    func restoreClipboardIfNeeded(_ text: String?) {
        guard let text else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    func pasteText(_ text: String, into targetApp: NSRunningApplication?, replaceEntireField: Bool) async {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        if let targetApp,
           let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != targetApp.processIdentifier,
           targetApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            targetApp.activate()
            try? await Task.sleep(for: .milliseconds(55))
        }

        if AXIsProcessTrusted() {
            if replaceEntireField {
                synthesizeCommandKey(virtualKey: 0x00) // Cmd+A
                try? await Task.sleep(for: .milliseconds(35))
            }
            synthesizeCommandKey(virtualKey: 0x09) // Cmd+V
        }
    }

    private func waitForPasteboardChange(from initialCount: Int, maxWaitMs: Int) async -> Bool {
        let pasteboard = NSPasteboard.general
        let stepMs = 15
        var elapsed = 0
        while elapsed < maxWaitMs {
            try? await Task.sleep(for: .milliseconds(stepMs))
            elapsed += stepMs
            if pasteboard.changeCount != initialCount {
                return true
            }
        }
        return false
    }

    private func readAXAttribute(_ attribute: CFString) -> String? {
        guard AXIsProcessTrusted() else { return nil }

        let systemWide = AXUIElementCreateSystemWide()
        var focusedObject: CFTypeRef?
        let focusStatus = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedObject
        )
        guard focusStatus == .success, let focusedObject else { return nil }

        let focusedElement = focusedObject as! AXUIElement
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(focusedElement, attribute, &value)
        guard status == .success, let text = value as? String else { return nil }
        return text
    }

    private func synthesizeCommandKey(virtualKey: CGKeyCode) {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: false)
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
}
