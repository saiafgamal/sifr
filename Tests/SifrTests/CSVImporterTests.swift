import Foundation
import Testing
@testable import Sifr

struct CSVImporterTests {
    @Test func parsesQuotedCommasAndNewlines() throws {
        let csv = "URL,Title,Selection,Folder,Timestamp,Tags\r\n\"https://example.com/a\",\"A title, with comma\",\"line one\nline two\",Unread,1700000000,\"[\"\"seo\"\",\"\"arabic\"\"]\"\r\n"
        let rows = CSVImporter().parse(csv)
        #expect(rows.count == 2)
        #expect(rows[1][1] == "A title, with comma")
        #expect(rows[1][2] == "line one\nline two")
    }

    @Test func importsInstapaperShape() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("csv")
        try "URL,Title,Selection,Folder,Timestamp,Tags\nhttps://example.com,Example,,Unread,1700000000,[]\n".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let records = try CSVImporter().readInstapaperExport(at: file)
        #expect(records.count == 1)
        #expect(records.first?.title == "Example")
        #expect(records.first?.folder == "Unread")
    }

}
