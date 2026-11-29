import Foundation
import OSLog
import SwiftData

/// Applies spoken instructions to selected text, records each edit as a stat, and keeps a style profile
/// of how the user writes. The profile is refreshed by the user's own AI provider from recent edits and
/// injected into every later edit prompt, which is how the editor "remembers" the user's style.
@MainActor
final class VoiceEditService: ObservableObject {
    static let shared = VoiceEditService()

    struct Plan {
        let instruction: String
        let selectedText: String
        let configuration: EnhancementRuntimeConfiguration
    }

    @Published private(set) var isLearning = false

    private let logger = Logger(subsystem: "com.prakashjoshipax.voiceink", category: "VoiceEdit")
    private var aiService: AIService?
    private var modelContainer: ModelContainer?
    private var lastAutoLearnAttempt: Date?
    private static let autoLearnRetryInterval: TimeInterval = 300

    private init() {}

    func configure(aiService: AIService, modelContainer: ModelContainer) {
        self.aiService = aiService
        self.modelContainer = modelContainer
    }

    /// Provider that can follow editing instructions: selected if usable, else the first connected one.
    func resolvedProvider() -> (provider: AIProvider, model: String)? {
        guard let aiService else { return nil }
        let connected = aiService.connectedProviders.filter { AutoLearnProviderPolicy.isSupported($0) }
        let provider =
            connected.contains(aiService.selectedProvider) ? aiService.selectedProvider : connected.first
        guard let provider else { return nil }
        return (provider, aiService.selectedModel(for: provider))
    }

    // MARK: - Editing

    /// Returns a plan when this dictation should edit the selected text instead of being pasted as typed.
    func plan(
        instruction: String,
        selectedText: String?,
        base: EnhancementRuntimeConfiguration?,
        output: OutputRuntimeConfiguration,
        isAssistantFollowUp: Bool
    ) -> Plan? {
        guard
            VoiceEditGate.shouldApply(
                isEnabled: VoiceEditSettings.isEnabled,
                isAssistantFollowUp: isAssistantFollowUp,
                outputMode: output.outputMode,
                instruction: instruction,
                selectedText: selectedText
            ),
            let selectedText
        else { return nil }

        let provider: AIProvider
        let modelName: String?
        if let baseProvider = base?.provider, AutoLearnProviderPolicy.isSupported(baseProvider) {
            provider = baseProvider
            modelName = base?.modelName
        } else if let resolved = resolvedProvider() {
            provider = resolved.provider
            modelName = resolved.model
        } else {
            logger.notice("Voice edit skipped: no AI provider available")
            return nil
        }

        let prompt = CustomPrompt(
            title: VoiceEditPrompts.promptTitle,
            promptText: VoiceEditPrompts.editPrompt(
                selectedText: selectedText,
                styleProfile: VoiceEditSettings.styleProfile
            ),
            useSystemInstructions: false
        )

        // The selection is embedded in the prompt, so the generic selected-text context block stays off.
        let configuration = EnhancementRuntimeConfiguration(
            mode: base?.mode,
            isEnabled: true,
            prompt: prompt,
            provider: provider,
            modelName: modelName,
            useClipboardContext: base?.useClipboardContext ?? false,
            useSelectedTextContext: false,
            useScreenCaptureContext: base?.useScreenCaptureContext ?? false
        )

        return Plan(instruction: instruction, selectedText: selectedText, configuration: configuration)
    }

    // MARK: - Stats

    func recordEdit(plan: Plan, result: String, duration: TimeInterval) {
        guard let modelContainer else { return }
        let context = modelContainer.mainContext
        let now = Date()

        var latest = FetchDescriptor<VoiceEditEvent>(sortBy: [SortDescriptor(\.timestamp, order: .reverse)])
        latest.fetchLimit = 1
        if let previous = (try? context.fetch(latest))?.first,
            previous.followUpInstruction == nil,
            VoiceEditFollowUp.isFollowUp(
                previousResult: previous.resultText,
                newSelection: plan.selectedText,
                elapsed: now.timeIntervalSince(previous.timestamp)
            )
        {
            previous.followUpInstruction = plan.instruction
            previous.learned = false
        }

        let configuration = plan.configuration
        context.insert(
            VoiceEditEvent(
                instruction: plan.instruction,
                originalText: plan.selectedText,
                resultText: result,
                duration: duration,
                modelName: configuration.modelName ?? configuration.provider?.defaultModel,
                modeName: configuration.mode?.name,
                profileVersion: VoiceEditSettings.profileVersion,
                timestamp: now
            ))

        do {
            try context.save()
        } catch {
            logger.error("Failed to save voice edit event: \(error.localizedDescription, privacy: .public)")
        }

        learnIfNeeded()
    }

    // MARK: - Learning

    private func unlearnedDescriptor() -> FetchDescriptor<VoiceEditEvent> {
        FetchDescriptor<VoiceEditEvent>(
            predicate: #Predicate<VoiceEditEvent> { $0.learned == false },
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
    }

    private func learnIfNeeded() {
        guard !isLearning, let modelContainer else { return }
        if let last = lastAutoLearnAttempt, Date().timeIntervalSince(last) < Self.autoLearnRetryInterval {
            return
        }
        let unlearned = (try? modelContainer.mainContext.fetchCount(unlearnedDescriptor())) ?? 0
        guard unlearned >= VoiceEditSettings.learningBatchSize else { return }

        lastAutoLearnAttempt = Date()
        Task { @MainActor [weak self] in
            _ = await self?.learn()
        }
    }

    /// Folds unlearned edits into the style profile. Returns true when the profile was updated.
    @discardableResult
    func learn() async -> Bool {
        guard !isLearning, let aiService, let modelContainer, let resolved = resolvedProvider() else {
            return false
        }

        let context = modelContainer.mainContext
        var descriptor = unlearnedDescriptor()
        descriptor.fetchLimit = VoiceEditSettings.maxEventsPerLearning
        guard let events = try? context.fetch(descriptor), !events.isEmpty else { return false }

        isLearning = true
        defer { isLearning = false }

        let payload = VoiceEditPrompts.learningPayload(
            currentProfile: VoiceEditSettings.styleProfile,
            events: events.reversed().map {
                VoiceEditPrompts.LearningEvent(
                    instruction: $0.instruction,
                    original: $0.originalText,
                    result: $0.resultText,
                    followUpInstruction: $0.followUpInstruction
                )
            }
        )

        do {
            let response = try await aiService.performChatCompletion(
                provider: resolved.provider,
                modelName: resolved.model,
                messages: [.user(payload)],
                systemPrompt: VoiceEditPrompts.learningSystemPrompt,
                localUserPrompt: payload,
                timeout: EnhancementRequestSettings.timeout
            ).text

            guard let profile = VoiceEditProfileParser.parse(response) else {
                logger.error("Voice edit learning returned an unusable profile; keeping the current one")
                return false
            }

            VoiceEditSettings.styleProfile = profile
            VoiceEditSettings.profileVersion += 1
            VoiceEditSettings.lastLearnedAt = Date()
            events.forEach { $0.learned = true }
            try context.save()
            logger.notice(
                "Voice edit style profile updated to v\(VoiceEditSettings.profileVersion, privacy: .public) from \(events.count, privacy: .public) edits"
            )
            return true
        } catch {
            logger.error("Voice edit learning failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    func resetProfile() {
        VoiceEditSettings.styleProfile = ""
        VoiceEditSettings.profileVersion = 0
        VoiceEditSettings.lastLearnedAt = nil
        objectWillChange.send()
    }
}
