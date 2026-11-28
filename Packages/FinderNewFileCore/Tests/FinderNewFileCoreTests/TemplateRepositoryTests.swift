import Foundation
import XCTest
@testable import FinderNewFileCore

final class TemplateRepositoryTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("FinderNewFileTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testDiscoveryIgnoresHiddenFilesAndDirectories() throws {
        let userDir = tempRoot.appendingPathComponent("UserTemplates", isDirectory: true)
        try FileManager.default.createDirectory(at: userDir, withIntermediateDirectories: true)

        try Data("hello".utf8).write(to: userDir.appendingPathComponent("Notes.txt"))
        try Data("hidden".utf8).write(to: userDir.appendingPathComponent(".DS_Store"))
        try Data("hidden2".utf8).write(to: userDir.appendingPathComponent(".secret.md"))
        try FileManager.default.createDirectory(
            at: userDir.appendingPathComponent("Subfolder", isDirectory: true),
            withIntermediateDirectories: true
        )

        let repo = TemplateRepository(userTemplatesDirectory: userDir, bundledTemplatesDirectory: nil)
        let items = repo.loadTemplates(autoSeedIfEmpty: false)

        XCTAssertEqual(items.map(\.displayName), ["Notes"])
        XCTAssertEqual(items.map(\.fileExtension), ["txt"])
    }

    func testSortingPlacesBuiltInsFirstThenCustomAlphabetically() throws {
        let userDir = tempRoot.appendingPathComponent("UserTemplates", isDirectory: true)
        try FileManager.default.createDirectory(at: userDir, withIntermediateDirectories: true)

        let files = [
            "Zebra.txt",
            "Text Document.txt",
            "Alpha.py",
            "Word Document.docx",
            "Markdown Document.md",
            "Excel Workbook.xlsx",
            "PowerPoint Presentation.pptx",
            "Invoice.docx",
        ]
        for file in files {
            try Data().write(to: userDir.appendingPathComponent(file))
        }

        let repo = TemplateRepository(userTemplatesDirectory: userDir, bundledTemplatesDirectory: nil)
        let items = repo.loadTemplates(autoSeedIfEmpty: false)

        XCTAssertEqual(
            items.map { $0.url.lastPathComponent },
            [
                "Word Document.docx",
                "PowerPoint Presentation.pptx",
                "Excel Workbook.xlsx",
                "Markdown Document.md",
                "Text Document.txt",
                "Alpha.py",
                "Invoice.docx",
                "Zebra.txt",
            ]
        )
    }

    func testSeedingDoesNotOverwriteUserModifiedTemplates() throws {
        let bundledDir = tempRoot.appendingPathComponent("Bundled", isDirectory: true)
        let userDir = tempRoot.appendingPathComponent("User", isDirectory: true)
        try FileManager.default.createDirectory(at: bundledDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: userDir, withIntermediateDirectories: true)

        try Data("default-md".utf8).write(to: bundledDir.appendingPathComponent("Markdown Document.md"))
        try Data("default-txt".utf8).write(to: bundledDir.appendingPathComponent("Text Document.txt"))

        // Pre-populate user's modified Text Document.txt
        let userTxtURL = userDir.appendingPathComponent("Text Document.txt")
        try Data("custom-user-content".utf8).write(to: userTxtURL)

        let repo = TemplateRepository(
            userTemplatesDirectory: userDir,
            bundledTemplatesDirectory: bundledDir
        )

        let seeded = try repo.seedDefaultTemplatesIfNeeded(onlyWhenEmpty: false)
        XCTAssertEqual(seeded, 1)

        // Existing user file must remain untouched
        let preserved = try Data(contentsOf: userTxtURL)
        XCTAssertEqual(String(data: preserved, encoding: .utf8), "custom-user-content")

        // Missing default template was seeded
        let seededMd = try Data(contentsOf: userDir.appendingPathComponent("Markdown Document.md"))
        XCTAssertEqual(String(data: seededMd, encoding: .utf8), "default-md")
    }

    func testAutoSeedWhenEmptyAndFallback() throws {
        let bundledDir = tempRoot.appendingPathComponent("Bundled", isDirectory: true)
        let userDir = tempRoot.appendingPathComponent("NonExistentUserDir", isDirectory: true)
        try FileManager.default.createDirectory(at: bundledDir, withIntermediateDirectories: true)
        try Data("md".utf8).write(to: bundledDir.appendingPathComponent("Markdown Document.md"))

        let repo = TemplateRepository(
            userTemplatesDirectory: userDir,
            bundledTemplatesDirectory: bundledDir
        )

        let items = repo.loadTemplates(autoSeedIfEmpty: true)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.url.deletingLastPathComponent().standardizedFileURL, userDir.standardizedFileURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: userDir.appendingPathComponent("Markdown Document.md").path))
    }

    func testTemplateItemHandlesExtensionlessAndNewPrefix() {
        let extless = TemplateItem(url: URL(fileURLWithPath: "/tmp/Makefile"))
        XCTAssertEqual(extless.displayName, "Makefile")
        XCTAssertEqual(extless.fileExtension, "")
        XCTAssertEqual(extless.defaultBaseName, "New Makefile")

        let alreadyPrefixed = TemplateItem(url: URL(fileURLWithPath: "/tmp/New Note.md"))
        XCTAssertEqual(alreadyPrefixed.displayName, "New Note")
        XCTAssertEqual(alreadyPrefixed.fileExtension, "md")
        XCTAssertEqual(alreadyPrefixed.defaultBaseName, "New Note")
    }

    func testOnlyWhenEmptyDoesNotRecreateUserDeletedBuiltInTemplate() throws {
        let bundledDir = tempRoot.appendingPathComponent("Bundled", isDirectory: true)
        let userDir = tempRoot.appendingPathComponent("User", isDirectory: true)
        try FileManager.default.createDirectory(at: bundledDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: userDir, withIntermediateDirectories: true)

        try Data("md".utf8).write(to: bundledDir.appendingPathComponent("Markdown Document.md"))
        try Data("txt".utf8).write(to: bundledDir.appendingPathComponent("Text Document.txt"))

        let repo = TemplateRepository(
            userTemplatesDirectory: userDir,
            bundledTemplatesDirectory: bundledDir
        )

        // Initial seed populates both
        XCTAssertEqual(try repo.seedDefaultTemplatesIfNeeded(onlyWhenEmpty: true), 2)

        // User intentionally deletes Markdown Document.md
        try FileManager.default.removeItem(at: userDir.appendingPathComponent("Markdown Document.md"))

        // Subsequent launch with onlyWhenEmpty: true must NOT recreate the deleted template
        XCTAssertEqual(try repo.seedDefaultTemplatesIfNeeded(onlyWhenEmpty: true), 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: userDir.appendingPathComponent("Markdown Document.md").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: userDir.appendingPathComponent("Text Document.txt").path))
    }

    func testDiscoveryIncludesValidSymlinkAndSkipsBrokenSymlink() throws {
        let userDir = tempRoot.appendingPathComponent("User", isDirectory: true)
        let externalFile = tempRoot.appendingPathComponent("SharedTemplate.md")
        try FileManager.default.createDirectory(at: userDir, withIntermediateDirectories: true)
        try Data("# Heading".utf8).write(to: externalFile)

        try FileManager.default.createSymbolicLink(
            atPath: userDir.appendingPathComponent("Linked.md").path,
            withDestinationPath: externalFile.path
        )
        try FileManager.default.createSymbolicLink(
            atPath: userDir.appendingPathComponent("Broken.md").path,
            withDestinationPath: "/nonexistent/broken-template.md"
        )

        let repo = TemplateRepository(userTemplatesDirectory: userDir, bundledTemplatesDirectory: nil)
        let items = repo.loadTemplates(autoSeedIfEmpty: false)

        XCTAssertEqual(items.map(\.displayName), ["Linked"])
    }

    func testDefaultUserTemplatesDirectoryResolvesRealNonContainerPath() {
        let dir = TemplateRepository.defaultUserTemplatesDirectory()
        XCTAssertTrue(
            dir.path.hasSuffix("/Library/Application Support/FinderNewFile/Templates"),
            "Unexpected default templates path: \(dir.path)"
        )
        XCTAssertFalse(
            dir.path.contains("/Library/Containers/"),
            "Default templates path must not point inside a sandbox container: \(dir.path)"
        )
    }
}
