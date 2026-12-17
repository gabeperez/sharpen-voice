import AppKit
import SwiftUI

struct MenuBarView: View {
    @Bindable var appState: AppState
    let onDismissPopover: () -> Void
    let onOpenSettings: () -> Void
    let onOpenHistory: () -> Void
    @State private var copiedLatest = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerRow

            if appState.settings.effectiveAPIKey.isEmpty {
                setupBanner
            }

            actionTiles

            instantPasteRow

            if let latest = appState.history.first {
                latestRow(latest)
            }

            Divider()
                .opacity(0.6)

            footerRow
        }
        .padding(DesignTokens.Spacing.md)
        .frame(width: 296)
        .liquidGlassSurface(
            in: RoundedRectangle(cornerRadius: DesignTokens.Radius.outerPanel, style: .continuous),
            strokeOpacity: 0.16
        )
        .shadow(color: .black.opacity(0.24), radius: 22, y: 10)
        .padding(14)
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: 8) {
            Image(systemName: DesignTokens.Icon.app)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.accentColor)

            Text("SharpenVoice")
                .font(.system(size: 14, weight: .semibold))

            Circle()
                .fill(appState.settings.effectiveAPIKey.isEmpty ? Color.orange : Color.green)
                .frame(width: 6, height: 6)

            Spacer()

            Button("Settings", systemImage: "gearshape") {
                onOpenSettings()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .padding(5)
            .macOSHoverSurface(cornerRadius: 6)
            .help("Settings")
        }
    }

    private var setupBanner: some View {
        Button {
            onDismissPopover()
            appState.reopenOnboarding()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                Text("Add Gemini API Key to start")
                    .font(.caption.weight(.medium))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Two Core Actions

    private var actionTiles: some View {
        HStack(spacing: 8) {
            MagicActionTile(
                icon: isRecording ? "stop.fill" : "mic.fill",
                title: isRecording ? "Stop" : "Speak",
                shortcut: appState.settings.voiceHotkey.displayName,
                tint: isRecording ? .red : .accentColor,
                isActive: isRecording
            ) {
                onDismissPopover()
                appState.toggleVoiceRecording()
            }

            MagicActionTile(
                icon: DesignTokens.Icon.overlay,
                title: "Sharpen",
                shortcut: appState.settings.selectionHotkey.displayName,
                tint: .accentColor,
                isActive: appState.hasRecentDictationCue
            ) {
                onDismissPopover()
                appState.triggerSelectionSharpen()
            }
        }
    }

    // MARK: - Single Quiet Mode Toggle

    private var instantPasteRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Instant Paste")
                    .font(.callout)
                Text(isInstantPaste ? "Replaces text automatically" : "Shows quick preview first")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("Instant Paste", isOn: Binding(
                get: { isInstantPaste },
                set: { appState.settings.deliveryMode = $0 ? .instantPaste : .previewHUD }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
        )
    }

    // MARK: - Single Latest Item

    private func latestRow(_ entry: HistoryEntry) -> some View {
        HStack(spacing: 8) {
            Button {
                onDismissPopover()
                appState.loadFromHistory(entry)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.result.sharpenedOutput)
                        .font(.callout)
                        .lineLimit(1)
                        .foregroundStyle(.primary)
                    Text("Last · \(entry.timestamp, style: .relative)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(copiedLatest ? "Copied" : "Copy", systemImage: copiedLatest ? "checkmark" : "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.result.sharpenedOutput, forType: .string)
                copiedLatest = true
                Task {
                    try? await Task.sleep(for: .seconds(1.4))
                    copiedLatest = false
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(copiedLatest ? Color.green : Color.secondary)
            .padding(5)
            .macOSHoverSurface(cornerRadius: 6)
            .help("Copy last sharpened text")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous))
    }

    // MARK: - Quiet Footer

    private var footerRow: some View {
        HStack {
            Button("History") {
                onOpenHistory()
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .macOSHoverSurface(cornerRadius: 6)

            Button("Guide") {
                onDismissPopover()
                appState.reopenOnboarding()
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .macOSHoverSurface(cornerRadius: 6)

            Spacer()

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .macOSHoverSurface(cornerRadius: 6)
        }
    }

    private var isRecording: Bool {
        if case .recording = appState.phase { return true }
        return false
    }

    private var isInstantPaste: Bool {
        appState.settings.deliveryMode == .instantPaste
    }
}

private struct MagicActionTile: View {
    let icon: String
    let title: String
    let shortcut: String
    let tint: Color
    let isActive: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isActive ? .white : tint)
                    .frame(width: 28, height: 28)
                    .background(isActive ? tint : tint.opacity(0.15), in: Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(shortcut)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(tileBackground, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .strokeBorder(isActive ? tint.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private var tileBackground: Color {
        if isActive {
            return tint.opacity(isHovered ? 0.22 : 0.16)
        }
        return Color.primary.opacity(isHovered ? 0.09 : 0.05)
    }
}
