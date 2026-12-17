import Foundation

enum GeminiModelOption: String, CaseIterable, Codable, Identifiable, Sendable {
    case flash25 = "gemini-2.5-flash"
    case flashLite31 = "gemini-3.1-flash-lite"
    case hydrogen = "gemini-4-hydrogen"
    case neon = "gemini-4-neon"
    case carbon = "gemini-4-carbon"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .flash25: "Gemini 2.5 Flash"
        case .flashLite31: "Gemini 3.1 Flash-Lite"
        case .hydrogen: "Gemini 4 Hydrogen"
        case .neon: "Gemini 4 Neon"
        case .carbon: "Gemini 4 Carbon"
        }
    }

    var badgeText: String {
        switch self {
        case .flash25: "Fast Default · ~1s"
        case .flashLite31: "Ultra-Fast · Low Cost"
        case .hydrogen: "Gemini 4 · Free Tier"
        case .neon: "Paid · Deeper"
        case .carbon: "Paid · Deepest"
        }
    }

    var supportsThinkingLevel: Bool {
        self != .flash25
    }

    var fallbackOnOverload: GeminiModelOption? {
        switch self {
        case .flash25: .flashLite31
        case .flashLite31: .flash25
        case .hydrogen, .neon, .carbon: .flash25
        }
    }
}

enum ThinkingLevelOption: String, CaseIterable, Codable, Identifiable, Sendable {
    case low
    case medium
    case high

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .low: "Instant (Fastest)"
        case .medium: "Balanced"
        case .high: "Deep"
        }
    }
}
