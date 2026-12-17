import Foundation

struct HistoryEntry: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let timestamp: Date
    let sourceApp: String
    let inputSource: String
    let mode: SharpenMode
    let model: GeminiModelOption
    let result: SharpenResult

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        sourceApp: String,
        inputSource: String,
        mode: SharpenMode,
        model: GeminiModelOption,
        result: SharpenResult
    ) {
        self.id = id
        self.timestamp = timestamp
        self.sourceApp = sourceApp
        self.inputSource = inputSource
        self.mode = mode
        self.model = model
        self.result = result
    }
}
