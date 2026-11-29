import Foundation
import Testing

@testable import VoiceInk

struct VoiceEditGateTests {
    private func apply(
        isEnabled: Bool = true, followUp: Bool = false, output: ModeOutputMode = .paste,
        instruction: String = "make it shorter", selected: String? = "Some selected text."
    ) -> Bool {
        VoiceEditGate.shouldApply(
            isEnabled: isEnabled, isAssistantFollowUp: followUp, outputMode: output,
            instruction: instruction, selectedText: selected)
    }

    @Test func appliesWithSelectionAndInstruction() { #expect(apply()) }
    @Test func disabledSetting() { #expect(!apply(isEnabled: false)) }
    @Test func noSelection() { #expect(!apply(selected: nil)) }
    @Test func blankSelection() { #expect(!apply(selected: " \n ")) }
    @Test func emptyInstruction() { #expect(!apply(instruction: "  ")) }
    @Test func respondModeKeepsAssistantBehaviour() { #expect(!apply(output: .respond)) }
    @Test func customCommandModeIsLeftAlone() { #expect(!apply(output: .customCommand)) }
    @Test func assistantFollowUp() { #expect(!apply(followUp: true)) }
    @Test func hugeSelectionFallsBackToDictation() {
        #expect(!apply(selected: String(repeating: "a", count: VoiceEditGate.maxSelectedCharacters + 1)))
    }
}

struct VoiceEditFollowUpTests {
    @Test func sameTextWithinWindowIsFollowUp() {
        #expect(VoiceEditFollowUp.isFollowUp(previousResult: "Hello  world\n", newSelection: "Hello world", elapsed: 30))
    }
    @Test func differentTextIsNot() {
        #expect(!VoiceEditFollowUp.isFollowUp(previousResult: "Hello world", newSelection: "Goodbye", elapsed: 30))
    }
    @Test func tooLateIsNot() {
        #expect(!VoiceEditFollowUp.isFollowUp(previousResult: "Hello", newSelection: "Hello", elapsed: VoiceEditFollowUp.window + 1))
    }
    @Test func emptyPreviousIsNot() {
        #expect(!VoiceEditFollowUp.isFollowUp(previousResult: "  ", newSelection: "  ", elapsed: 1))
    }
}

struct VoiceEditProfileParserTests {
    @Test func stripsCodeFence() {
        let parsed = VoiceEditProfileParser.parse("```markdown\n- Voice and tone: direct and warm\n```")
        #expect(parsed == "- Voice and tone: direct and warm")
    }
    @Test func rejectsTooShort() { #expect(VoiceEditProfileParser.parse("ok") == nil) }
    @Test func clipsAtLineBoundary() throws {
        let line = "- " + String(repeating: "x", count: 98)
        let text = Array(repeating: line, count: 40).joined(separator: "\n")
        let parsed = try #require(VoiceEditProfileParser.parse(text))
        #expect(parsed.count <= VoiceEditProfileParser.maxCharacters)
        #expect(parsed.hasSuffix("x"))
        #expect(parsed.components(separatedBy: "\n").allSatisfy { $0 == line })
    }
}

struct VoiceEditPromptTests {
    @Test func editPromptEmbedsSelectionAndProfile() {
        let prompt = VoiceEditPrompts.editPrompt(selectedText: "Hi team", styleProfile: "- short sentences")
        #expect(prompt.contains("<SELECTED_TEXT>\nHi team\n</SELECTED_TEXT>"))
        #expect(prompt.contains("<WRITER_STYLE_PROFILE>\n- short sentences\n</WRITER_STYLE_PROFILE>"))
    }
    @Test func editPromptOmitsEmptyProfile() {
        #expect(!VoiceEditPrompts.editPrompt(selectedText: "Hi", styleProfile: " ").contains("</WRITER_STYLE_PROFILE>"))
    }
    @Test func learningPayloadCarriesFollowUp() {
        let payload = VoiceEditPrompts.learningPayload(
            currentProfile: "",
            events: [.init(instruction: "polish", original: "a", result: "b", followUpInstruction: "less formal")])
        #expect(payload.contains("(none yet)"))
        #expect(payload.contains("<FOLLOW_UP_INSTRUCTION>less formal</FOLLOW_UP_INSTRUCTION>"))
    }
}

struct VoiceEditStatsTests {
    private func event(_ original: String, _ result: String, seconds: TimeInterval, daysAgo: Double, followUp: String? = nil)
        -> VoiceEditEvent
    {
        let e = VoiceEditEvent(
            instruction: "polish", originalText: original, resultText: result, duration: seconds,
            modelName: nil, modeName: nil, profileVersion: 0,
            timestamp: Date().addingTimeInterval(-daysAgo * 86_400))
        e.followUpInstruction = followUp
        return e
    }

    @Test func emptyIsZero() { #expect(VoiceEditStats.compute(from: []) == VoiceEditStats()) }

    @Test func aggregates() {
        let stats = VoiceEditStats.compute(from: [
            event("one two three four", "one two", seconds: 1, daysAgo: 1),
            event("a b", "a b c d", seconds: 3, daysAgo: 10, followUp: "again"),
        ])
        #expect(stats.total == 2)
        #expect(stats.lastSevenDays == 1)
        #expect(stats.averageDuration == 2)
        #expect(stats.averageWordsBefore == 3)
        #expect(stats.averageWordsAfter == 3)
        #expect(stats.redoRate == 0.5)
    }
}
