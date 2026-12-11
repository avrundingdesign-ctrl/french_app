import SwiftUI

/// Die komplette Erklärung einer Grammatikregel: Einstieg, Abschnitte mit Tabellen,
/// Beispiele, typischer Fehler, Konjugationstabellen. Genutzt von der Detailseite im
/// Grammatik-Tab und vom Lese-Schritt vor der ersten Stationsrunde.
struct GrammarExplanationContent: View {
    let rule: GrammarRule
    let content: ContentStore

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            GrammarTextBlock(text: rule.explanation)
                .font(.body)

            ForEach(Array((rule.sections ?? []).enumerated()), id: \.offset) { _, section in
                sectionView(section)
            }

            if !rule.examples.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Beispiele")
                        .font(.headline)
                    ForEach(Array(rule.examples.enumerated()), id: \.offset) { _, example in
                        GrammarExampleRow(example: example, level: rule.level, content: content)
                    }
                }
            }

            if let mistake = rule.typicalMistake {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.warning)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Typischer Fehler")
                            .font(.subheadline.bold())
                        GrammarTextBlock(text: mistake)
                            .font(.subheadline)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Theme.warning.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            }

            if let infinitives = rule.verbTables, !infinitives.isEmpty {
                conjugationSection(infinitives)
            }
        }
    }

    private func sectionView(_ section: GrammarSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(section.title)
                .font(.headline)
            if let text = section.text, !text.isEmpty {
                GrammarTextBlock(text: text)
                    .font(.body)
            }
            if let table = section.table {
                GrammarTableView(table: table)
            }
            ForEach(Array((section.examples ?? []).enumerated()), id: \.offset) { _, example in
                GrammarExampleRow(example: example, level: rule.level, content: content)
            }
        }
    }

    private func conjugationSection(_ infinitives: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Konjugation")
                .font(.headline)

            ForEach(infinitives, id: \.self) { infinitive in
                if content.direction == .german {
                    if let verb = content.germanConjugator.verb(infinitive) {
                        GermanConjugationTable(verb: verb, conjugator: content.germanConjugator)
                    }
                } else if let verb = content.conjugator.verb(infinitive) {
                    ConjugationTable(verb: verb, conjugator: content.conjugator)
                }
            }
        }
    }
}

/// Fließtext mit einfachem Markdown (fett/kursiv). Zeilen, die mit „- “ beginnen,
/// werden als Aufzählung gesetzt, Leerzeilen trennen Absätze.
struct GrammarTextBlock: View {
    let text: String

    private enum Line: Hashable {
        case paragraph(String)
        case bullet(String)
        case gap
    }

    private var lines: [Line] {
        text.components(separatedBy: "\n").map { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { return .gap }
            if line.hasPrefix("- ") || line.hasPrefix("• ") {
                return .bullet(String(line.dropFirst(2)))
            }
            return .paragraph(line)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                switch line {
                case .paragraph(let text):
                    Text(.init(text))
                        .fixedSize(horizontal: false, vertical: true)
                case .bullet(let text):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•")
                            .foregroundStyle(Theme.grammar)
                        Text(.init(text))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, 4)
                case .gap:
                    Color.clear.frame(height: 6)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Formen-Tabelle einer Erklärung (Kopfzeile optional, Zellen mit Markdown).
struct GrammarTableView: View {
    let table: GrammarTable

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
            if let headers = table.headers, !headers.isEmpty {
                GridRow {
                    ForEach(Array(headers.enumerated()), id: \.offset) { _, header in
                        Text(.init(header))
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                    }
                }
                Divider()
            }
            ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                        Text(.init(cell))
                            .font(column == 0 ? .body.weight(.semibold) : .body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .panelBackground(radius: 10)
    }
}

/// Ein Beispielsatz mit Übersetzung und Lautsprecher (Lernsprache).
struct GrammarExampleRow: View {
    let example: ExamplePair
    let level: CEFRLevel
    let content: ContentStore

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(example.fr)
                    .font(.body.weight(.semibold))
                Text(example.de)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let target = content.pair.targetText(fr: example.fr, de: example.de) {
                SpeakerButton(
                    speech: SpeechText(text: target, language: content.direction.targetLocaleID),
                    level: level
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .panelBackground(radius: 10)
    }
}
