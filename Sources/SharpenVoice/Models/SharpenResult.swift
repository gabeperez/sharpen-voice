import Foundation

struct SharpenDiagnosis: Codable, Equatable, Sendable {
    let expertMove: String
    let rawestMaterial: String
    let methodsAndTools: String
    let externalVerification: String

    var isEmpty: Bool {
        expertMove.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        rawestMaterial.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        methodsAndTools.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        externalVerification.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func formattedMarkdown() -> String {
        """
        1. What a top professional would do: \(expertMove)
        2. Rawest material to start from: \(rawestMaterial)
        3. Specific methods and tools: \(methodsAndTools)
        4. External verification signal: \(externalVerification)
        """
    }
}

struct SharpenResult: Codable, Equatable, Sendable {
    let rawTranscript: String
    let detectedLanguages: [String]
    let outputLanguage: String
    let diagnosis: SharpenDiagnosis?
    let sharpenedOutput: String
}
