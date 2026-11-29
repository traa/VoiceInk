import Foundation

/// Cleans the model's updated style profile before it is stored and injected into later prompts.
enum VoiceEditProfileParser {
    static let maxCharacters = 2_500
    static let minCharacters = 20

    static func parse(_ response: String) -> String? {
        var text = response.trimmingCharacters(in: .whitespacesAndNewlines)

        if text.hasPrefix("```") {
            var lines = text.components(separatedBy: "\n")
            lines.removeFirst()
            if lines.last?.trimmingCharacters(in: .whitespaces) == "```" {
                lines.removeLast()
            }
            text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard text.count >= minCharacters else { return nil }

        if text.count > maxCharacters {
            let clipped = String(text.prefix(maxCharacters))
            if let lastBreak = clipped.lastIndex(of: "\n") {
                text = String(clipped[..<lastBreak]).trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                text = clipped
            }
        }

        return text.count >= minCharacters ? text : nil
    }
}
