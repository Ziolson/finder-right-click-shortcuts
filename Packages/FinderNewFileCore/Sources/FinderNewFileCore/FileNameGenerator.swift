import Darwin
import Foundation

/// Generates collision-free filenames inside a target directory.
public struct FileNameGenerator: Sendable {
    public static let defaultMaxSearchCount = 10_000

    public init() {}

    /// Builds a candidate filename for a given 1-based collision index.
    /// - Index 1: `<baseName>.<ext>` (or `<baseName>` if extension is empty).
    /// - Index N >= 2: `<baseName> <N>.<ext>` (or `<baseName> <N>` if extension is empty).
    public static func candidateFileName(
        baseName: String,
        fileExtension: String,
        index: Int
    ) -> String {
        let stem = index <= 1 ? baseName : "\(baseName) \(index)"
        if fileExtension.isEmpty {
            return stem
        }
        return "\(stem).\(fileExtension)"
    }

    /// Returns `true` if any directory entry exists at `path`, including broken symlinks.
    public static func pathExists(_ path: String) -> Bool {
        var statBuf = stat()
        return Darwin.lstat(path, &statBuf) == 0
    }

    /// Returns the first non-existent URL and its 1-based collision index in `directory`,
    /// searching at most `maxSearchCount` sequential candidates from `startIndex`.
    public static func nextAvailableURL(
        in directory: URL,
        baseName: String,
        fileExtension: String,
        startingAt startIndex: Int = 1,
        maxSearchCount: Int = defaultMaxSearchCount
    ) -> (url: URL, index: Int)? {
        guard maxSearchCount > 0 else { return nil }
        let start = max(1, startIndex)
        let upperBound = start.addingReportingOverflow(maxSearchCount - 1)
        let end = upperBound.overflow ? Int.max : upperBound.partialValue

        for index in start...end {
            let name = candidateFileName(
                baseName: baseName,
                fileExtension: fileExtension,
                index: index
            )
            let candidate = directory.appendingPathComponent(name, isDirectory: false)
            if !pathExists(candidate.path) {
                return (candidate, index)
            }
        }

        return nil
    }
}
