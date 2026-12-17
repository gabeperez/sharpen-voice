import AVFoundation
import Combine
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var accessibilityGranted = SystemTextBridge.isAccessibilityTrusted
    @State private var micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var keyTestMessage: String?
    @State private var keyTestOK = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    private let permissionTimer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            voiceAndOverlayTab
                .tabItem {
                    Label("Voice & Overlay", systemImage: "waveform.badge.mic")
                }

            languagesTab
                .tabItem {
                    Label("Languages", systemImage: "globe")
                }

            permissionsTab
                .tabItem {
                    Label("Permissions", systemImage: "lock.shield")
                }

            advancedTab
                .tabItem {
                    Label("Advanced", systemImage: "slider.horizontal.3")
                }
        }
        .frame(width: 560, height: 420)
        .onReceive(permissionTimer) { _ in
            accessibilityGranted = SystemTextBridge.isAccessibilityTrusted
            micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        }
    }

    private var generalTab: some View {
        Form {
            Section("Google Gemini") {
                SecureField("API Key (optional if GEMINI_API_KEY env is set)", text: $appState.settings.apiKey)

                HStack {
                    if appState.settings.apiKey.isEmpty {
                        Text(appState.settings.hasEnvironmentAPIKey
                             ? "Using GEMINI_API_KEY from environment."
                             : "No API key detected yet.")
                            .font(.callout)
                            .foregroundStyle(appState.settings.hasEnvironmentAPIKey ? Color.secondary : Color.orange)
                    } else {
                        Text("Custom key saved locally.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button("Test ($0)") {
                        Task {
                            do {
                                try await appState.geminiClient.verifyAPIKey(appState.settings.effectiveAPIKey)
                                keyTestOK = true
                                keyTestMessage = "Connected"
                            } catch {
                                keyTestOK = false
                                keyTestMessage = error.localizedDescription
                            }
                        }
                    }
                    .controlSize(.small)
                }

                if let msg = keyTestMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(keyTestOK ? Color.green : Color.orange)
                }

                Picker("Default Model", selection: $appState.settings.selectedModel) {
                    ForEach(GeminiModelOption.allCases) { model in
                        Text("\(model.displayName) (\(model.badgeText))").tag(model)
                    }
                }

                Picker("Agent Thinking Depth", selection: $appState.settings.thinkingLevel) {
                    ForEach(ThinkingLevelOption.allCases) { level in
                        Text(level.displayName).tag(level)
                    }
                }
            }

            Section("Delivery") {
                Picker("After Sharpening", selection: $appState.settings.deliveryMode) {
                    ForEach(DeliveryMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Text(appState.settings.deliveryMode.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Launch SharpenVoice at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) {
                        do {
                            if launchAtLogin {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }

                Button("Open Setup Guide...") {
                    appState.reopenOnboarding()
                }
            }
        }
        .formStyle(.grouped)
    }

    private var voiceAndOverlayTab: some View {
        Form {
            Section("On-Screen Controls") {
                Toggle("Show floating Speak / Sharpen bar", isOn: $appState.settings.showFloatingDock)
                    .onChange(of: appState.settings.showFloatingDock) {
                        appState.updateFloatingDockVisibility()
                    }

                Toggle("Detect when VoiceOS or Aqua Voice finishes dictating", isOn: $appState.settings.watchDictationClipboard)
                    .onChange(of: appState.settings.watchDictationClipboard) {
                        appState.refreshDictationWatcher()
                    }
            }

            Section("Global Shortcuts") {
                Picker("Speak & Sharpen (Start / Stop)", selection: $appState.settings.voiceHotkey) {
                    ForEach(VoiceHotkeyPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .onChange(of: appState.settings.voiceHotkey) {
                    appState.refreshHotkeys()
                }

                Picker("Sharpen Dictated / Selected Text", selection: $appState.settings.selectionHotkey) {
                    ForEach(SelectionHotkeyPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .onChange(of: appState.settings.selectionHotkey) {
                    appState.refreshHotkeys()
                }
            }
        }
        .formStyle(.grouped)
    }

    private var advancedTab: some View {
        Form {
            Section("Automatic Style Detection") {
                Toggle("Auto-switch Prompt vs. Message style by active app", isOn: $appState.settings.autoDetectModeByApp)
                Text("Automatically uses deeper prompt sharpening in coding and AI tools, and clean message sharpening in chat, email, and notes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("Fallback Style", selection: $appState.settings.defaultMode) {
                    ForEach(SharpenMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var languagesTab: some View {
        Form {
            Section("Translation") {
                Toggle("Translate output (with sharpen skill intact)", isOn: $appState.settings.translateEnabled)

                Picker("Target Language", selection: $appState.settings.targetLanguage) {
                    ForEach(AppSettings.commonTargetLanguages, id: \.self) { lang in
                        Text(lang).tag(lang)
                    }
                }

                Picker("Read-Aloud Voice (Gemini TTS)", selection: $appState.settings.ttsVoiceName) {
                    ForEach(AppSettings.ttsVoices, id: \.self) { voice in
                        Text(voice).tag(voice)
                    }
                }
            }

            Section("Custom Vocabulary") {
                Text("Add names, brands, or domain jargon so transcription spells them accurately.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $appState.settings.customVocabulary)
                    .font(.body)
                    .frame(height: 90)
            }
        }
        .formStyle(.grouped)
    }

    private var permissionsTab: some View {
        Form {
            Section("macOS Privacy Permissions") {
                LabeledContent("Microphone") {
                    if micStatus == .authorized {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Allow Microphone") {
                            Task {
                                let ok = await appState.audioRecorder.requestPermissionIfNeeded()
                                if !ok {
                                    SystemTextBridge.openMicrophoneSettings()
                                }
                            }
                        }
                    }
                }

                LabeledContent("Accessibility") {
                    if accessibilityGranted {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Open System Settings") {
                            SystemTextBridge.requestAccessibilityPrompt()
                            SystemTextBridge.openAccessibilitySettings()
                        }
                    }
                }

                Text("Status updates automatically as soon as you toggle permission in System Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
