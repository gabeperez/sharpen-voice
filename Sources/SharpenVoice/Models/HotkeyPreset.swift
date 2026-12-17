import Carbon
import Foundation

enum VoiceHotkeyPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case optionShiftSpace = "opt_shift_space"
    case controlOptionSpace = "ctrl_opt_space"
    case optionSpace = "opt_space"
    case optionShiftV = "opt_shift_v"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .optionShiftSpace: "⌥⇧Space"
        case .controlOptionSpace: "⌃⌥Space"
        case .optionSpace: "⌥Space"
        case .optionShiftV: "⌥⇧V"
        }
    }

    var keyCode: UInt32 {
        switch self {
        case .optionShiftSpace, .controlOptionSpace, .optionSpace: UInt32(kVK_Space)
        case .optionShiftV: UInt32(kVK_ANSI_V)
        }
    }

    var modifiers: UInt32 {
        switch self {
        case .optionShiftSpace: UInt32(optionKey | shiftKey)
        case .controlOptionSpace: UInt32(controlKey | optionKey)
        case .optionSpace: UInt32(optionKey)
        case .optionShiftV: UInt32(optionKey | shiftKey)
        }
    }
}

enum SelectionHotkeyPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case optionShiftS = "opt_shift_s"
    case controlOptionS = "ctrl_opt_s"
    case commandShiftS = "cmd_shift_s"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .optionShiftS: "⌥⇧S"
        case .controlOptionS: "⌃⌥S"
        case .commandShiftS: "⌘⇧S"
        }
    }

    var keyCode: UInt32 { UInt32(kVK_ANSI_S) }

    var modifiers: UInt32 {
        switch self {
        case .optionShiftS: UInt32(optionKey | shiftKey)
        case .controlOptionS: UInt32(controlKey | optionKey)
        case .commandShiftS: UInt32(cmdKey | shiftKey)
        }
    }
}
