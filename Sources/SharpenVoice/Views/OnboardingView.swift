import AppKit
import AVFoundation
import Combine
import ServiceManagement
import SwiftUI

private enum OnboardingStep: Int, CaseIterable, Identifiable {
    case welcome = 0
    case permissions = 1
    case apiKey = 2
    case tryIt = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .welcome: "Welcome"
        case .permissions: "Permissions"
        case .apiKey: "Connect Gemini"
        case .tryIt: "Style & Try It"
        }
    }

    var systemImage: String {
        switch self {
        case .welcome: "waveform.badge.mic"
        case .permissions: "lock.shield"
        case .apiKey: "key"
        case .tryIt: "checkmark.circle"
        }
    }
}

struct OnboardingView: View {
    @Bindable var appState: AppState
    let onFinish: () -> Void

    @State private var step: OnboardingStep = .welcome
    @State private var micAuthorized = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @State private var accessibilityGranted = SystemTextBridge.isAccessibilityTrusted
    @State private var keyCheckState: KeyCheckState = .idle
    @State private var sandboxText = ""
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    private enum KeyCheckState: Equatable {
        case idle
        case checking
        case valid
        case failed(String)
    }

    private let permissionTimer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(spacing: 0) {
                ScrollView {
                    stepContent
                        .padding(28)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider()
                footerBar
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 720, height: 540)
        .onReceive(permissionTimer) { _ in
            micAuthorized = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
            accessibilityGranted = SystemTextBridge.isAccessibilityTrusted
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: DesignTokens.Icon.app)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text("SharpenVoice")
                    .font(.title3.bold())
                Text("Setup Guide")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(OnboardingStep.allCases) { item in
                    Button {
                        step = item
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: stepStatusIcon(for: item))
                                .font(.callout)
                                .foregroundStyle(stepStatusColor(for: item))
                                .frame(width: 18)

                            Text(item.title)
                                .font(.callout.weight(step == item ? .semibold : .regular))
                                .foregroundStyle(step == item ? .primary : .secondary)

                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            step == item ? Color.accentColor.opacity(0.12) : Color.clear,
                            in: RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 4) {
                Text("Works everywhere")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("Standalone mic or right on top of VoiceOS and Aqua Voice.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(20)
        .frame(width: 210)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .welcome:
            welcomeStep
        case .permissions:
            permissionsStep
        case .apiKey:
            apiKeyStep
        case .tryIt:
            tryItStep
        }
    }

    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Speak rough. Send sharp.")
                    .font(.largeTitle.bold())
                Text("Ramble your ideas in any language. SharpenVoice turns messy voice notes into deep, clear prompts or ready-to-send messages.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Raw Voice Ramble", systemImage: "mic")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text("\"uh hey can you make my landing page faster it feels kinda slow on phones and maybe check the images\"")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))

                    Image(systemName: "arrow.right")
                        .foregroundStyle(.tertiary)
                        .padding(.top, 26)

                    VStack(alignment: .leading, spacing: 6) {
                        Label("Sharpened Prompt", systemImage: DesignTokens.Icon.agentMode)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        Text("Profile the mobile landing page with Lighthouse and Chrome DevTools Coverage on throttled 4G. Identify the exact LCP bottleneck, prototype WebP/AVIF + preload fixes, and report before/after LCP.")
                            .font(.callout)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignTokens.Radius.card)
                            .strokeBorder(Color.accentColor.opacity(0.25), lineWidth: 1)
                    )
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Two ways to use it")
                    .font(.headline)

                workflowRow(
                    icon: "mic.fill",
                    title: "Speak directly with SharpenVoice",
                    detail: "Press \(appState.settings.voiceHotkey.displayName) or click Speak on the floating bar. Works across 90+ languages and mixed-language speech."
                )

                workflowRow(
                    icon: DesignTokens.Icon.overlay,
                    title: "Use on top of VoiceOS or Aqua Voice",
                    detail: "Dictate into any app like you normally do. Then click Sharpen Text on the floating bar (or press \(appState.settings.selectionHotkey.displayName)) to rewrite what you just dictated."
                )
            }
        }
    }

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Allow two macOS permissions")
                    .font(.title2.bold())
                Text("macOS keeps your mic and apps private by default. Once you turn these on, status updates here automatically.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            permissionCard(
                icon: "mic.fill",
                title: "Microphone Access",
                description: "Lets you speak directly into SharpenVoice when using standalone voice mode.",
                granted: micAuthorized,
                actionTitle: "Allow Microphone"
            ) {
                Task {
                    let granted = await appState.audioRecorder.requestPermissionIfNeeded()
                    micAuthorized = granted
                    if !granted {
                        SystemTextBridge.openMicrophoneSettings()
                    }
                }
            }

            permissionCard(
                icon: "hand.raised.fill",
                title: "Accessibility Access",
                description: "Lets SharpenVoice read what you just dictated in VoiceOS, Aqua Voice, Slack, or browsers and paste the sharpened version back.",
                granted: accessibilityGranted,
                actionTitle: "Open Settings"
            ) {
                SystemTextBridge.requestAccessibilityPrompt()
                SystemTextBridge.openAccessibilitySettings()
            }

            if !accessibilityGranted {
                Text("In System Settings > Privacy & Security > Accessibility, toggle SharpenVoice on. If it is not listed, click '+' and select SharpenVoice.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var apiKeyStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Connect Google Gemini")
                    .font(.title2.bold())
                Text("SharpenVoice uses Gemini 4 Hydrogen by default, which is fast and available on Google's free API tier.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            if appState.settings.hasEnvironmentAPIKey && appState.settings.apiKey.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Gemini API key detected from your Mac")
                            .font(.headline)
                        Text("You are ready to go, or you can paste a dedicated free-tier key below so it stays saved across restarts.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Gemini API Key")
                        .font(.headline)
                    Spacer()
                    Link("Get a Free Key at Google AI Studio", destination: URL(string: "https://aistudio.google.com/apikey")!)
                        .font(.callout)
                }

                SecureField("Paste your AIza... key here", text: $appState.settings.apiKey)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 12) {
                    Button("Test Connection ($0)") {
                        testAPIKey()
                    }
                    .disabled(appState.settings.effectiveAPIKey.isEmpty || keyCheckState == .checking)

                    switch keyCheckState {
                    case .idle:
                        EmptyView()
                    case .checking:
                        ProgressView()
                            .controlSize(.small)
                    case .valid:
                        Label("Connected to Gemini", systemImage: "checkmark.circle.fill")
                            .font(.callout)
                            .foregroundStyle(.green)
                    case let .failed(msg):
                        Label(msg, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .lineLimit(2)
                    }
                }
            }
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
        }
    }

    private var tryItStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Pick your flow and try it live")
                    .font(.title2.bold())
                Text("You can change any of these anytime from the menu bar or Settings.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                deliveryChoiceCard(
                    mode: .previewHUD,
                    title: "Review Before Pasting",
                    detail: "Shows a quick floating preview where you can edit, translate, or inspect the 4-point reasoning."
                )
                deliveryChoiceCard(
                    mode: .instantPaste,
                    title: "Instant Auto-Paste",
                    detail: "Skips the preview and replaces your dictation immediately in place."
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Show floating Speak / Sharpen bar on screen", isOn: $appState.settings.showFloatingDock)
                    .onChange(of: appState.settings.showFloatingDock) {
                        appState.updateFloatingDockVisibility()
                    }

                Toggle("Detect when VoiceOS or Aqua Voice finishes dictating", isOn: $appState.settings.watchDictationClipboard)
                    .onChange(of: appState.settings.watchDictationClipboard) {
                        appState.refreshDictationWatcher()
                    }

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
            }
            .padding(12)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Live Sandbox")
                        .font(.headline)
                    Spacer()
                    Button("Insert Sample Ramble") {
                        sandboxText = "uh hey so I want to build an onboarding flow for my mac app that feels super clean like apple made it and works for non technical people who just dictate with voiceos"
                    }
                    .controlSize(.small)
                }

                TextField("Dictate here with VoiceOS, type a rough idea, or insert a sample...", text: $sandboxText, axis: .vertical)
                    .lineLimit(2...3)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("Speak Now", systemImage: "mic.fill") {
                        appState.startVoiceRecording()
                    }
                    .controlSize(.small)

                    Button("Sharpen Sandbox Text", systemImage: DesignTokens.Icon.agentMode) {
                        appState.sharpenProvidedText(sandboxText, mode: .agentSharpen, sourceLabel: "Sandbox")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(sandboxText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(14)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
        }
    }

    private var footerBar: some View {
        HStack {
            if step != .welcome {
                Button("Back") {
                    if let prev = OnboardingStep(rawValue: step.rawValue - 1) {
                        step = prev
                    }
                }
            }

            Spacer()

            Text("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            if step == .tryIt {
                Button("Finish Setup") {
                    appState.completeOnboarding()
                    onFinish()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            } else {
                Button("Continue") {
                    if let next = OnboardingStep(rawValue: step.rawValue + 1) {
                        step = next
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func workflowRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(Color.accentColor)
                .frame(width: 24, height: 24)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func permissionCard(
        icon: String,
        title: String,
        description: String,
        granted: Bool,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(granted ? Color.green : Color.accentColor)
                .frame(width: 36, height: 36)
                .background((granted ? Color.green : Color.accentColor).opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.green)
            } else {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                    .fixedSize()
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
    }

    private func deliveryChoiceCard(mode: DeliveryMode, title: String, detail: String) -> some View {
        let selected = appState.settings.deliveryMode == mode
        return Button {
            appState.settings.deliveryMode = mode
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(title)
                        .font(.callout.weight(.semibold))
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                selected ? Color.accentColor.opacity(0.08) : Color(nsColor: .controlBackgroundColor),
                in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card)
                    .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func stepStatusIcon(for item: OnboardingStep) -> String {
        switch item {
        case .permissions where micAuthorized && accessibilityGranted:
            return "checkmark.circle.fill"
        case .apiKey where !appState.settings.effectiveAPIKey.isEmpty:
            return "checkmark.circle.fill"
        default:
            return item.systemImage
        }
    }

    private func stepStatusColor(for item: OnboardingStep) -> Color {
        switch item {
        case .permissions where micAuthorized && accessibilityGranted:
            return .green
        case .apiKey where !appState.settings.effectiveAPIKey.isEmpty:
            return .green
        default:
            return step == item ? .accentColor : .secondary
        }
    }

    private func testAPIKey() {
        keyCheckState = .checking
        let key = appState.settings.effectiveAPIKey
        Task {
            do {
                try await appState.geminiClient.verifyAPIKey(key)
                keyCheckState = .valid
            } catch {
                keyCheckState = .failed(error.localizedDescription)
            }
        }
    }
}

@MainActor
final class OnboardingWindowController {
    private var window: NSWindow?
    private let appState: AppState

    init(appState: AppState) {
        self.appState = appState
    }

    func show() {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = OnboardingView(appState: appState) { [weak self] in
            self?.close()
        }
        let hosting = NSHostingView(rootView: view)

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 540),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "Welcome to SharpenVoice"
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.center()
        win.contentView = hosting

        self.window = win
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.close()
    }
}
