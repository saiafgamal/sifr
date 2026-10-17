import Foundation

struct InstapaperRecord: Sendable {
    let url: URL
    let title: String
    let selection: String
    let folder: String
    let timestamp: Date
    let tags: [String]
}

enum CSVImportError: LocalizedError {
    case unreadable
    case missingColumns

    var errorDescription: String? {
        switch self {
        case .unreadable: "The export could not be read as UTF-8 CSV."
        case .missingColumns: "This file does not contain the expected Instapaper columns."
        }
    }
}

struct CSVImporter {
    func readInstapaperExport(at url: URL, limit: Int? = nil) throws -> [InstapaperRecord] {
        guard let source = String(data: try Data(contentsOf: url), encoding: .utf8) else {
            throw CSVImportError.unreadable
        }
        let rows = parse(source.replacingOccurrences(of: "\u{FEFF}", with: ""))
        guard let header = rows.first else { return [] }
        let keys = Dictionary(header.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        guard let urlIndex = keys["URL"], let titleIndex = keys["Title"] else {
            throw CSVImportError.missingColumns
        }

        let records = rows.dropFirst().compactMap { row -> InstapaperRecord? in
            func field(_ name: String) -> String {
                guard let index = keys[name], row.indices.contains(index) else { return "" }
                return row[index]
            }
            guard row.indices.contains(urlIndex), row.indices.contains(titleIndex),
                  let articleURL = URL(string: row[urlIndex]), !row[titleIndex].isEmpty else { return nil }
            return InstapaperRecord(
                url: articleURL,
                title: row[titleIndex],
                selection: field("Selection"),
                folder: field("Folder").isEmpty ? "Unread" : field("Folder"),
                timestamp: Date(timeIntervalSince1970: TimeInterval(field("Timestamp")) ?? Date().timeIntervalSince1970),
                tags: parseTags(field("Tags"))
            )
        }
        return limit.map { Array(records.prefix($0)) } ?? records
    }

    func parse(_ source: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        let characters = Array(source)
        var index = 0

        while index < characters.count {
            let character = characters[index]
            if character == "\"" {
                if quoted, index + 1 < characters.count, characters[index + 1] == "\"" {
                    field.append("\"")
                    index += 1
                } else {
                    quoted.toggle()
                }
            } else if character == "," && !quoted {
                row.append(field)
                field = ""
            } else if character.isNewline && !quoted {
                row.append(field)
                if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
                row = []
                field = ""
            } else {
                field.append(character)
            }
            index += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }

    private func parseTags(_ raw: String) -> [String] {
        if let data = raw.data(using: .utf8),
           let tags = try? JSONDecoder().decode([String].self, from: data) {
            return tags
        }
        return raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
