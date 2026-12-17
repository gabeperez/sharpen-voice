import AppKit
import ApplicationServices
import Foundation

/// Detects fresh dictation bursts from external tools (VoiceOS, Aqua Voice, Apple Dictation)
/// while keeping idle CPU usage minimal (pauses when active, skips non-text apps, throttles AX IPC).
@MainActor
final class DictationWatcher {
    private var timer: Timer?
    private var tickCount: Int = 0
    private var lastChangeCount: Int
    private var ignoredText: String?
    private var isPaused = false

    private var lastFocusedPID: pid_t = 0
    private var lastFocusedLength: Int = 0

    private static let nonTextBundlePrefixes = [
        "com.apple.finder",
        "com.apple.Preview",
        "com.apple.QuickTimePlayerX",
        "com.apple.Music",
        "com.apple.Photos",
        "com.spotify.client"
    ]

    var onFreshDictationDetected: (() -> Void)?

    init() {
        self.lastChangeCount = NSPasteboard.general.changeCount
    }

    func start() {
        guard timer == nil else { return }
        lastChangeCount = NSPasteboard.general.changeCount
        tickCount = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.poll()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
    }

    func markOwnClipboardWrite(_ text: String) {
        ignoredText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        lastChangeCount = NSPasteboard.general.changeCount
        lastFocusedLength = text.count
    }

    private func poll() {
        guard !isPaused else { return }
        tickCount &+= 1

        if checkPasteboardBurst() {
            onFreshDictationDetected?()
            return
        }

        // Run Accessibility IPC every second tick (~1.3s) to keep idle CPU near zero.
        if tickCount.isMultiple(of: 2), checkFocusedFieldBurst() {
            onFreshDictationDetected?()
        }
    }

    private func checkPasteboardBurst() -> Bool {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return false }
        lastChangeCount = pasteboard.changeCount

        guard let text = pasteboard.string(forType: .string) else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed == ignoredText {
            ignoredText = nil
            return false
        }

        let wordCount = trimmed.split(whereSeparator: \.isWhitespace).count
        guard wordCount >= 3, trimmed.count <= 4_000 else { return false }
        guard !trimmed.hasPrefix("http://"), !trimmed.hasPrefix("https://") else { return false }
        return true
    }

    private func checkFocusedFieldBurst() -> Bool {
        guard AXIsProcessTrusted() else { return false }
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return false
        }

        if let bundleID = front.bundleIdentifier,
           Self.nonTextBundlePrefixes.contains(where: { bundleID.hasPrefix($0) }) {
            return false
        }

        let pid = front.processIdentifier
        let systemWide = AXUIElementCreateSystemWide()
        var focusedObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedObj) == .success,
              let focusedObj else {
            return false
        }

        let element = focusedObj as! AXUIElement
        var valueObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &valueObj) == .success,
              let text = valueObj as? String else {
            return false
        }

        let currentLen = text.count
        defer {
            lastFocusedPID = pid
            lastFocusedLength = currentLen
        }

        guard pid == lastFocusedPID else { return false }
        let delta = currentLen - lastFocusedLength
        return delta >= 20 && delta <= 2_500
    }
}
