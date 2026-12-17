import AppKit
import SwiftUI

struct MorphingPillView: View {
    @Bindable var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHoveringPill = false
    @State private var pulseRecordingDot = false

    var body: some View {
        Group {
            switch appState.phase {
            case .idle:
                idlePill
            case let .recording(startedAt):
                recordingPill(startedAt: startedAt)
            case let .processing(label):
                processingPill(label: label)
            case .doneToast:
                doneToastPill
            case .preview:
                previewCard
            case let .error(message):
                errorPill(message: message)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.88), value: appState.phase)
        .onHover { hovering in
            isHoveringPill = hovering
        }
        .onExitCommand {
            appState.dismissHUD()
        }
    }

    // MARK: - 1. Quiet Ambient Pill

    private var idlePill: some View {
        HStack(spacing: 4) {
            Button {
                appState.toggleVoiceRecording()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "mic.fill")
                        .font(.caption.weight(.semibold))
                    Text("Speak")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .fixedSize()
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .macOSHoverSurface(cornerRadius: 999)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Speak & sharpen (\(appState.settings.voiceHotkey.displayName))")
            .accessibilityLabel("Speak and sharpen")

            Divider()
                .frame(height: 14)

            Button {
                appState.triggerSelectionSharpen()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: DesignTokens.Icon.overlay)
                        .font(.caption.weight(.semibold))
                    Text(appState.hasRecentDictationCue ? "Sharpen Dictation" : "Sharpen")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
                .foregroundStyle(appState.hasRecentDictationCue ? .white : .primary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    appState.hasRecentDictationCue ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.clear),
                    in: Capsule()
                )
                .macOSHoverSurface(cornerRadius: 999, isSelected: false)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Sharpen dictated or selected text (\(appState.settings.selectionHotkey.displayName))")
            .accessibilityLabel("Sharpen dictated text")

            if appState.hasRecentDictationCue {
                Button {
                    appState.clearDictationCue()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary.opacity(0.8))
                        .frame(width: 22, height: 22)
                        .macOSHoverSurface(cornerRadius: 999)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Dismiss")
                .accessibilityLabel("Dismiss suggestion")
            }
        }
        .fixedSize()
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .liquidGlassSurface(in: Capsule(), strokeOpacity: appState.hasRecentDictationCue ? 0.24 : 0.12)
        .opacity(isHoveringPill || appState.hasRecentDictationCue ? 1.0 : 0.88)
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }

    // MARK: - 2. Recording Capsule

    private func recordingPill(startedAt: Date) -> some View {
        HStack(spacing: 10) {
            ZStack {
                if !reduceMotion {
                    Circle()
                        .fill(Color.red.opacity(0.28))
                        .frame(width: 14, height: 14)
                        .scaleEffect(pulseRecordingDot ? 1.25 : 0.85)
                        .opacity(pulseRecordingDot ? 0.35 : 0.8)
                }
                Circle()
                    .fill(.red)
                    .frame(width: 8, height: 8)
            }
            .frame(width: 14, height: 14)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    pulseRecordingDot = true
                }
            }
            .onDisappear {
                pulseRecordingDot = false
            }

            FlowingWaveformBars(samples: appState.waveformSamples)
                .frame(width: 118, height: 22)

            TimelineView(.periodic(from: startedAt, by: 0.25)) { context in
                let elapsed = max(0, Int(context.date.timeIntervalSince(startedAt)))
                Text(String(format: "%d:%02d", elapsed / 60, elapsed % 60))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }

            Button {
                appState.stopRecordingAndSharpen()
            } label: {
                Text("Done")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 4)
                    .background(Color.accentColor, in: Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)

            Button {
                appState.dismissHUD()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(5)
                    .macOSHoverSurface(cornerRadius: 999)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Cancel recording")
        }
        .fixedSize()
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .liquidGlassSurface(in: Capsule(), strokeOpacity: 0.22)
        .overlay(
            Capsule()
                .strokeBorder(Color.red.opacity(0.38), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.22), radius: 14, y: 5)
    }

    // MARK: - 3. Processing Capsule

    private func processingPill(label: String) -> some View {
        HStack(spacing: 9) {
            ProgressView()
                .controlSize(.small)

            Text(label)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.numericText())

            Button {
                appState.dismissHUD()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(5)
                    .macOSHoverSurface(cornerRadius: 999)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Cancel sharpening")
        }
        .fixedSize()
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlassSurface(in: Capsule(), strokeOpacity: 0.14)
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
    }

    // MARK: - 4A. Instant-Paste Whisper Toast + Undo

    private var doneToastPill: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.callout)

            Text("Sharpened")
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .fixedSize()

            if appState.canUndoLastPaste {
                Divider()
                    .frame(height: 12)

                Button("Undo") {
                    appState.undoLastPaste()
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .macOSHoverSurface(cornerRadius: 6)
            }
        }
        .fixedSize()
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlassSurface(in: Capsule(), strokeOpacity: 0.2)
        .overlay(
            Capsule()
                .strokeBorder(Color.green.opacity(0.32), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
    }

    // MARK: - 4B. Calm, Effortless Preview Card

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: DesignTokens.Icon.app)
                    .foregroundStyle(Color.accentColor)
                    .font(.callout.weight(.semibold))

                if appState.isStreamingOutput {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Sharpening...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(headerSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button("Close", systemImage: "xmark") {
                    appState.dismissHUD()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(5)
                .macOSHoverSurface(cornerRadius: 6)
                .help("Dismiss (Esc)")
            }

            if appState.showOriginal, let raw = appState.currentResult?.rawTranscript, !raw.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Original")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(raw)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.75), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.control))
            }

            Group {
                if appState.isEditingOutput {
                    TextEditor(text: $appState.editableOutput)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 84, maxHeight: 200)
                } else {
                    ScrollView {
                        Text(appState.editableOutput)
                            .font(.body)
                            .lineSpacing(3)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                    .frame(minHeight: 48, maxHeight: 200)
                    .fixedSize(horizontal: false, vertical: true)
                    .onTapGesture(count: 2) {
                        appState.isEditingOutput = true
                    }
                }
            }
            .background(Color(nsColor: .textBackgroundColor).opacity(0.9), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .strokeBorder(appState.isEditingOutput ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.09), lineWidth: 1)
            )

            if appState.showDiagnosis, let diagnosis = appState.currentResult?.diagnosis, !diagnosis.isEmpty {
                DiagnosisGridView(diagnosis: diagnosis)
            }

            if let banner = appState.statusBanner {
                Text(banner)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                if let diagnosis = appState.currentResult?.diagnosis, !diagnosis.isEmpty {
                    Toggle("Why?", isOn: $appState.showDiagnosis)
                        .toggleStyle(.button)
                        .controlSize(.small)
                }

                moreMenu

                Spacer()

                if appState.isEditingOutput {
                    Button("Done Editing") {
                        appState.isEditingOutput = false
                    }
                    .controlSize(.small)
                }

                Button("Paste ↩") {
                    appState.pasteOutput(includeDiagnosis: false)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(appState.isStreamingOutput || appState.editableOutput.isEmpty)
                .keyboardShortcut(.return, modifiers: [])
            }
        }
        .padding(DesignTokens.Spacing.md)
        .frame(width: 504)
        .liquidGlassSurface(
            in: RoundedRectangle(cornerRadius: DesignTokens.Radius.outerPanel, style: .continuous),
            strokeOpacity: 0.16
        )
        .shadow(color: .black.opacity(0.24), radius: 22, y: 8)
    }

    private var headerSubtitle: String {
        var parts: [String] = []
        if !appState.sourceAppName.isEmpty { parts.append(appState.sourceAppName) }
        if let lang = appState.currentResult?.outputLanguage, !lang.isEmpty { parts.append(lang) }
        if let secs = appState.lastLatencySeconds { parts.append(String(format: "%.1fs", secs)) }
        return parts.joined(separator: " · ")
    }

    private var moreMenu: some View {
        Menu {
            Button("Shorter") { appState.refineShorter() }
            Button("Deeper") { appState.refineDeeper() }
            Button(appState.isEditingOutput ? "Finish Editing" : "Edit Inline") {
                appState.isEditingOutput.toggle()
            }
            .keyboardShortcut("e", modifiers: [.command])

            if let raw = appState.currentResult?.rawTranscript, !raw.isEmpty {
                Button(appState.showOriginal ? "Hide Original" : "Show Original") {
                    appState.showOriginal.toggle()
                }
            }

            Divider()

            Menu("Translate to...") {
                ForEach(AppSettings.commonTargetLanguages, id: \.self) { lang in
                    Button(lang) {
                        appState.targetLanguage = lang
                        appState.translateEnabled = true
                        appState.rerunCurrent()
                    }
                }
                if appState.translateEnabled {
                    Divider()
                    Button("Match Spoken Language") {
                        appState.translateEnabled = false
                        appState.rerunCurrent()
                    }
                }
            }

            Button(appState.isSpeakingTTS ? "Stop Reading" : "Read Aloud") {
                appState.toggleReadAloud()
            }

            Divider()

            Button("Copy") { appState.copyOutputToClipboard() }
                .keyboardShortcut("c", modifiers: [.command])

            if let diagnosis = appState.currentResult?.diagnosis, !diagnosis.isEmpty {
                Button("Paste with 4-Point Notes") {
                    appState.pasteOutput(includeDiagnosis: true)
                }
                .keyboardShortcut(.return, modifiers: [.command])
            }

            Menu("Re-run with Model") {
                ForEach(GeminiModelOption.allCases) { model in
                    Button("\(model.displayName) (\(model.badgeText))") {
                        appState.rerunCurrent(modelOverride: model)
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(4)
                .macOSHoverSurface(cornerRadius: 6)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(appState.isStreamingOutput)
        .help("More options (Shorter, Deeper, Translate, Read Aloud, Copy)")
    }

    // MARK: - Error Pill

    private func errorPill(message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)

            Text(message)
                .font(.caption)
                .lineLimit(2)
                .frame(maxWidth: 360, alignment: .leading)

            Button("Dismiss") {
                appState.dismissHUD()
            }
            .controlSize(.small)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlassSurface(in: RoundedRectangle(cornerRadius: 18, style: .continuous), strokeOpacity: 0.2)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.2), radius: 14, y: 5)
    }
}

struct DiagnosisGridView: View {
    let diagnosis: SharpenDiagnosis

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            diagnosisCell(icon: "scope", title: "Top Pro Move", value: diagnosis.expertMove)
            diagnosisCell(icon: "doc.text", title: "Rawest Material", value: diagnosis.rawestMaterial)
            diagnosisCell(icon: "wrench.and.screwdriver", title: "Methods & Tools", value: diagnosis.methodsAndTools)
            diagnosisCell(icon: "checkmark.seal", title: "External Proof", value: diagnosis.externalVerification)
        }
    }

    private func diagnosisCell(icon: String, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.8), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous))
    }
}

private struct FlowingWaveformBars: View {
    let samples: [Float]

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 3) {
                ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                    let clamped = min(1.0, max(0.14, Double(sample)))
                    Capsule()
                        .fill(Color.accentColor.opacity(0.45 + clamped * 0.55))
                        .frame(height: max(4, geo.size.height * clamped))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .animation(.linear(duration: 0.08), value: samples)
        }
    }
}
