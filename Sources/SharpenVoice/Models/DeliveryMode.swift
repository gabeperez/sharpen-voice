import Foundation

enum DeliveryMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case previewHUD = "hud"
    case instantPaste = "instant"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .previewHUD: "Preview HUD"
        case .instantPaste: "Instant Paste"
        }
    }

    var description: String {
        switch self {
        case .previewHUD: "Review, edit, translate, or inspect the 4-point diagnosis before pasting"
        case .instantPaste: "Paste the sharpened output directly into the active app"
        }
    }
}
