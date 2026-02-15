import SwiftUI
import Carbon.HIToolbox

/// Full history list view — accessible from menu bar or Settings.
struct HistoryView: View {
    @State private var records: [DictationRecord] = []
    @State private var searchText = ""
    @EnvironmentObject var orchestrator: Orchestrator

    @AppStorage("hotkeyKeyCode") private var hotkeyKeyCode: Int = kVK_RightOption
    @AppStorage("hotkeyIsModifier") private var hotkeyIsModifier: Bool = true

    private var keyName: String {
        HotkeyRecorderView.displayName(for: hotkeyKeyCode, isModifier: hotkeyIsModifier)
    }

    private var filteredRecords: [DictationRecord] {
        let sorted = records.sorted { $0.date > $1.date }
        if searchText.isEmpty { return sorted }
        return sorted.filter { record in
            let text = record.processedText ?? record.rawTranscription ?? ""
            return text.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search dictations...", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                }
            }
            .padding(10)
            .background(.quaternary.opacity(0.5))

            Divider()

            if filteredRecords.isEmpty {
                ContentUnavailableView(
                    searchText.isEmpty ? "No Dictations" : "No Results",
                    systemImage: searchText.isEmpty ? "waveform" : "magnifyingglass",
                    description: Text(searchText.isEmpty
                        ? "Press \(keyName) and speak to create your first dictation."
                        : "No dictations match \"\(searchText)\".")
                )
            } else {
                List {
                    ForEach(filteredRecords) { record in
                        HistoryRowView(record: record, orchestrator: orchestrator) {
                            records = HistoryService.shared.loadAll()
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(minWidth: 400, minHeight: 300)
        .onAppear { records = HistoryService.shared.loadAll() }
    }
}
