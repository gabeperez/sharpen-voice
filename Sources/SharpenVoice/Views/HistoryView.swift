import AppKit
import SwiftUI

struct HistoryView: View {
    @Bindable var appState: AppState
    @State private var searchText = ""
    @State private var selectedEntryID: UUID?
    @State private var copiedID: UUID?
    @State private var showClearConfirm = false

    private var filteredHistory: [HistoryEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return appState.history }
        return appState.history.filter { entry in
            entry.result.sharpenedOutput.localizedCaseInsensitiveContains(query) ||
            entry.result.rawTranscript.localizedCaseInsensitiveContains(query) ||
            entry.sourceApp.localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedEntry: HistoryEntry? {
        if let id = selectedEntryID, let match = filteredHistory.first(where: { $0.id == id }) {
            return match
        }
        return filteredHistory.first
    }

    var body: some View {
        Group {
            if appState.history.isEmpty {
                ContentUnavailableView(
                    "No Sharpened History Yet",
                    systemImage: DesignTokens.Icon.app,
                    description: Text("Use \(appState.settings.voiceHotkey.displayName) to speak or \(appState.settings.selectionHotkey.displayName) to sharpen dictated text.")
                )
            } else {
                NavigationSplitView {
                    Group {
                        if filteredHistory.isEmpty {
                            ContentUnavailableView.search
                        } else {
                            List(filteredHistory, selection: $selectedEntryID) { entry in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.result.sharpenedOutput)
                                        .font(.callout)
                                        .lineLimit(2)
                                    HStack(spacing: 6) {
                                        Text(entry.sourceApp)
                                        Text("·")
                                        Text(entry.result.outputLanguage)
                                        Spacer()
                                        Text(entry.timestamp, style: .relative)
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 3)
                                .tag(entry.id)
                            }
                            .listStyle(.sidebar)
                        }
                    }
                    .navigationSplitViewColumnWidth(min: 230, ideal: 260, max: 320)
                } detail: {
                    if let entry = selectedEntry {
                        detailPane(for: entry)
                    } else {
                        ContentUnavailableView(
                            "Select an Entry",
                            systemImage: "doc.text",
                            description: Text("Choose a sharpened prompt or message from the sidebar.")
                        )
                    }
                }
                .searchable(text: $searchText, prompt: "Search history")
                .toolbar {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Clear History", systemImage: "trash") {
                            showClearConfirm = true
                        }
                        .disabled(appState.history.isEmpty)
                    }
                }
                .confirmationDialog("Clear all SharpenVoice history?", isPresented: $showClearConfirm) {
                    Button("Clear History", role: .destructive) {
                        appState.clearHistory()
                        selectedEntryID = nil
                    }
                }
            }
        }
        .frame(minWidth: 700, minHeight: 460)
    }

    private func detailPane(for entry: HistoryEntry) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    Text(entry.sourceApp)
                        .font(.headline)

                    Text(entry.result.outputLanguage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))

                    Text(entry.model.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text(entry.timestamp, format: .dateTime.month().day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Sharpened Output")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(copiedID == entry.id ? "Copied" : "Copy", systemImage: copiedID == entry.id ? "checkmark" : "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(entry.result.sharpenedOutput, forType: .string)
                            copiedID = entry.id
                            Task {
                                try? await Task.sleep(for: .seconds(1.5))
                                if copiedID == entry.id { copiedID = nil }
                            }
                        }
                        .controlSize(.small)

                        Button("Open in Pill", systemImage: DesignTokens.Icon.app) {
                            appState.loadFromHistory(entry)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

                    Text(entry.result.sharpenedOutput)
                        .font(.body)
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignTokens.Radius.card)
                                .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
                        )
                }

                if let diagnosis = entry.result.diagnosis, !diagnosis.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("4-Point Sharpen Diagnosis")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                        DiagnosisGridView(diagnosis: diagnosis)
                    }
                }

                if !entry.result.rawTranscript.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Original Input (\(entry.inputSource))")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                        Text(entry.result.rawTranscript)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
                    }
                }
            }
            .padding(20)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
