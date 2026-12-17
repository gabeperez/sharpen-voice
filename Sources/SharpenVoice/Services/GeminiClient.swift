import Foundation

enum GeminiClientError: LocalizedError {
    case missingAPIKey
    case invalidResponse
    case apiError(statusCode: Int, message: String)
    case emptyOutput

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            "Missing Gemini API key. Add it in Settings or set GEMINI_API_KEY."
        case .invalidResponse:
            "Received an unexpected response from Gemini API."
        case let .apiError(code, message):
            "Gemini API error (\(code)): \(message)"
        case .emptyOutput:
            "Gemini returned an empty response."
        }
    }
}

struct SharpenStreamCompletion: Sendable {
    let result: SharpenResult
    let usedModel: GeminiModelOption
    let durationSeconds: Double
}

actor GeminiClient {
    private let session: URLSession
    private var degradedUntil: [GeminiModelOption: Date] = [:]

    init() {
        let config = URLSessionConfiguration.default
        config.httpMaximumConnectionsPerHost = 4
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    func warmConnection() async {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 4
        _ = try? await session.data(for: req)
    }

    func verifyAPIKey(_ apiKey: String) async throws {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw GeminiClientError.missingAPIKey }

        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models?pageSize=1")!
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(trimmed, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 8

        let (data, response) = try await session.data(for: request)
        try validateHTTPResponse(response, data: data)
    }

    func sharpenTextStreaming(
        _ text: String,
        apiKey: String,
        model: GeminiModelOption,
        thinkingLevel: ThinkingLevelOption,
        context: SharpenRequestContext,
        onStageUpdate: @escaping @Sendable (String) -> Void = { _ in },
        onPartialOutput: @escaping @Sendable (String) -> Void
    ) async throws -> SharpenStreamCompletion {
        let parts: [[String: Any]] = [["text": text]]
        return try await streamWithFallback(
            parts: parts,
            originalText: text,
            apiKey: apiKey,
            requestedModel: model,
            thinkingLevel: thinkingLevel,
            context: context,
            onStageUpdate: onStageUpdate,
            onPartialOutput: onPartialOutput
        )
    }

    func sharpenAudioStreaming(
        wavData: Data,
        apiKey: String,
        model: GeminiModelOption,
        thinkingLevel: ThinkingLevelOption,
        context: SharpenRequestContext,
        onStageUpdate: @escaping @Sendable (String) -> Void = { _ in },
        onPartialOutput: @escaping @Sendable (String) -> Void
    ) async throws -> SharpenStreamCompletion {
        let parts: [[String: Any]] = [
            [
                "inlineData": [
                    "mimeType": "audio/wav",
                    "data": wavData.base64EncodedString()
                ]
            ],
            [
                "text": "Transcribe and sharpen this voice recording according to the system instructions."
            ]
        ]
        return try await streamWithFallback(
            parts: parts,
            originalText: nil,
            apiKey: apiKey,
            requestedModel: model,
            thinkingLevel: thinkingLevel,
            context: context,
            onStageUpdate: onStageUpdate,
            onPartialOutput: onPartialOutput
        )
    }

    func synthesizeSpeech(
        text: String,
        voiceName: String,
        apiKey: String
    ) async throws -> Data {
        guard !apiKey.isEmpty else { throw GeminiClientError.missingAPIKey }

        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash-lite-tts:generateContent")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 25

        let body: [String: Any] = [
            "contents": [
                ["parts": [["text": text]]]
            ],
            "generationConfig": [
                "responseModalities": ["AUDIO"],
                "speechConfig": [
                    "voiceConfig": [
                        "prebuiltVoiceConfig": ["voiceName": voiceName]
                    ]
                ]
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: request)
        try validateHTTPResponse(response, data: data)

        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let candidates = json["candidates"] as? [[String: Any]],
            let content = candidates.first?["content"] as? [String: Any],
            let parts = content["parts"] as? [[String: Any]],
            let inlineData = parts.first(where: { $0["inlineData"] != nil })?["inlineData"] as? [String: Any],
            let base64 = inlineData["data"] as? String,
            let pcmData = Data(base64Encoded: base64)
        else {
            throw GeminiClientError.emptyOutput
        }

        let mimeType = (inlineData["mimeType"] as? String) ?? "audio/L16;rate=24000"
        if mimeType.lowercased().contains("wav") {
            return pcmData
        }
        return WAVEncoder.wrapPCM16Mono(pcmData: pcmData, sampleRate: 24_000)
    }

    // MARK: - Streaming + Circuit Breaker

    private func streamWithFallback(
        parts: [[String: Any]],
        originalText: String?,
        apiKey: String,
        requestedModel: GeminiModelOption,
        thinkingLevel: ThinkingLevelOption,
        context: SharpenRequestContext,
        onStageUpdate: @escaping @Sendable (String) -> Void,
        onPartialOutput: @escaping @Sendable (String) -> Void
    ) async throws -> SharpenStreamCompletion {
        guard !apiKey.isEmpty else { throw GeminiClientError.missingAPIKey }

        let chosenModel = resolveHealthyModel(requested: requestedModel)
        let startedAt = Date()

        do {
            let result = try await executeSSEStream(
                parts: parts,
                originalText: originalText,
                apiKey: apiKey,
                model: chosenModel,
                thinkingLevel: thinkingLevel,
                context: context,
                timeout: 12,
                onStageUpdate: onStageUpdate,
                onPartialOutput: onPartialOutput
            )
            return SharpenStreamCompletion(
                result: result,
                usedModel: chosenModel,
                durationSeconds: Date().timeIntervalSince(startedAt)
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            markDegraded(chosenModel)
            if let fallback = chosenModel.fallbackOnOverload, fallback != chosenModel {
                let result = try await executeSSEStream(
                    parts: parts,
                    originalText: originalText,
                    apiKey: apiKey,
                    model: fallback,
                    thinkingLevel: thinkingLevel,
                    context: context,
                    timeout: 20,
                    onStageUpdate: onStageUpdate,
                    onPartialOutput: onPartialOutput
                )
                return SharpenStreamCompletion(
                    result: result,
                    usedModel: fallback,
                    durationSeconds: Date().timeIntervalSince(startedAt)
                )
            }
            throw error
        }
    }

    private func resolveHealthyModel(requested: GeminiModelOption) -> GeminiModelOption {
        let now = Date()
        if let until = degradedUntil[requested], until > now, let fallback = requested.fallbackOnOverload {
            if let fbUntil = degradedUntil[fallback], fbUntil > now {
                return requested
            }
            return fallback
        }
        return requested
    }

    private func markDegraded(_ model: GeminiModelOption) {
        degradedUntil[model] = Date().addingTimeInterval(180) // 3-minute cooldown
    }

    private func executeSSEStream(
        parts: [[String: Any]],
        originalText: String?,
        apiKey: String,
        model: GeminiModelOption,
        thinkingLevel: ThinkingLevelOption,
        context: SharpenRequestContext,
        timeout: TimeInterval,
        onStageUpdate: @escaping @Sendable (String) -> Void,
        onPartialOutput: @escaping @Sendable (String) -> Void
    ) async throws -> SharpenResult {
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model.rawValue):streamGenerateContent?alt=sse")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = timeout

        let systemText = PromptBuilder.systemInstruction(for: context)
        let effectiveThinking = context.mode == .proseSharpen ? ThinkingLevelOption.low : thinkingLevel

        var generationConfig: [String: Any] = [
            "maxOutputTokens": context.mode == .proseSharpen ? 240 : 480,
            "temperature": 0.25
        ]
        if model.supportsThinkingLevel {
            generationConfig["thinkingConfig"] = [
                "thinkingLevel": effectiveThinking.rawValue
            ]
        } else {
            let budget = effectiveThinking == .low ? 0 : (effectiveThinking == .medium ? 512 : 1024)
            generationConfig["thinkingConfig"] = [
                "thinkingBudget": budget
            ]
        }

        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": systemText]]],
            "contents": [["role": "user", "parts": parts]],
            "generationConfig": generationConfig
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GeminiClientError.invalidResponse
        }

        guard (200..<300).contains(http.statusCode) else {
            var errorBody = Data()
            for try await chunk in bytes {
                errorBody.append(chunk)
                if errorBody.count > 4096 { break }
            }
            try validateHTTPResponse(http, data: errorBody)
            throw GeminiClientError.invalidResponse
        }

        var fullText = ""
        var lastEmittedSharpened = ""
        var lastEmittedStage = ""

        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let jsonPayload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard !jsonPayload.isEmpty, jsonPayload != "[DONE]",
                  let data = jsonPayload.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let candidates = obj["candidates"] as? [[String: Any]],
                  let content = candidates.first?["content"] as? [String: Any],
                  let chunkParts = content["parts"] as? [[String: Any]]
            else {
                continue
            }

            for part in chunkParts {
                if (part["thought"] as? Bool) == true { continue }
                if let piece = part["text"] as? String {
                    fullText += piece
                }
            }

            if let stage = Self.extractStageLabel(from: fullText), stage != lastEmittedStage {
                lastEmittedStage = stage
                onStageUpdate(stage)
            }

            let liveSharpened = Self.extractLiveSharpenedText(from: fullText)
            if !liveSharpened.isEmpty, liveSharpened != lastEmittedSharpened {
                lastEmittedSharpened = liveSharpened
                onPartialOutput(liveSharpened)
            }
        }

        let trimmed = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GeminiClientError.emptyOutput
        }

        return Self.parseTaggedResponse(trimmed, originalText: originalText, context: context)
    }

    // MARK: - Fast Streaming Tag Parser

    static func extractStageLabel(from buffer: String) -> String? {
        if buffer.contains("<sharpened>") { return "Writing sharpened output..." }
        if buffer.contains("<proof>") { return "Setting external proof..." }
        if buffer.contains("<methods>") { return "Picking concrete tools..." }
        if buffer.contains("<material>") { return "Finding rawest material..." }
        if buffer.contains("<expert>") { return "Checking expert angle..." }
        return nil
    }

    static func extractLiveSharpenedText(from buffer: String) -> String {
        for tag in ["sharpened", "sharpen"] {
            let openTag = "<\(tag)>"
            let closeTag = "</\(tag)>"
            if let startRange = buffer.range(of: openTag) {
                let afterStart = buffer[startRange.upperBound...]
                if let endRange = afterStart.range(of: closeTag) {
                    return String(afterStart[..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                var partial = String(afterStart)
                if let ltIdx = partial.lastIndex(of: "<") {
                    let tail = String(partial[ltIdx...])
                    if closeTag.hasPrefix(tail) {
                        partial = String(partial[..<ltIdx])
                    }
                }
                return partial.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return ""
    }

    static func parseTaggedResponse(
        _ fullText: String,
        originalText: String?,
        context: SharpenRequestContext
    ) -> SharpenResult {
        let sharpened = (
            extractTag("sharpened", from: fullText)
            ?? extractTag("sharpen", from: fullText)
            ?? fullText
                .replacingOccurrences(of: #"</?(sharpened|sharpen|diagnosis|expert|material|methods|proof|transcript|lang)>"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )

        let expert = extractTag("expert", from: fullText) ?? ""
        let material = extractTag("material", from: fullText) ?? ""
        let methods = extractTag("methods", from: fullText) ?? ""
        let proof = extractTag("proof", from: fullText) ?? ""

        let diagnosis: SharpenDiagnosis?
        if expert.isEmpty && material.isEmpty && methods.isEmpty && proof.isEmpty {
            diagnosis = nil
        } else {
            diagnosis = SharpenDiagnosis(
                expertMove: expert,
                rawestMaterial: material,
                methodsAndTools: methods,
                externalVerification: proof
            )
        }

        let transcript = extractTag("transcript", from: fullText) ?? originalText ?? ""
        let lang = extractTag("lang", from: fullText) ?? (context.translateEnabled ? context.targetLanguage : "Matched")

        return SharpenResult(
            rawTranscript: transcript,
            detectedLanguages: [],
            outputLanguage: lang,
            diagnosis: diagnosis,
            sharpenedOutput: sharpened
        )
    }

    private static func extractTag(_ name: String, from text: String) -> String? {
        guard
            let open = text.range(of: "<\(name)>"),
            let close = text.range(of: "</\(name)>", range: open.upperBound..<text.endIndex)
        else {
            return nil
        }
        return String(text[open.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func validateHTTPResponse(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw GeminiClientError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            var message = String(data: data, encoding: .utf8) ?? "Unknown error"
            if
                let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let err = obj["error"] as? [String: Any],
                let msg = err["message"] as? String
            {
                message = msg
            }
            throw GeminiClientError.apiError(statusCode: http.statusCode, message: message)
        }
    }
}
