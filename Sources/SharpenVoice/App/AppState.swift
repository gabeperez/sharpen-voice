import AppKit
import Foundation
import Observation

enum HUDPhase: Equatable {
    case idle
    case recording(startedAt: Date)
    case processing(label: String)
    case doneToast
    case preview
    case error(String)
}

@MainActor
@Observable
final class AppState {
    var settings = AppSettings()
    let hotkeyManager = GlobalHotkeyManager()
    let audioRecorder = AudioRecorder()
    let audioPlayer = AudioPlayer()
    let textBridge = SystemTextBridge()
    let dictationWatcher = DictationWatcher()
    let geminiClient = GeminiClient()
    let historyStore = HistoryStore()

    var phase: HUDPhase = .idle {
        didSet {
            dictationWatcher.setPaused(phase != .idle)
            onPhaseChanged?(phase)
            syncPillPresentation()
        }
    }
    var waveformSamples: [Float] = Array(repeating: 0.14, count: 18)
    var activeMode: SharpenMode = .agentSharpen
    var activeModel: GeminiModelOption = .flash25
    var translateEnabled: Bool = false
    var targetLanguage: String = "English"
    var sourceAppName: String = ""
    var sourceWindowTitle: String = ""
    var inputSourceLabel: String = "Voice"

    var currentResult: SharpenResult?
    var editableOutput: String = ""
    var isStreamingOutput: Bool = false
    var lastLatencySeconds: Double?

    var showDiagnosis: Bool = false {
        didSet { syncPillPresentation() }
    }
    var showOriginal: Bool = false {
        didSet { syncPillPresentation() }
    }
    var isEditingOutput: Bool = false {
        didSet { syncPillPresentation() }
    }

    var isSpeakingTTS: Bool = false
    var statusBanner: String?
    var hasRecentDictationCue: Bool = false {
        didSet { syncPillPresentation() }
    }
    var history: [HistoryEntry] = []

    private var targetApp: NSRunningApplication?
    private var shouldReplaceEntireField: Bool = false
    private var savedClipboardBeforeCapture: String?
    private var lastRawText: String?
    private var lastAudioWAV: Data?
    private var lastUndoOriginalText: String?
    private var lastUndoTargetApp: NSRunningApplication?
    private var lastUndoReplaceField: Bool = false
    private var activeTask: Task<Void, Never>?
    private var cueResetTask: Task<Void, Never>?
    private var toastResetTask: Task<Void, Never>?

    var onUpdatePill: ((Bool, Bool) -> Void)?
    var onPhaseChanged: ((HUDPhase) -> Void)?
    var onShowOnboarding: (() -> Void)?

    var canUndoLastPaste: Bool {
        if let orig = lastUndoOriginalText, !orig.isEmpty { return true }
        return false
    }

    init() {
        self.activeMode = settings.defaultMode
        self.activeModel = settings.selectedModel
        self.translateEnabled = settings.translateEnabled
        self.targetLanguage = settings.targetLanguage

        audioRecorder.onLevelUpdate = { [weak self] level in
            Task { @MainActor [weak self] in
                guard let self else { return }
                var next = self.waveformSamples
                next.removeFirst()
                next.append(max(0.14, level))
                self.waveformSamples = next
            }
        }

        audioPlayer.onFinished = { [weak self] in
            self?.isSpeakingTTS = false
        }

        hotkeyManager.onVoiceHotkey = { [weak self] in
            self?.toggleVoiceRecording()
        }

        hotkeyManager.onSelectionHotkey = { [weak self] in
            self?.triggerSelectionSharpen()
        }

        dictationWatcher.onFreshDictationDetected = { [weak self] in
            self?.pulseDictationCue()
        }

        refreshHotkeys()
        refreshDictationWatcher()

        Task {
            self.history = await historyStore.load()
            await geminiClient.warmConnection()
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.geminiClient.warmConnection()
            }
        }
    }

    func refreshHotkeys() {
        hotkeyManager.register(voice: settings.voiceHotkey, selection: settings.selectionHotkey)
    }

    func refreshDictationWatcher() {
        if settings.watchDictationClipboard {
            dictationWatcher.start()
        } else {
            dictationWatcher.stop()
            hasRecentDictationCue = false
        }
    }

    func updateFloatingDockVisibility() {
        syncPillPresentation()
    }

    func clearDictationCue() {
        cueResetTask?.cancel()
        hasRecentDictationCue = false
    }

    func completeOnboarding() {
        settings.hasCompletedOnboarding = true
        syncPillPresentation()
    }

    func reopenOnboarding() {
        onShowOnboarding?()
    }

    func toggleVoiceRecording() {
        if case .recording = phase {
            stopRecordingAndSharpen()
            return
        }
        startVoiceRecording()
    }

    func startVoiceRecording() {
        activeTask?.cancel()
        toastResetTask?.cancel()
        audioPlayer.stop()
        isSpeakingTTS = false
        statusBanner = nil
        hasRecentDictationCue = false
        shouldReplaceEntireField = false
        showDiagnosis = false
        showOriginal = false
        isEditingOutput = false

        captureFrontmostApp()
        syncSessionDefaultsForTargetApp()
        inputSourceLabel = "Voice"
        lastRawText = nil
        lastAudioWAV = nil
        waveformSamples = Array(repeating: 0.14, count: 18)

        activeTask = Task {
            let granted = await audioRecorder.requestPermissionIfNeeded()
            guard granted else {
                phase = .error(AudioRecorderError.permissionDenied.localizedDescription)
                return
            }
            do {
                try audioRecorder.startRecording()
                playSubtleSound("Tink")
                phase = .recording(startedAt: Date())
            } catch {
                phase = .error(error.localizedDescription)
            }
        }
    }

    func stopRecordingAndSharpen() {
        guard case .recording = phase else { return }
        do {
            let wavData = try audioRecorder.stopRecording()
            waveformSamples = Array(repeating: 0.14, count: 18)
            lastAudioWAV = wavData
            lastRawText = nil
            runSharpenAudio(wavData: wavData, modelOverride: nil)
        } catch {
            phase = .error(error.localizedDescription)
        }
    }

    func triggerSelectionSharpen() {
        activeTask?.cancel()
        toastResetTask?.cancel()
        audioPlayer.stop()
        isSpeakingTTS = false
        statusBanner = nil
        hasRecentDictationCue = false
        showDiagnosis = false
        showOriginal = false
        isEditingOutput = false

        captureFrontmostApp()
        syncSessionDefaultsForTargetApp()

        let destinationApp = targetApp
        activeTask = Task {
            guard let captured = await textBridge.captureTextFromFocusedApp(targetApp: destinationApp) else {
                phase = .error("No text found in the active field. Dictate or type into a text box first, then click Sharpen or press \(settings.selectionHotkey.displayName).")
                return
            }

            inputSourceLabel = captured.source.rawValue
            shouldReplaceEntireField = captured.replaceEntireField
            savedClipboardBeforeCapture = captured.previousClipboardText
            lastRawText = captured.text
            lastAudioWAV = nil
            runSharpenText(text: captured.text, modelOverride: nil)
        }
    }

    func sharpenProvidedText(_ text: String, mode: SharpenMode? = nil, sourceLabel: String = "Sandbox") {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        activeTask?.cancel()
        toastResetTask?.cancel()
        audioPlayer.stop()
        isSpeakingTTS = false
        statusBanner = nil
        shouldReplaceEntireField = false
        showDiagnosis = false
        showOriginal = false
        isEditingOutput = false
        targetApp = nil
        sourceAppName = "SharpenVoice"
        sourceWindowTitle = "Sandbox"
        inputSourceLabel = sourceLabel
        activeMode = mode ?? settings.defaultMode
        activeModel = settings.selectedModel
        translateEnabled = settings.translateEnabled
        targetLanguage = settings.targetLanguage
        lastRawText = trimmed
        lastAudioWAV = nil

        runSharpenText(text: trimmed, modelOverride: nil)
    }

    func rerunCurrent(modelOverride: GeminiModelOption? = nil, refinement: RefinementDirective = .none) {
        if let rawText = currentResult?.rawTranscript ?? lastRawText, !rawText.isEmpty {
            runSharpenText(text: rawText, modelOverride: modelOverride, refinement: refinement)
        } else if let wav = lastAudioWAV {
            runSharpenAudio(wavData: wav, modelOverride: modelOverride, refinement: refinement)
        }
    }

    func refineShorter() {
        rerunCurrent(modelOverride: activeModel, refinement: .shorter)
    }

    func refineDeeper() {
        let deeperModel: GeminiModelOption = activeModel == .flashLite31 ? .flash25 : activeModel
        rerunCurrent(modelOverride: deeperModel, refinement: .deeper)
    }

    func toggleTranslateAndRerun() {
        translateEnabled.toggle()
        if case .preview = phase {
            rerunCurrent()
        }
    }

    func switchModeAndRerun(_ newMode: SharpenMode) {
        guard activeMode != newMode else { return }
        activeMode = newMode
        if case .preview = phase {
            rerunCurrent()
        }
    }

    func pasteOutput(includeDiagnosis: Bool) {
        let output: String
        if includeDiagnosis, let diag = currentResult?.diagnosis, !diag.isEmpty {
            output = "\(diag.formattedMarkdown())\n\n---\n\n\(editableOutput)"
        } else {
            output = editableOutput
        }

        let destinationApp = targetApp
        let replaceField = shouldReplaceEntireField
        lastUndoOriginalText = currentResult?.rawTranscript ?? lastRawText
        lastUndoTargetApp = destinationApp
        lastUndoReplaceField = replaceField

        dictationWatcher.markOwnClipboardWrite(output)
        savedClipboardBeforeCapture = nil
        playSubtleSound("Pop")
        showDoneToast()

        Task {
            await textBridge.pasteText(output, into: destinationApp, replaceEntireField: replaceField)
        }
    }

    func undoLastPaste() {
        guard let original = lastUndoOriginalText, !original.isEmpty else { return }
        let dest = lastUndoTargetApp
        let replaceField = lastUndoReplaceField
        lastUndoOriginalText = nil
        dictationWatcher.markOwnClipboardWrite(original)
        dismissHUD()

        Task {
            await textBridge.pasteText(original, into: dest, replaceEntireField: replaceField)
        }
    }

    func copyOutputToClipboard() {
        dictationWatcher.markOwnClipboardWrite(editableOutput)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(editableOutput, forType: .string)
        statusBanner = "Copied"
    }

    func toggleReadAloud() {
        if isSpeakingTTS {
            audioPlayer.stop()
            isSpeakingTTS = false
            return
        }

        let text = editableOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        isSpeakingTTS = true
        statusBanner = "Generating voice preview..."

        Task {
            do {
                let wav = try await geminiClient.synthesizeSpeech(
                    text: text,
                    voiceName: settings.ttsVoiceName,
                    apiKey: settings.effectiveAPIKey
                )
                statusBanner = nil
                try audioPlayer.play(wavData: wav)
            } catch {
                isSpeakingTTS = false
                statusBanner = error.localizedDescription
            }
        }
    }

    func dismissHUD() {
        activeTask?.cancel()
        toastResetTask?.cancel()
        audioRecorder.cancelRecording()
        audioPlayer.stop()
        if let saved = savedClipboardBeforeCapture {
            dictationWatcher.markOwnClipboardWrite(saved)
            textBridge.restoreClipboardIfNeeded(saved)
            savedClipboardBeforeCapture = nil
        }
        isSpeakingTTS = false
        isStreamingOutput = false
        waveformSamples = Array(repeating: 0.14, count: 18)
        statusBanner = nil
        phase = .idle
    }

    func loadFromHistory(_ entry: HistoryEntry) {
        activeMode = entry.mode
        activeModel = entry.model
        sourceAppName = entry.sourceApp
        inputSourceLabel = entry.inputSource
        currentResult = entry.result
        editableOutput = entry.result.sharpenedOutput
        lastRawText = entry.result.rawTranscript
        lastAudioWAV = nil
        lastLatencySeconds = nil
        isStreamingOutput = false
        isEditingOutput = false
        shouldReplaceEntireField = false
        phase = .preview
    }

    func clearHistory() {
        history = []
        Task {
            await historyStore.save([])
        }
    }

    private func syncPillPresentation() {
        let shouldShow: Bool
        let interactive: Bool

        switch phase {
        case .idle:
            shouldShow = settings.showFloatingDock || hasRecentDictationCue
            interactive = false
        case .recording, .processing, .doneToast:
            shouldShow = true
            interactive = false
        case .preview, .error:
            shouldShow = true
            interactive = true
        }

        DispatchQueue.main.async { [weak self] in
            self?.onUpdatePill?(shouldShow, interactive)
        }
    }

    private func showDoneToast() {
        phase = .doneToast
        toastResetTask?.cancel()
        toastResetTask = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            if case .doneToast = phase {
                phase = .idle
            }
        }
    }

    private func pulseDictationCue() {
        guard case .idle = phase else { return }
        hasRecentDictationCue = true
        cueResetTask?.cancel()
        cueResetTask = Task {
            try? await Task.sleep(for: .seconds(16))
            guard !Task.isCancelled else { return }
            hasRecentDictationCue = false
        }
    }

    private func playSubtleSound(_ name: String) {
        NSSound(named: NSSound.Name(name))?.play()
    }

    private func captureFrontmostApp() {
        let front = NSWorkspace.shared.frontmostApplication
        if let front, front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            targetApp = front
            sourceAppName = front.localizedName ?? ""
            sourceWindowTitle = textBridge.activeWindowTitle(for: front)
        }
    }

    private func syncSessionDefaultsForTargetApp() {
        activeMode = settings.resolvedMode(forAppName: sourceAppName)
        activeModel = settings.selectedModel
        translateEnabled = settings.translateEnabled
        targetLanguage = settings.targetLanguage
    }

    private func runSharpenAudio(
        wavData: Data,
        modelOverride: GeminiModelOption?,
        refinement: RefinementDirective = .none
    ) {
        let model = modelOverride ?? settings.selectedModel
        let wantsPreview = settings.deliveryMode == .previewHUD || targetApp == nil
        activeModel = model
        currentResult = nil
        editableOutput = ""
        lastLatencySeconds = nil
        isStreamingOutput = wantsPreview
        phase = .processing(label: "Sharpening voice...")

        let context = SharpenRequestContext(
            mode: activeMode,
            translateEnabled: translateEnabled,
            targetLanguage: targetLanguage,
            activeAppName: sourceAppName,
            activeWindowTitle: sourceWindowTitle,
            customVocabulary: settings.customVocabulary,
            isAudioInput: true,
            includeDiagnosis: wantsPreview,
            refinement: refinement
        )

        let apiKey = settings.effectiveAPIKey
        let thinking = settings.thinkingLevel
        let client = geminiClient

        activeTask = Task { [weak self] in
            do {
                let completion = try await client.sharpenAudioStreaming(
                    wavData: wavData,
                    apiKey: apiKey,
                    model: model,
                    thinkingLevel: thinking,
                    context: context,
                    onStageUpdate: { [weak self] stage in
                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            if case .processing = self.phase {
                                self.phase = .processing(label: stage)
                            }
                        }
                    }
                ) { [weak self] partial in
                    Task { @MainActor [weak self] in
                        guard let self, wantsPreview else { return }
                        self.editableOutput = partial
                        if self.phase != .preview {
                            self.phase = .preview
                        }
                    }
                }
                self?.handleSharpenSuccess(completion)
            } catch is CancellationError {
                return
            } catch {
                self?.isStreamingOutput = false
                self?.phase = .error(error.localizedDescription)
            }
        }
    }

    private func runSharpenText(
        text: String,
        modelOverride: GeminiModelOption?,
        refinement: RefinementDirective = .none
    ) {
        let model = modelOverride ?? settings.selectedModel
        let wantsPreview = settings.deliveryMode == .previewHUD || targetApp == nil
        activeModel = model
        currentResult = nil
        editableOutput = ""
        lastLatencySeconds = nil
        isStreamingOutput = wantsPreview
        phase = .processing(label: "Sharpening...")

        let context = SharpenRequestContext(
            mode: activeMode,
            translateEnabled: translateEnabled,
            targetLanguage: targetLanguage,
            activeAppName: sourceAppName,
            activeWindowTitle: sourceWindowTitle,
            customVocabulary: settings.customVocabulary,
            isAudioInput: false,
            includeDiagnosis: wantsPreview,
            refinement: refinement
        )

        let apiKey = settings.effectiveAPIKey
        let thinking = settings.thinkingLevel
        let client = geminiClient

        activeTask = Task { [weak self] in
            do {
                let completion = try await client.sharpenTextStreaming(
                    text,
                    apiKey: apiKey,
                    model: model,
                    thinkingLevel: thinking,
                    context: context,
                    onStageUpdate: { [weak self] stage in
                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            if case .processing = self.phase {
                                self.phase = .processing(label: stage)
                            }
                        }
                    }
                ) { [weak self] partial in
                    Task { @MainActor [weak self] in
                        guard let self, wantsPreview else { return }
                        self.editableOutput = partial
                        if self.phase != .preview {
                            self.phase = .preview
                        }
                    }
                }
                self?.handleSharpenSuccess(completion)
            } catch is CancellationError {
                return
            } catch {
                self?.isStreamingOutput = false
                self?.phase = .error(error.localizedDescription)
            }
        }
    }

    private func handleSharpenSuccess(_ completion: SharpenStreamCompletion) {
        isStreamingOutput = false
        activeModel = completion.usedModel
        lastLatencySeconds = completion.durationSeconds
        currentResult = completion.result
        editableOutput = completion.result.sharpenedOutput
        lastRawText = completion.result.rawTranscript

        let entry = HistoryEntry(
            sourceApp: sourceAppName.isEmpty ? "Unknown" : sourceAppName,
            inputSource: inputSourceLabel,
            mode: activeMode,
            model: completion.usedModel,
            result: completion.result
        )
        history.insert(entry, at: 0)
        if history.count > 50 {
            history = Array(history.prefix(50))
        }
        let snapshot = history
        Task {
            await historyStore.save(snapshot)
        }

        if settings.deliveryMode == .instantPaste, targetApp != nil {
            pasteOutput(includeDiagnosis: false)
        } else {
            playSubtleSound("Pop")
            if phase != .preview {
                phase = .preview
            } else {
                syncPillPresentation()
            }
        }
    }
}
