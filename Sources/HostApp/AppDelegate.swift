import AppKit
import FinderNewFileCore
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "com.findernewfile.app", category: "HostApp")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let bundledTemplates = Bundle.main.resourceURL?
            .appendingPathComponent("Templates", isDirectory: true)
        let repository = TemplateRepository(bundledTemplatesDirectory: bundledTemplates)

        let forceReseed = CommandLine.arguments.contains("--reseed")

        do {
            let seeded = try repository.seedDefaultTemplatesIfNeeded(onlyWhenEmpty: !forceReseed)
            if seeded > 0 {
                logger.info("Seeded \(seeded) default template(s) into \(repository.userTemplatesDirectory.path, privacy: .public)")
            }
        } catch {
            logger.error("Failed to seed default templates: \(error.localizedDescription, privacy: .public)")
        }

        if CommandLine.arguments.contains("--seed-only") || forceReseed {
            NSApp.terminate(nil)
            return
        }

        presentSetupDialog(templatesDirectory: repository.userTemplatesDirectory)
        NSApp.terminate(nil)
    }

    private func presentSetupDialog(templatesDirectory: URL) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "FinderNewFile is Ready"
        alert.informativeText = """
        Right-click inside any Finder folder and choose "New File" to create documents instantly.

        Templates folder:
        \(templatesDirectory.path)

        If "New File" does not appear yet, enable FinderNewFileExtension in System Settings → Extensions → Added Extensions (or Login Items & Extensions → Finder Extensions).
        """

        alert.addButton(withTitle: "Done")
        alert.addButton(withTitle: "Open Templates Folder")
        alert.addButton(withTitle: "Open Extension Settings")

        let response = alert.runModal()
        switch response {
        case .alertSecondButtonReturn:
            NSWorkspace.shared.open(templatesDirectory)
        case .alertThirdButtonReturn:
            openExtensionSettings()
        default:
            break
        }
    }

    private func openExtensionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
    }
}
