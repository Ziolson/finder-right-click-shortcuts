import AppKit
import FinderNewFileCore
import FinderSync
import UniformTypeIdentifiers
import os

final class FinderSync: FIFinderSync {
    private let logger = Logger(
        subsystem: "com.findernewfile.app.extension",
        category: "FinderSync"
    )
    private let repository: TemplateRepository
    private let fileCreator = FileCreator()
    private let menuTemplatesLock = OSAllocatedUnfairLock<[Int: TemplateItem]>(initialState: [:])

    private static let templateTagOffset = 1000

    override init() {
        self.repository = TemplateRepository(
            bundledTemplatesDirectory: Self.resolveBundledTemplatesDirectory()
        )
        super.init()

        var monitoredDirectories: Set<URL> = [URL(fileURLWithPath: "/", isDirectory: true)]
        let volumesURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)
        if FileManager.default.fileExists(atPath: volumesURL.path) {
            monitoredDirectories.insert(volumesURL)
        }
        FIFinderSyncController.default().directoryURLs = monitoredDirectories

        logger.info("FinderNewFileExtension initialized; monitoring \(monitoredDirectories.count) root(s)")
    }

    // MARK: - Context Menu

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        switch menuKind {
        case .contextualMenuForContainer, .contextualMenuForItems:
            break
        default:
            return nil
        }

        let templates = repository.loadTemplates(autoSeedIfEmpty: true)
        var tagMap: [Int: TemplateItem] = [:]

        let submenu = NSMenu(title: "New File")
        for (index, template) in templates.enumerated() {
            let tag = Self.templateTagOffset + index
            tagMap[tag] = template

            let item = NSMenuItem(
                title: template.displayName,
                action: #selector(createNewFile(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = tag
            item.image = fileIcon(for: template)
            submenu.addItem(item)
        }

        let snapshot = tagMap
        menuTemplatesLock.withLock { state in
            state = snapshot
        }

        if !templates.isEmpty {
            submenu.addItem(NSMenuItem.separator())
        }

        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)

        let openFolderItem = NSMenuItem(
            title: "Open Templates Folder…",
            action: #selector(openTemplatesFolder(_:)),
            keyEquivalent: ""
        )
        openFolderItem.target = self
        openFolderItem.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)?
            .withSymbolConfiguration(symbolConfig)
        submenu.addItem(openFolderItem)

        let rootMenu = NSMenu(title: "")
        let newFileItem = NSMenuItem(title: "New File", action: nil, keyEquivalent: "")
        newFileItem.submenu = submenu
        newFileItem.image = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: nil)?
            .withSymbolConfiguration(symbolConfig)
        rootMenu.addItem(newFileItem)

        return rootMenu
    }

    // MARK: - Actions

    @objc private func createNewFile(_ sender: NSMenuItem) {
        let tag = sender.tag
        let template = menuTemplatesLock.withLock { state in
            state[tag]
        }

        guard let template else {
            logger.error("No template found for menu item tag \(tag)")
            return
        }

        let controller = FIFinderSyncController.default()
        guard let targetDirectory = controller.targetedURL()
            ?? controller.selectedItemURLs()?.first?.deletingLastPathComponent()
        else {
            logger.error("Unable to determine targeted Finder directory")
            return
        }

        let creator = self.fileCreator
        let logger = self.logger
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let createdURL = try creator.createFile(from: template, in: targetDirectory)
                logger.info("Created file at \(createdURL.path, privacy: .public)")
                DispatchQueue.main.async {
                    NSWorkspace.shared.activateFileViewerSelecting([createdURL])
                }
            } catch {
                logger.error("Failed to create file in \(targetDirectory.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    @objc private func openTemplatesFolder(_ sender: NSMenuItem) {
        do {
            try repository.ensureUserTemplatesDirectoryExists()
        } catch {
            logger.error("Failed to ensure templates directory: \(error.localizedDescription, privacy: .public)")
        }
        NSWorkspace.shared.open(repository.userTemplatesDirectory)
    }

    // MARK: - Helpers

    private func fileIcon(for template: TemplateItem) -> NSImage {
        let image: NSImage
        if !template.fileExtension.isEmpty,
           let utType = UTType(filenameExtension: template.fileExtension) {
            image = NSWorkspace.shared.icon(for: utType)
        } else {
            image = NSWorkspace.shared.icon(forFile: template.url.path)
        }
        let sized = image.copy() as? NSImage ?? image
        sized.size = NSSize(width: 16, height: 16)
        return sized
    }

    private static func resolveBundledTemplatesDirectory() -> URL? {
        let extensionBundle = Bundle(for: FinderSync.self)
        let fm = FileManager.default

        if let extensionTemplates = extensionBundle.resourceURL?
            .appendingPathComponent("Templates", isDirectory: true),
           fm.fileExists(atPath: extensionTemplates.path) {
            return extensionTemplates
        }

        // Fallback to enclosing host app: FinderNewFile.app/Contents/PlugIns/FinderNewFileExtension.appex
        // -> FinderNewFile.app/Contents/Resources/Templates
        let hostAppTemplates = extensionBundle.bundleURL
            .deletingLastPathComponent() // PlugIns
            .deletingLastPathComponent() // Contents
            .appendingPathComponent("Resources/Templates", isDirectory: true)
        if fm.fileExists(atPath: hostAppTemplates.path) {
            return hostAppTemplates
        }

        return nil
    }
}
