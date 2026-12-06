import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        var accepted = false
        for url in urls {
            accepted = IncomingSaveRouter.shared.enqueue(deepLink: url) || accepted
        }
        if accepted { application.activate(ignoringOtherApps: true) }
    }

    @objc func saveToSifr(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        let sharedValue = pasteboard.string(forType: .URL)
            ?? pasteboard.string(forType: .string)
        guard let sharedValue,
              IncomingSaveRouter.shared.enqueue(sharedText: sharedValue)
        else {
            error.pointee = "Sifr could not find a web link in the selected content."
            return
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct SifrApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = LibraryStore()

    var body: some Scene {
        // A single-instance scene: WindowGroup opens another window for every
        // incoming sifr:// link, share or service call.
        Window("Sifr", id: "library") {
            ContentView(store: store)
                .frame(minWidth: 980, minHeight: 650)
        }
        .defaultSize(width: 1380, height: 860)
        .commands {
            SifrCommands()
            SidebarCommands()
        }

        Settings {
            SettingsView()
        }
    }
}

struct SifrCommands: Commands {
    @FocusedValue(\.selectedArticleID) private var selectedArticleID: Article.ID?

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Save Article…") { NotificationCenter.default.post(name: .sifrAddArticle, object: nil) }
                .keyboardShortcut("n")
            Button("Import Instapaper Export…") { NotificationCenter.default.post(name: .sifrImport, object: nil) }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            Divider()
            Button("Export Library Backup…") { NotificationCenter.default.post(name: .sifrExportBackup, object: nil) }
            Button("Restore Library Backup…") { NotificationCenter.default.post(name: .sifrRestoreBackup, object: nil) }
            Divider()
            Button("Empty Trash…") { NotificationCenter.default.post(name: .sifrEmptyTrash, object: nil) }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
        }
        CommandGroup(after: .textEditing) {
            Button("Search Library…") { NotificationCenter.default.post(name: .sifrSearchLibrary, object: nil) }
                .keyboardShortcut("f", modifiers: [.command, .option])
        }
        CommandMenu("Article") {
            Button("Find in article…") { NotificationCenter.default.post(name: .sifrFindArticle, object: nil) }
                .keyboardShortcut("f")
                .disabled(selectedArticleID == nil)
            Divider()
            Button("Mark Read / Unread") { NotificationCenter.default.post(name: .sifrMarkComplete, object: nil) }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(selectedArticleID == nil)
            Button("Favorite / Unfavorite") { NotificationCenter.default.post(name: .sifrToggleFavorite, object: nil) }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(selectedArticleID == nil)
            Button("Archive / Move to Library") { NotificationCenter.default.post(name: .sifrToggleArchive, object: nil) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(selectedArticleID == nil)
            Button("Toggle Notes & Highlights") { NotificationCenter.default.post(name: .sifrToggleInspector, object: nil) }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(selectedArticleID == nil)
            Divider()
            Button("Previous Article") { NotificationCenter.default.post(name: .sifrSelectPrevious, object: nil) }
                .keyboardShortcut(.upArrow, modifiers: [.option])
            Button("Next Article") { NotificationCenter.default.post(name: .sifrSelectNext, object: nil) }
                .keyboardShortcut(.downArrow, modifiers: [.option])
        }
    }
}
