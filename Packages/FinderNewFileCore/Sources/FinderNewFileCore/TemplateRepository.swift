import Darwin
import Foundation

/// Discovers, sorts, and seeds file templates from the user's Application Support folder.
public struct TemplateRepository: Sendable {
    /// Preferred ordering for the built-in default templates.
    public static let builtInPreferredOrder: [String] = [
        "Word Document.docx",
        "PowerPoint Presentation.pptx",
        "Excel Workbook.xlsx",
        "Markdown Document.md",
        "Text Document.txt",
    ]

    public let userTemplatesDirectory: URL
    public let bundledTemplatesDirectory: URL?

    public init(
        userTemplatesDirectory: URL = TemplateRepository.defaultUserTemplatesDirectory(),
        bundledTemplatesDirectory: URL? = nil
    ) {
        self.userTemplatesDirectory = userTemplatesDirectory
        self.bundledTemplatesDirectory = bundledTemplatesDirectory
    }

    /// Returns the real user's `~/Library/Application Support/FinderNewFile/Templates`,
    /// bypassing sandbox container redirection so the Host App and Finder Sync Extension
    /// share the exact same templates directory.
    public static func defaultUserTemplatesDirectory() -> URL {
        let homeURL: URL
        if let pw = getpwuid(getuid()), let homeDir = pw.pointee.pw_dir {
            homeURL = URL(fileURLWithPath: String(cString: homeDir), isDirectory: true)
        } else {
            homeURL = FileManager.default.homeDirectoryForCurrentUser
        }

        return homeURL
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("FinderNewFile", isDirectory: true)
            .appendingPathComponent("Templates", isDirectory: true)
    }

    /// Creates the user templates directory if it does not yet exist.
    public func ensureUserTemplatesDirectoryExists() throws {
        try FileManager.default.createDirectory(
            at: userTemplatesDirectory,
            withIntermediateDirectories: true
        )
    }

    /// Copies missing built-in templates into `userTemplatesDirectory`.
    /// Never overwrites existing files.
    /// - Parameter onlyWhenEmpty: When `true`, skips seeding if the user directory already contains at least one visible file.
    /// - Returns: The number of template files copied.
    @discardableResult
    public func seedDefaultTemplatesIfNeeded(onlyWhenEmpty: Bool = false) throws -> Int {
        try ensureUserTemplatesDirectoryExists()

        guard let bundledDir = bundledTemplatesDirectory else {
            return 0
        }

        let fm = FileManager.default
        guard fm.fileExists(atPath: bundledDir.path) else {
            return 0
        }

        if onlyWhenEmpty && !listVisibleFiles(in: userTemplatesDirectory).isEmpty {
            return 0
        }

        let bundledFiles = listVisibleFiles(in: bundledDir)
        var copiedCount = 0

        for sourceURL in bundledFiles {
            let destinationURL = userTemplatesDirectory.appendingPathComponent(
                sourceURL.lastPathComponent,
                isDirectory: false
            )
            if !fm.fileExists(atPath: destinationURL.path) {
                do {
                    try fm.copyItem(at: sourceURL, to: destinationURL)
                    copiedCount += 1
                } catch let error as CocoaError where error.code == .fileWriteFileExists {
                    // Another process seeded this file concurrently; preserve existing file.
                    continue
                }
            }
        }

        return copiedCount
    }

    /// Loads available templates from the user directory, auto-seeding if empty and falling back to bundled templates if needed.
    public func loadTemplates(autoSeedIfEmpty: Bool = true) -> [TemplateItem] {
        if autoSeedIfEmpty {
            _ = try? seedDefaultTemplatesIfNeeded(onlyWhenEmpty: true)
        }

        var files = listVisibleFiles(in: userTemplatesDirectory)
        if files.isEmpty, let bundledDir = bundledTemplatesDirectory {
            files = listVisibleFiles(in: bundledDir)
        }

        let items = files.map(TemplateItem.init(url:))
        return sortTemplates(items)
    }

    // MARK: - Helpers

    private func listVisibleFiles(in directory: URL) -> [URL] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isHiddenKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else {
            return []
        }

        return entries.filter { url in
            let name = url.lastPathComponent
            guard !name.hasPrefix(".") else { return false }

            let resolvedURL = url.resolvingSymlinksInPath()
            let values = try? resolvedURL.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
            if values?.isDirectory == true {
                return false
            }
            return values?.isRegularFile ?? false
        }
    }

    private func sortTemplates(_ items: [TemplateItem]) -> [TemplateItem] {
        let orderIndex: [String: Int] = Dictionary(
            uniqueKeysWithValues: Self.builtInPreferredOrder.enumerated().map { ($1.lowercased(), $0) }
        )

        return items.sorted { lhs, rhs in
            let lhsName = lhs.url.lastPathComponent.lowercased()
            let rhsName = rhs.url.lastPathComponent.lowercased()
            let lhsRank = orderIndex[lhsName]
            let rhsRank = orderIndex[rhsName]

            switch (lhsRank, rhsRank) {
            case let (l?, r?):
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                let cmp = lhs.displayName.localizedStandardCompare(rhs.displayName)
                if cmp != .orderedSame {
                    return cmp == .orderedAscending
                }
                return lhs.fileExtension.localizedStandardCompare(rhs.fileExtension) == .orderedAscending
            }
        }
    }
}
