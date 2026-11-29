import SwiftData
import SwiftUI

struct VoiceEditView: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var service = VoiceEditService.shared
    @Query(sort: \VoiceEditEvent.timestamp, order: .reverse) private var events: [VoiceEditEvent]

    @AppStorage(VoiceEditSettings.isEnabledKey) private var isEnabled = true
    @AppStorage(VoiceEditSettings.styleProfileKey) private var profile = ""
    @AppStorage(VoiceEditSettings.profileVersionKey) private var profileVersion = 0
    @AppStorage(VoiceEditSettings.lastLearnedAtKey) private var lastLearnedInterval = 0.0

    @State private var confirmingReset = false

    private var stats: VoiceEditStats { VoiceEditStats.compute(from: events) }
    private var waitingCount: Int { events.filter { !$0.learned }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                settingsStrip
                statsGrid
                profileSection
                recentEdits
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Settings

    private var settingsStrip: some View {
        let resolved = service.resolvedProvider()
        return VStack(alignment: .leading, spacing: 6) {
            Toggle("Edit selected text by voice", isOn: $isEnabled)
            Text(
                "Select text, press your recording shortcut, and say what to change. What you say is applied to the selection instead of being typed."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            if resolved == nil {
                Text("Connect an AI provider in AI Models to use this.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    // MARK: - Stats

    private var statsGrid: some View {
        let stats = stats
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], alignment: .leading, spacing: 12) {
            statTile("Edits", "\(stats.total)")
            statTile("Last 7 days", "\(stats.lastSevenDays)")
            statTile("Average time", stats.total == 0 ? "–" : String(format: "%.1f s", stats.averageDuration))
            statTile("Average words", stats.total == 0 ? "–" : "\(stats.averageWordsBefore) → \(stats.averageWordsAfter)")
            statTile("Redone right away", stats.total == 0 ? "–" : "\(Int((stats.redoRate * 100).rounded()))%")
            statTile("Style profile", profileVersion == 0 ? "–" : "v\(profileVersion)")
        }
    }

    private func statTile(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Style profile

    private var profileSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("What I've learned about your style")
                    .font(.headline)
                Spacer()
                if service.isLearning {
                    ProgressView().controlSize(.small)
                }
            }

            Text(profileStatusLine)
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $profile)
                .font(.callout)
                .frame(minHeight: 150)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))

            HStack {
                Button("Learn now") {
                    Task { await service.learn() }
                }
                .disabled(service.isLearning || waitingCount == 0 || service.resolvedProvider() == nil)

                Button("Reset profile", role: .destructive) {
                    confirmingReset = true
                }
                .disabled(profile.isEmpty && profileVersion == 0)
            }
            .confirmationDialog("Reset the learned style profile?", isPresented: $confirmingReset) {
                Button("Reset", role: .destructive) {
                    service.resetProfile()
                    for event in events { event.learned = false }
                    try? modelContext.save()
                }
            } message: {
                Text("Your edit history is kept. The profile is rebuilt from it as you keep editing.")
            }
        }
    }

    private var profileStatusLine: String {
        var parts: [String] = []
        if lastLearnedInterval > 0 {
            let date = Date(timeIntervalSince1970: lastLearnedInterval)
            parts.append("Updated \(date.formatted(.relative(presentation: .named)))")
        } else {
            parts.append("Nothing learned yet")
        }
        parts.append("\(waitingCount) edits waiting to be learned")
        parts.append("refreshes after \(VoiceEditSettings.learningBatchSize)")
        return parts.joined(separator: " · ")
    }

    // MARK: - Recent edits

    private var recentEdits: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recent edits")
                .font(.headline)

            if events.isEmpty {
                Text("No edits yet. Select some text, hold your shortcut, and say what to change.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(events.prefix(20)) { event in
                    eventRow(event)
                    Divider()
                }
            }
        }
    }

    private func eventRow(_ event: VoiceEditEvent) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(event.instruction).bold().lineLimit(2)
                Spacer()
                if event.followUpInstruction != nil {
                    Image(systemName: "arrow.uturn.backward.circle")
                        .foregroundStyle(.orange)
                        .help("You gave another instruction on this result right away")
                }
                Text(event.timestamp, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(event.originalText) → \(event.resultText)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .contextMenu {
            Button("Delete", role: .destructive) {
                modelContext.delete(event)
                try? modelContext.save()
            }
        }
    }
}
