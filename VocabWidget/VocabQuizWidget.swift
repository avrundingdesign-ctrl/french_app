import SwiftUI
import WidgetKit

struct VocabQuizEntry: TimelineEntry {
    let date: Date
    let snapshot: VocabQuizSnapshot?
}

struct VocabQuizProvider: TimelineProvider {
    func placeholder(in context: Context) -> VocabQuizEntry {
        VocabQuizEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (VocabQuizEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        let snapshot = VocabQuizStore.shared.refreshedTimeline().first
        completion(VocabQuizEntry(date: .now, snapshot: snapshot ?? .placeholder))
    }

    /// Nach einer Antwort enthält die Timeline zwei Einträge: jetzt (abgehakt)
    /// und nach 10 Minuten die nächste Vokabel. Danach wartet das Widget auf
    /// den nächsten Tipp — jeder Tipp lädt die Timeline ohnehin neu.
    func getTimeline(in context: Context, completion: @escaping (Timeline<VocabQuizEntry>) -> Void) {
        let snapshots = VocabQuizStore.shared.refreshedTimeline()
        let entries = snapshots.isEmpty
            ? [VocabQuizEntry(date: .now, snapshot: nil)]
            : snapshots.map { VocabQuizEntry(date: $0.date, snapshot: $0) }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct VocabQuizWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: VocabQuizStore.widgetKind, provider: VocabQuizProvider()) { entry in
            VocabQuizWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("Vokabel-Quiz")
        .description("Tippe die richtige Übersetzung an. 10 Minuten später wartet die nächste Vokabel.")
        .supportedFamilies([.accessoryRectangular, .systemSmall])
    }
}

@main
struct VocabWidgetBundle: WidgetBundle {
    var body: some Widget {
        VocabQuizWidget()
    }
}
