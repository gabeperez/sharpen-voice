import Foundation
import Observation

@MainActor
@Observable
final class AppSettings {
    private let defaults = UserDefaults.standard

    var apiKey: String {
        didSet { KeychainStore.saveAPIKey(apiKey) }
    }

    var selectedModel: GeminiModelOption {
        didSet { defaults.set(selectedModel.rawValue, forKey: Keys.selectedModel) }
    }

    var thinkingLevel: ThinkingLevelOption {
        didSet { defaults.set(thinkingLevel.rawValue, forKey: Keys.thinkingLevel) }
    }

    var defaultMode: SharpenMode {
        didSet { defaults.set(defaultMode.rawValue, forKey: Keys.defaultMode) }
    }

    var deliveryMode: DeliveryMode {
        didSet { defaults.set(deliveryMode.rawValue, forKey: Keys.deliveryMode) }
    }

    var translateEnabled: Bool {
        didSet { defaults.set(translateEnabled, forKey: Keys.translateEnabled) }
    }

    var targetLanguage: String {
        didSet { defaults.set(targetLanguage, forKey: Keys.targetLanguage) }
    }

    var customVocabulary: String {
        didSet { defaults.set(customVocabulary, forKey: Keys.customVocabulary) }
    }

    var autoDetectModeByApp: Bool {
        didSet { defaults.set(autoDetectModeByApp, forKey: Keys.autoDetectModeByApp) }
    }

    var voiceHotkey: VoiceHotkeyPreset {
        didSet { defaults.set(voiceHotkey.rawValue, forKey: Keys.voiceHotkey) }
    }

    var selectionHotkey: SelectionHotkeyPreset {
        didSet { defaults.set(selectionHotkey.rawValue, forKey: Keys.selectionHotkey) }
    }

    var ttsVoiceName: String {
        didSet { defaults.set(ttsVoiceName, forKey: Keys.ttsVoiceName) }
    }

    var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    var showFloatingDock: Bool {
        didSet { defaults.set(showFloatingDock, forKey: Keys.showFloatingDock) }
    }

    var watchDictationClipboard: Bool {
        didSet { defaults.set(watchDictationClipboard, forKey: Keys.watchDictationClipboard) }
    }

    static let commonTargetLanguages = [
        "English",
        "Japanese",
        "Spanish",
        "Tagalog",
        "Korean",
        "Mandarin Chinese",
        "French",
        "German",
        "Portuguese"
    ]

    static let ttsVoices = ["Kore", "Zephyr", "Puck", "Fenrir", "Aoede"]

    var effectiveAPIKey: String {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return ProcessInfo.processInfo.environment["GEMINI_API_KEY"] ?? ""
    }

    var hasEnvironmentAPIKey: Bool {
        let envKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"] ?? ""
        return !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init() {
        let keychainKey = KeychainStore.loadAPIKey() ?? ""
        let legacyKey = defaults.string(forKey: Keys.apiKey) ?? ""
        if !keychainKey.isEmpty {
            self.apiKey = keychainKey
        } else if !legacyKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let migrated = legacyKey.trimmingCharacters(in: .whitespacesAndNewlines)
            self.apiKey = migrated
            KeychainStore.saveAPIKey(migrated)
            defaults.removeObject(forKey: Keys.apiKey)
        } else if let envKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"] {
            let trimmedEnv = envKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedEnv.isEmpty {
                self.apiKey = trimmedEnv
                KeychainStore.saveAPIKey(trimmedEnv)
            } else {
                self.apiKey = ""
            }
        } else {
            self.apiKey = ""
        }
        self.selectedModel = GeminiModelOption(rawValue: defaults.string(forKey: Keys.selectedModel) ?? "") ?? .flash25
        self.thinkingLevel = ThinkingLevelOption(rawValue: defaults.string(forKey: Keys.thinkingLevel) ?? "") ?? .low
        self.defaultMode = SharpenMode(rawValue: defaults.string(forKey: Keys.defaultMode) ?? "") ?? .agentSharpen
        self.deliveryMode = DeliveryMode(rawValue: defaults.string(forKey: Keys.deliveryMode) ?? "") ?? .previewHUD
        self.translateEnabled = defaults.bool(forKey: Keys.translateEnabled)
        self.targetLanguage = defaults.string(forKey: Keys.targetLanguage) ?? "English"
        self.customVocabulary = defaults.string(forKey: Keys.customVocabulary) ?? ""
        self.autoDetectModeByApp = defaults.object(forKey: Keys.autoDetectModeByApp) as? Bool ?? true
        self.voiceHotkey = VoiceHotkeyPreset(rawValue: defaults.string(forKey: Keys.voiceHotkey) ?? "") ?? .optionShiftSpace
        self.selectionHotkey = SelectionHotkeyPreset(rawValue: defaults.string(forKey: Keys.selectionHotkey) ?? "") ?? .optionShiftS
        self.ttsVoiceName = defaults.string(forKey: Keys.ttsVoiceName) ?? "Kore"
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)
        self.showFloatingDock = defaults.object(forKey: Keys.showFloatingDock) as? Bool ?? true
        self.watchDictationClipboard = defaults.object(forKey: Keys.watchDictationClipboard) as? Bool ?? true
    }

    func resolvedMode(forAppName appName: String) -> SharpenMode {
        guard autoDetectModeByApp else { return defaultMode }
        let lower = appName.lowercased()
        let proseApps = ["slack", "mail", "superhuman", "messages", "discord", "whatsapp", "telegram", "beeper", "notion", "notes", "bear", "obsidian", "linear", "calendar"]
        if proseApps.contains(where: { lower.contains($0) }) {
            return .proseSharpen
        }
        let agentApps = ["cursor", "code", "terminal", "iterm", "warp", "ghostty", "xcode", "claude", "codex", "antigravity", "zed", "windsurf"]
        if agentApps.contains(where: { lower.contains($0) }) {
            return .agentSharpen
        }
        return defaultMode
    }

    private enum Keys {
        static let apiKey = "sharpen.apiKey"
        static let selectedModel = "sharpen.selectedModel"
        static let thinkingLevel = "sharpen.thinkingLevel"
        static let defaultMode = "sharpen.defaultMode"
        static let deliveryMode = "sharpen.deliveryMode"
        static let translateEnabled = "sharpen.translateEnabled"
        static let targetLanguage = "sharpen.targetLanguage"
        static let customVocabulary = "sharpen.customVocabulary"
        static let autoDetectModeByApp = "sharpen.autoDetectModeByApp"
        static let voiceHotkey = "sharpen.voiceHotkey"
        static let selectionHotkey = "sharpen.selectionHotkey"
        static let ttsVoiceName = "sharpen.ttsVoiceName"
        static let hasCompletedOnboarding = "sharpen.hasCompletedOnboarding"
        static let showFloatingDock = "sharpen.showFloatingDock"
        static let watchDictationClipboard = "sharpen.watchDictationClipboard"
    }
}
