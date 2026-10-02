import SwiftUI

struct ReaderAppearanceView: View {
    @AppStorage("reader.theme") private var themeRaw = ReaderTheme.charcoal.rawValue
    @AppStorage("reader.typeface") private var typefaceRaw = ReaderTypeface.systemSerif.rawValue
    @AppStorage("reader.fontSize") private var fontSize = 20.0
    @AppStorage("reader.lineSpacing") private var lineSpacing = 8.0
    @AppStorage("reader.columnWidth") private var columnWidth = 760.0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Reading appearance").font(.headline)
            ScrollView {
                ReaderThemePicker(selection: $themeRaw)
                    .padding(.trailing, 6)
            }
            .frame(height: 400)
            .onAppear { themeRaw = ReaderTheme.resolved(themeRaw).rawValue }
            FontFamilyPicker(label: "Typeface", selection: $typefaceRaw)
            LabeledContent("Text size") {
                HStack {
                    Slider(value: $fontSize, in: 15...32, step: 1)
                        .frame(width: 180)
                        .accessibilityLabel("Text size")
                        .accessibilityValue("\(Int(fontSize)) points")
                    Text("\(Int(fontSize)) pt")
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
            }
            LabeledContent("Line spacing") {
                Slider(value: $lineSpacing, in: 2...16, step: 1)
                    .frame(width: 220)
                    .accessibilityLabel("Line spacing")
                    .accessibilityValue("\(Int(lineSpacing)) points")
            }
            LabeledContent("Column width") {
                Slider(value: $columnWidth, in: 560...980, step: 20)
                    .frame(width: 220)
                    .accessibilityLabel("Column width")
                    .accessibilityValue("\(Int(columnWidth)) points")
            }
        }
        .padding(20)
        .frame(width: 430)
    }
}

struct ReaderThemePicker: View {
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(ReaderTheme.Family.allCases) { family in
                VStack(alignment: .leading, spacing: 6) {
                    Text(family.rawValue).font(.caption).foregroundStyle(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                        ForEach(ReaderTheme.allCases.filter { $0.family == family }) { theme in
                            Button { selection = theme.rawValue } label: {
                                VStack(spacing: 3) {
                                    HStack(spacing: 3) {
                                        Text("Aa أب").font(.system(size: 16, design: .serif))
                                        if ReaderTheme.resolved(selection) == theme {
                                            Image(systemName: "checkmark").font(.caption2.bold())
                                        }
                                    }
                                    Text(theme.title).font(.caption)
                                }
                                .frame(maxWidth: .infinity).frame(height: 47)
                                .foregroundStyle(theme.foreground)
                                .background { ReaderBackground(theme: theme).clipShape(RoundedRectangle(cornerRadius: 6)) }
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(theme.foreground.opacity(ReaderTheme.resolved(selection) == theme ? 0.8 : 0.2), lineWidth: ReaderTheme.resolved(selection) == theme ? 2 : 1)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("\(theme.title) — \(theme.finishDescription)")
                            .accessibilityLabel("\(theme.title) reading theme, \(theme.finishDescription)")
                            .accessibilityValue(ReaderTheme.resolved(selection) == theme ? "Selected" : "")
                            .accessibilityAddTraits(ReaderTheme.resolved(selection) == theme ? .isSelected : [])
                        }
                    }
                }
            }
        }
    }
}
