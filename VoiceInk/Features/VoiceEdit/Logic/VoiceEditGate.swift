import Foundation

/// Decides whether a finished dictation is a spoken instruction for the text that was selected when recording began.
enum VoiceEditGate {
    /// Larger selections would make the request slow and expensive; they fall back to normal dictation.
    static let maxSelectedCharacters = 20_000

    static func shouldApply(
        isEnabled: Bool,
        isAssistantFollowUp: Bool,
        outputMode: ModeOutputMode,
        instruction: String,
        selectedText: String?
    ) -> Bool {
        guard isEnabled, !isAssistantFollowUp, outputMode == .paste else { return false }
        guard !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard let selectedText,
            !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            selectedText.count <= maxSelectedCharacters
        else { return false }
        return true
    }
}

/// A new instruction on text that is the previous edit's output means that edit missed the mark.
enum VoiceEditFollowUp {
    static let window: TimeInterval = 180

    static func isFollowUp(previousResult: String, newSelection: String, elapsed: TimeInterval) -> Bool {
        guard elapsed >= 0, elapsed <= window else { return false }
        let previous = normalize(previousResult)
        return !previous.isEmpty && previous == normalize(newSelection)
    }

    private static func normalize(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
