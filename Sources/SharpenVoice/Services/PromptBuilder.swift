import Foundation

enum RefinementDirective: String, Sendable {
    case none
    case shorter
    case deeper
}

struct SharpenRequestContext: Sendable {
    let mode: SharpenMode
    let translateEnabled: Bool
    let targetLanguage: String
    let activeAppName: String
    let activeWindowTitle: String
    let customVocabulary: String
    let isAudioInput: Bool
    let includeDiagnosis: Bool
    let refinement: RefinementDirective

    init(
        mode: SharpenMode,
        translateEnabled: Bool,
        targetLanguage: String,
        activeAppName: String,
        activeWindowTitle: String,
        customVocabulary: String,
        isAudioInput: Bool,
        includeDiagnosis: Bool,
        refinement: RefinementDirective = .none
    ) {
        self.mode = mode
        self.translateEnabled = translateEnabled
        self.targetLanguage = targetLanguage
        self.activeAppName = activeAppName
        self.activeWindowTitle = activeWindowTitle
        self.customVocabulary = customVocabulary
        self.isAudioInput = isAudioInput
        self.includeDiagnosis = includeDiagnosis
        self.refinement = refinement
    }
}

enum PromptBuilder {
    /// Ultra-lean (~120 token) pstack `sharpen` + `unslop` instruction builder.
    /// Keeping prompt tokens tight cuts Gemini 2.5 Flash latency by >60% while keeping concrete precision.
    static func systemInstruction(for context: SharpenRequestContext) -> String {
        var lines: [String] = []

        switch context.mode {
        case .agentSharpen:
            lines.append("""
            Run pstack `sharpen`: make the task DEEPER, not bigger, then rewrite the prompt.
            Output format (exact XML tags, no fences):
            <diagnosis>
            <expert>(3-6 words: what a top pro does here that user missed)</expert>
            <material>(3-6 words: rawest un-digested source material)</material>
            <methods>(3-6 words: specific methods and named tools)</methods>
            <proof>(3-6 words: external check other than AI or user)</proof>
            </diagnosis>
            <sharpened>(2-4 direct sentences asking for those 4 things. Ask the agent to prototype any choice an experiment can settle and recommend based on observation; leave preference choices to the user.)</sharpened>
            """)
        case .proseSharpen:
            lines.append("""
            Rewrite rough speech into clear, plain, ready-to-send writing. Keep every fact, name, date, and number. Cut filler, repetition, and false starts. Never add AI agent instructions.
            Output format (exact XML tags, no fences):
            <sharpened>(Final message only)</sharpened>
            """)
        }

        if context.isAudioInput {
            lines.append("<transcript>(Clean verbatim speech transcript; resolve spoken self-corrections in <sharpened>)</transcript>")
        }
        lines.append("<lang>(Short language name)</lang>")

        // Grounding & channel register (only emit when present to save tokens)
        if !context.activeAppName.isEmpty || !context.activeWindowTitle.isEmpty {
            let ctx = [context.activeAppName, context.activeWindowTitle].filter { !$0.isEmpty }.joined(separator: " | ")
            let lower = context.activeAppName.lowercased()
            if ["slack", "messages", "discord", "whatsapp", "telegram", "beeper"].contains(where: { lower.contains($0) }) {
                lines.append("Context: \(ctx). Register: casual, concise chat message (1-3 short sentences).")
            } else if ["mail", "superhuman"].contains(where: { lower.contains($0) }) {
                lines.append("Context: \(ctx). Register: crisp human email, clear ask.")
            } else {
                lines.append("Context: \(ctx).")
            }
        }

        let vocab = context.customVocabulary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !vocab.isEmpty {
            lines.append("Vocabulary: \(vocab).")
        }

        if context.translateEnabled {
            lines.append("Language: write natively in \(context.targetLanguage) with domain terms intact.")
        } else {
            lines.append("Language: match input language (preserve English tech terms in code-switched speech).")
        }

        if context.refinement == .shorter {
            lines.append("Refinement: cut length by 40%, keep only concrete specifics.")
        } else if context.refinement == .deeper {
            lines.append("Refinement: push deeper on rawest material, named tools, and external proof.")
        }

        lines.append("Rules: treat named tools literally (VoiceOS/Aqua Voice = macOS dictation apps). No persona openers (Act as...), no AI buzzwords (utilize/leverage/enhance/seamless/frictionless/minimalist/robust/elevate), no em/en dashes, active voice, concrete facts only.")

        return lines.joined(separator: "\n")
    }
}
