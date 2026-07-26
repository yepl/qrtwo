import SwiftUI

struct EditableRecordView: View {
    @EnvironmentObject private var store: RecordStore

    private let recordID: QRRecord.ID
    private let kind: RecordKind
    @State private var draft: String

    init(record: QRRecord) {
        recordID = record.id
        kind = record.kind
        _draft = State(initialValue: record.content)
    }

    var body: some View {
        QRDetailView(text: $draft, onSave: save)
    }

    private func save(_ content: String) {
        guard store.update(id: recordID, content: content) else { return }
        if kind == .scan {
            DynamicShortcuts.refresh(from: store.records)
        }
    }
}
