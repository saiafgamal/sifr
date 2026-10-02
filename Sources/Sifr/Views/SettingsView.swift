import AVFoundation
import SwiftUI

struct SettingsView: View {
    @AppStorage("reader.theme") private var themeRaw = ReaderTheme.charcoal.rawValue
    @AppStorage("reader.typeface") private var typefaceRaw = ReaderTypeface.systemSerif.rawValue
    @AppStorage("reader.fontSize") private var fontSize = 20.0
    @AppStorage("reader.lineSpacing") private var lineSpacing = 8.0
    @AppStorage("reader.columnWidth") private var columnWidth = 760.0
    @AppStorage("reader.autoArchiveCompleted") private var autoArchiveCompleted = false
    @AppStorage("reader.speechRate") private var speechRate = Double(AVSpeechUtteranceDefaultSpeechRate)

    var body: some View {
        TabView {
            Form {
                Section("Reading") {
                    Picker("Default theme", selection: $themeRaw) {
                        ForEach(ReaderTheme.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .onAppear { themeRaw = ReaderTheme.resolved(themeRaw).rawValue }
                    FontFamilyPicker(label: "Typeface", selection: $typefaceRaw)
                    Slider(value: $fontSize, in: 15...32, step: 1) { Text("Text size") } minimumValueLabel: { Text("A").font(.caption) } maximumValueLabel: { Text("A").font(.title3) }
                    Slider(value: $lineSpacing, in: 2...16, step: 1) { Text("Line spacing") }
                    Slider(value: $columnWidth, in: 560...980, step: 20) { Text("Column width") }
                    Slider(value: $speechRate, in: 0.35...0.58, step: 0.01) { Text("Read-aloud speed") }
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Reader", systemImage: "textformat") }

            Form {
                Section("Completion") {
                    Toggle("Archive articles when marked read", isOn: $autoArchiveCompleted)
                    Text("Completion and archive are separate by default, so finished articles remain easy to revisit.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Local storage") {
                    LabeledContent("Library") { Text("~/Library/Application Support/Sifr") }
                    Text("Your reader copies, documents, metadata, tags, notes, highlights, and progress stay on this Mac. A .sifrbackup export includes local documents.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Library", systemImage: "externaldrive") }
        }
        .frame(width: 560, height: 390)
        .scenePadding()
    }
}
