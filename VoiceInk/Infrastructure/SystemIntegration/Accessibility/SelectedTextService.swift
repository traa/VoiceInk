import ApplicationServices
import Foundation
import SelectedTextKit
import os

@MainActor
final class SelectedTextService {
    private static let logger = Logger(subsystem: "com.prakashjoshipax.voiceink", category: "SelectedTextService")
    private static let textManager = SelectedTextManager.shared
    private static let selectedTextStrategies: [TextStrategy] = [
        .accessibility,
        .menuAction,
        .appleScript,
    ]

    static func fetchSelectedText() async -> String? {
        guard AXIsProcessTrusted() else {
            logger.debug("Accessibility is not trusted; selected text capture skipped")
            return nil
        }

        do {
            return normalized(try await textManager.getSelectedText(strategies: selectedTextStrategies))
        } catch {
            logger.debug("SelectedTextKit failed to capture selected text: \(error, privacy: .public)")
            return nil
        }
    }

    private static func normalized(_ text: String?) -> String? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    enum SelectionState {
        /// The focused field reports selected text.
        case present
        /// The focused field reports an empty selection (caret only).
        case collapsed
        /// The focused field does not expose its selection (common in Electron apps).
        case unknown
    }

    static func currentSelectionState() -> SelectionState {
        guard AXIsProcessTrusted() else { return .unknown }

        var focused: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(
                AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute as CFString, &focused) == .success,
            let focused
        else { return .unknown }

        var selected: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(
                focused as! AXUIElement, kAXSelectedTextAttribute as CFString, &selected) == .success,
            let selectedText = selected as? String
        else { return .unknown }

        return selectedText.isEmpty ? .collapsed : .present
    }
}
