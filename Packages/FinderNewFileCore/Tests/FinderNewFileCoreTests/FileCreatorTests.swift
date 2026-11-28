import Foundation
import XCTest
@testable import FinderNewFileCore

final class FileCreatorTests: XCTestCase {
    private var tempRoot: URL!
    private var templateURL: URL!
    private var targetDir: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileCreatorTests-\(UUID().uuidString)", isDirectory: true)
        targetDir = tempRoot.appendingPathComponent("Target", isDirectory: true)
        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)

        templateURL = tempRoot.appendingPathComponent("Word Document.docx")
        try Data("sample-template-bytes".utf8).write(to: templateURL)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            // Ensure read-only directories are restored before cleanup
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: targetDir.path)
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testCreateFileCopiesContentsAndIncrementsOnCollisions() throws {
        let creator = FileCreator()
        let template = TemplateItem(url: templateURL)

        let first = try creator.createFile(from: template, in: targetDir)
        XCTAssertEqual(first.lastPathComponent, "New Word Document.docx")
        XCTAssertEqual(try Data(contentsOf: first), Data("sample-template-bytes".utf8))

        // Modify first file to prove subsequent creation never overwrites it
        try Data("user-edited".utf8).write(to: first)

        let second = try creator.createFile(from: template, in: targetDir)
        XCTAssertEqual(second.lastPathComponent, "New Word Document 2.docx")
        XCTAssertEqual(try Data(contentsOf: second), Data("sample-template-bytes".utf8))
        XCTAssertEqual(try Data(contentsOf: first), Data("user-edited".utf8))

        let third = try creator.createFile(from: template, in: targetDir)
        XCTAssertEqual(third.lastPathComponent, "New Word Document 3.docx")
    }

    func testCreateFileFailsGracefullyForMissingTemplate() {
        let creator = FileCreator()
        let missing = TemplateItem(url: tempRoot.appendingPathComponent("DoesNotExist.txt"))

        XCTAssertThrowsError(try creator.createFile(from: missing, in: targetDir)) { error in
            XCTAssertEqual(error as? FileCreatorError, .templateNotFound(missing.url))
        }
    }

    func testCreateFileFailsGracefullyForReadOnlyDirectory() throws {
        let readOnlyDir = tempRoot.appendingPathComponent("ReadOnly", isDirectory: true)
        try FileManager.default.createDirectory(at: readOnlyDir, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: readOnlyDir.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: readOnlyDir.path)
        }

        let creator = FileCreator()
        let template = TemplateItem(url: templateURL)

        XCTAssertThrowsError(try creator.createFile(from: template, in: readOnlyDir)) { error in
            XCTAssertEqual(error as? FileCreatorError, .destinationNotWritable(readOnlyDir))
        }
    }

    func testCreateFileFailsWhenDestinationIsNotADirectory() throws {
        let fileAsDir = tempRoot.appendingPathComponent("NotADir.txt")
        try Data().write(to: fileAsDir)

        let creator = FileCreator()
        let template = TemplateItem(url: templateURL)

        XCTAssertThrowsError(try creator.createFile(from: template, in: fileAsDir)) { error in
            XCTAssertEqual(error as? FileCreatorError, .destinationNotDirectory(fileAsDir))
        }
    }

    func testCreateFileSkipsBrokenSymlinkWithoutOverwriting() throws {
        let brokenLink = targetDir.appendingPathComponent("New Word Document.docx")
        try FileManager.default.createSymbolicLink(
            atPath: brokenLink.path,
            withDestinationPath: "/nonexistent/target.docx"
        )

        let creator = FileCreator()
        let template = TemplateItem(url: templateURL)

        let created = try creator.createFile(from: template, in: targetDir)
        XCTAssertEqual(created.lastPathComponent, "New Word Document 2.docx")
        XCTAssertEqual(try Data(contentsOf: created), Data("sample-template-bytes".utf8))
        XCTAssertTrue(FileNameGenerator.pathExists(brokenLink.path))
    }

    func testConcurrentCreateFileProducesUniqueNonOverwritingFiles() async throws {
        let creator = FileCreator()
        let template = TemplateItem(url: templateURL)
        let destination = targetDir!
        let count = 20

        let createdURLs = try await withThrowingTaskGroup(of: URL.self) { group in
            for _ in 0..<count {
                group.addTask {
                    try creator.createFile(from: template, in: destination)
                }
            }
            var urls: [URL] = []
            for try await url in group {
                urls.append(url)
            }
            return urls
        }

        XCTAssertEqual(createdURLs.count, count)
        XCTAssertEqual(Set(createdURLs.map(\.lastPathComponent)).count, count)
        for url in createdURLs {
            XCTAssertEqual(try Data(contentsOf: url), Data("sample-template-bytes".utf8))
        }
    }
}
