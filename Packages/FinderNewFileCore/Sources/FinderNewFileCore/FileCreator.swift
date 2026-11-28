import Darwin
import Foundation

public enum FileCreatorError: Error, LocalizedError, Sendable, Equatable {
    case templateNotFound(URL)
    case destinationNotDirectory(URL)
    case destinationNotWritable(URL)
    case exhaustedNameAttempts
    case creationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .templateNotFound(let url):
            return "Template file not found: \(url.path)"
        case .destinationNotDirectory(let url):
            return "Destination is not a directory: \(url.path)"
        case .destinationNotWritable(let url):
            return "Destination folder is not writable: \(url.path)"
        case .exhaustedNameAttempts:
            return "Unable to find a unique filename after maximum attempts."
        case .creationFailed(let message):
            return "Failed to create file: \(message)"
        }
    }
}

/// Creates new files from templates safely without ever overwriting existing files.
public struct FileCreator: Sendable {
    public init() {}

    /// Creates a new file in `directory` by streaming the contents of `template`.
    /// Uses `O_CREAT | O_EXCL | O_CLOEXEC` and `fcopyfile` so concurrent or colliding writes
    /// never overwrite existing files and large templates do not spike memory.
    @discardableResult
    public func createFile(
        from template: TemplateItem,
        in directory: URL,
        maxAttempts: Int = 1_000
    ) throws -> URL {
        let fm = FileManager.default

        guard fm.fileExists(atPath: template.url.path) else {
            throw FileCreatorError.templateNotFound(template.url)
        }

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: directory.path, isDirectory: &isDir), isDir.boolValue else {
            throw FileCreatorError.destinationNotDirectory(directory)
        }

        guard fm.isWritableFile(atPath: directory.path) else {
            throw FileCreatorError.destinationNotWritable(directory)
        }

        let srcFd = Darwin.open(template.url.path, O_RDONLY | O_CLOEXEC)
        guard srcFd != -1 else {
            let err = errno
            if err == ENOENT {
                throw FileCreatorError.templateNotFound(template.url)
            }
            throw FileCreatorError.creationFailed(String(cString: strerror(err)))
        }
        defer { _ = Darwin.close(srcFd) }

        var nextIndex = 1
        var attempts = 0
        while attempts < maxAttempts {
            attempts += 1

            guard let candidate = FileNameGenerator.nextAvailableURL(
                in: directory,
                baseName: template.defaultBaseName,
                fileExtension: template.fileExtension,
                startingAt: nextIndex
            ) else {
                throw FileCreatorError.exhaustedNameAttempts
            }

            let dstFd = Darwin.open(
                candidate.url.path,
                O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC,
                0o644
            )
            if dstFd == -1 {
                let err = errno
                if err == EEXIST {
                    nextIndex = candidate.index + 1
                    continue
                }
                if err == EACCES || err == EROFS || err == EPERM {
                    throw FileCreatorError.destinationNotWritable(directory)
                }
                throw FileCreatorError.creationFailed(String(cString: strerror(err)))
            }

            if Darwin.lseek(srcFd, 0, SEEK_SET) == -1 {
                let err = errno
                _ = Darwin.close(dstFd)
                _ = Darwin.unlink(candidate.url.path)
                throw FileCreatorError.creationFailed(String(cString: strerror(err)))
            }

            let copyStatus = Darwin.fcopyfile(srcFd, dstFd, nil, copyfile_flags_t(COPYFILE_DATA))
            if copyStatus != 0 {
                let err = errno
                _ = Darwin.close(dstFd)
                _ = Darwin.unlink(candidate.url.path)
                throw FileCreatorError.creationFailed(String(cString: strerror(err)))
            }

            if Darwin.close(dstFd) != 0 {
                let err = errno
                _ = Darwin.unlink(candidate.url.path)
                throw FileCreatorError.creationFailed(String(cString: strerror(err)))
            }

            return candidate.url
        }

        throw FileCreatorError.exhaustedNameAttempts
    }
}
