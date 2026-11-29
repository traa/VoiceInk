import Foundation
import SwiftData

/// One spoken edit of selected text. Kept in its own store (voiceedit.store), apart from dictation metrics.
@Model
final class VoiceEditEvent {
    var id: UUID = UUID()
    var timestamp: Date = Date()
    var instruction: String = ""
    var originalText: String = ""
    var resultText: String = ""
    var originalWordCount: Int = 0
    var resultWordCount: Int = 0
    var duration: TimeInterval = 0
    var modelName: String?
    var modeName: String?
    /// Style profile version that was in effect for this edit.
    var profileVersion: Int = 0
    /// True once the event has been used to update the style profile.
    var learned: Bool = false
    /// The next instruction the user gave on this edit's result, if any. Signals the edit missed.
    var followUpInstruction: String?

    init(
        instruction: String,
        originalText: String,
        resultText: String,
        duration: TimeInterval,
        modelName: String?,
        modeName: String?,
        profileVersion: Int,
        timestamp: Date = Date()
    ) {
        self.id = UUID()
        self.timestamp = timestamp
        self.instruction = instruction
        self.originalText = originalText
        self.resultText = resultText
        self.originalWordCount = WordCounter.count(in: originalText)
        self.resultWordCount = WordCounter.count(in: resultText)
        self.duration = duration
        self.modelName = modelName
        self.modeName = modeName
        self.profileVersion = profileVersion
    }
}
