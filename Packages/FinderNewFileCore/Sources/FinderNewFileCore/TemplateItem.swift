import Foundation

/// Represents a single file template that can be instantiated from the Finder context menu.
public struct TemplateItem: Sendable, Hashable, Equatable {
    /// Absolute file URL of the template on disk.
    public let url: URL

    /// Human-readable menu label derived from the template filename (without extension).
    public let displayName: String

    /// File extension without leading dot (empty string if extensionless).
    public let fileExtension: String

    /// Base name used when creating a new file (e.g. "New Word Document").
    public let defaultBaseName: String

    public init(
        url: URL,
        displayName: String,
        fileExtension: String,
        defaultBaseName: String
    ) {
        self.url = url
        self.displayName = displayName
        self.fileExtension = fileExtension
        self.defaultBaseName = defaultBaseName
    }

    public init(url: URL) {
        let ext = url.pathExtension
        let stem = ext.isEmpty
            ? url.lastPathComponent
            : url.deletingPathExtension().lastPathComponent
        let cleanDisplayName = stem.isEmpty ? url.lastPathComponent : stem
        let baseName: String
        if cleanDisplayName.lowercased().hasPrefix("new ") {
            baseName = cleanDisplayName
        } else {
            baseName = "New \(cleanDisplayName)"
        }

        self.init(
            url: url,
            displayName: cleanDisplayName,
            fileExtension: ext,
            defaultBaseName: baseName
        )
    }
}
