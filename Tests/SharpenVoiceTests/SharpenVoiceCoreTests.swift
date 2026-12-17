import Foundation
import XCTest
@testable import SharpenVoice

final class SharpenVoiceCoreTests: XCTestCase {
    func testAgentPromptPlacesDiagnosisBeforeSharpened() throws {
        let context = SharpenRequestContext(
            mode: .agentSharpen,
            translateEnabled: false,
            targetLanguage: "English",
            activeAppName: "Cursor",
            activeWindowTitle: "sharpen-voice",
            customVocabulary: "VoiceOS, Aqua Voice",
            isAudioInput: false,
            includeDiagnosis: true
        )

        let prompt = PromptBuilder.systemInstruction(for: context)
        let formatRange = try XCTUnwrap(prompt.range(of: "Output format"))
        let formatSection = prompt[formatRange.lowerBound...]
        let diagIdx = formatSection.range(of: "<diagnosis>")?.lowerBound
        let sharpIdx = formatSection.range(of: "<sharpened>")?.lowerBound

        XCTAssertNotNil(diagIdx)
        XCTAssertNotNil(sharpIdx)
        XCTAssertTrue(diagIdx! < sharpIdx!, "pstack sharpen requires <diagnosis> before <sharpened>")
        XCTAssertTrue(prompt.contains("VoiceOS, Aqua Voice"))
        XCTAssertTrue(prompt.contains("prototype any choice an experiment can settle"))
    }

    func testProsePromptOmitsDiagnosisAndUsesSlackRegister() {
        let context = SharpenRequestContext(
            mode: .proseSharpen,
            translateEnabled: false,
            targetLanguage: "English",
            activeAppName: "Slack",
            activeWindowTitle: "#engineering",
            customVocabulary: "",
            isAudioInput: false,
            includeDiagnosis: false
        )

        let prompt = PromptBuilder.systemInstruction(for: context)
        XCTAssertFalse(prompt.contains("<diagnosis>"))
        XCTAssertTrue(prompt.contains("casual, concise chat message"))
    }

    func testLiveStreamingTagExtractionStripsPartialClosingTag() {
        let partial = "<diagnosis><expert>Check logs</expert></diagnosis>\n<sharpened>Run EXPLAIN ANALYZE on Postgres.</sh"
        XCTAssertEqual(
            GeminiClient.extractLiveSharpenedText(from: partial),
            "Run EXPLAIN ANALYZE on Postgres."
        )
        let altTag = "<sharpen>Alternate tag format works too.</sharpen>"
        XCTAssertEqual(
            GeminiClient.extractLiveSharpenedText(from: altTag),
            "Alternate tag format works too."
        )
    }

    func testLiveStageLabelProgression() {
        XCTAssertEqual(GeminiClient.extractStageLabel(from: "<diagnosis><expert>Do X"), "Checking expert angle...")
        XCTAssertEqual(GeminiClient.extractStageLabel(from: "<diagnosis><expert>X</expert><material>Y"), "Finding rawest material...")
        XCTAssertEqual(GeminiClient.extractStageLabel(from: "<methods>Z"), "Picking concrete tools...")
        XCTAssertEqual(GeminiClient.extractStageLabel(from: "<proof>P"), "Setting external proof...")
        XCTAssertEqual(GeminiClient.extractStageLabel(from: "<sharpened>Hello"), "Writing sharpened output...")
    }

    func testParseTaggedResponseExtractsAllFields() {
        let raw = """
        <diagnosis>
        <expert>Profile query plans first.</expert>
        <material>Raw Postgres pg_stat_statements.</material>
        <methods>EXPLAIN (ANALYZE, BUFFERS).</methods>
        <proof>P95 query latency under 40ms.</proof>
        </diagnosis>
        <sharpened>
        Inspect pg_stat_statements and run EXPLAIN (ANALYZE, BUFFERS) on the slow query.
        </sharpened>
        <lang>English</lang>
        """
        let context = SharpenRequestContext(
            mode: .agentSharpen,
            translateEnabled: false,
            targetLanguage: "English",
            activeAppName: "Terminal",
            activeWindowTitle: "",
            customVocabulary: "",
            isAudioInput: false,
            includeDiagnosis: true
        )

        let parsed = GeminiClient.parseTaggedResponse(raw, originalText: "fix slow query", context: context)
        XCTAssertEqual(parsed.rawTranscript, "fix slow query")
        XCTAssertEqual(parsed.outputLanguage, "English")
        XCTAssertEqual(parsed.sharpenedOutput, "Inspect pg_stat_statements and run EXPLAIN (ANALYZE, BUFFERS) on the slow query.")
        XCTAssertEqual(parsed.diagnosis?.expertMove, "Profile query plans first.")
        XCTAssertEqual(parsed.diagnosis?.externalVerification, "P95 query latency under 40ms.")
    }

    func testWAVEncoderProducesValidRIFFHeader() {
        let pcm = Data(repeating: 0x11, count: 3200)
        let wav = WAVEncoder.wrapPCM16Mono(pcmData: pcm, sampleRate: 16_000)

        XCTAssertEqual(wav.count, 44 + 3200)
        XCTAssertEqual(String(data: wav.subdata(in: 0..<4), encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: wav.subdata(in: 8..<12), encoding: .ascii), "WAVE")
        XCTAssertEqual(String(data: wav.subdata(in: 36..<40), encoding: .ascii), "data")
    }

    @MainActor
    func testAppSettingsAutoModeRouting() {
        let settings = AppSettings()
        settings.autoDetectModeByApp = true
        XCTAssertEqual(settings.resolvedMode(forAppName: "Slack"), .proseSharpen)
        XCTAssertEqual(settings.resolvedMode(forAppName: "Superhuman"), .proseSharpen)
        XCTAssertEqual(settings.resolvedMode(forAppName: "Cursor"), .agentSharpen)
        XCTAssertEqual(settings.resolvedMode(forAppName: "Terminal"), .agentSharpen)
    }
}
