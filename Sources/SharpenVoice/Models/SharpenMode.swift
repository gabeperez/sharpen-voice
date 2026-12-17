import Foundation

enum SharpenMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case agentSharpen = "agent"
    case proseSharpen = "prose"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .agentSharpen: "Agent Prompt"
        case .proseSharpen: "Prose & Message"
        }
    }

    var shortTitle: String {
        switch self {
        case .agentSharpen: "Agent"
        case .proseSharpen: "Prose"
        }
    }

    var subtitle: String {
        switch self {
        case .agentSharpen: "4-point expert diagnosis + deeper agent prompt"
        case .proseSharpen: "Clean, tighten, and sharpen for Slack, email, or docs"
        }
    }

    var systemImage: String {
        switch self {
        case .agentSharpen: "scope"
        case .proseSharpen: "text.alignleft"
        }
    }
}
