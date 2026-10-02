import SwiftUI

struct FontFamilyPicker: View {
    let label: String
    @Binding var selection: String
    @State private var isPresented = false

    private var selectedTypeface: ReaderTypeface { ReaderTypeface(rawValue: selection) }

    var body: some View {
        LabeledContent(label) {
            Button {
                isPresented = true
            } label: {
                HStack(spacing: 8) {
                    Text(selectedTypeface.title)
                        .font(selectedTypeface.font(size: 13))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: 170, alignment: .leading)
            }
            .buttonStyle(.bordered)
        }
        .sheet(isPresented: $isPresented) {
            FontFamilyBrowser(selection: $selection)
        }
    }
}

private struct FontFamilyBrowser: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var options: [ReaderTypeface] {
        let all = ReaderTypeface.installedOptions
        guard !searchText.isEmpty else { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Choose a Typeface").font(.title3.bold())
                    Text("Every installed font family on this Mac is available.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(18)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search installed fonts", text: $searchText)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(.quaternary.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 18)
            .padding(.bottom, 12)

            Divider()

            List(options, selection: $selection) { typeface in
                Button {
                    selection = typeface.rawValue
                } label: {
                    HStack(spacing: 12) {
                        Text("Aa أب")
                            .font(typeface.font(size: 17))
                            .frame(width: 82, alignment: .leading)
                        Text(typeface.title)
                            .font(typeface.font(size: 14))
                            .lineLimit(1)
                        Spacer()
                        if selection == typeface.rawValue {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                    }
                    .contentShape(Rectangle())
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
                .tag(typeface.rawValue)
            }
            .overlay {
                if options.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
        }
        .frame(width: 470, height: 560)
    }
}
