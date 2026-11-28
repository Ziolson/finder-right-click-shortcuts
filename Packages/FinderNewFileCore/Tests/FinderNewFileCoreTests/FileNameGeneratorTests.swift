import Foundation
import XCTest
@testable import FinderNewFileCore

final class FileNameGeneratorTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileNameGeneratorTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testCandidateFileNameFormatting() {
        XCTAssertEqual(
            FileNameGenerator.candidateFileName(baseName: "New Word Document", fileExtension: "docx", index: 1),
            "New Word Document.docx"
        )
        XCTAssertEqual(
            FileNameGenerator.candidateFileName(baseName: "New Word Document", fileExtension: "docx", index: 2),
            "New Word Document 2.docx"
        )
        XCTAssertEqual(
            FileNameGenerator.candidateFileName(baseName: "New Makefile", fileExtension: "", index: 1),
            "New Makefile"
        )
        XCTAssertEqual(
            FileNameGenerator.candidateFileName(baseName: "New Makefile", fileExtension: "", index: 3),
            "New Makefile 3"
        )
    }

    func testNextAvailableURLSkipsExistingCollisions() throws {
        try Data().write(to: tempDir.appendingPathComponent("New Text Document.txt"))
        try Data().write(to: tempDir.appendingPathComponent("New Text Document 2.txt"))

        let next = try XCTUnwrap(
            FileNameGenerator.nextAvailableURL(
                in: tempDir,
                baseName: "New Text Document",
                fileExtension: "txt"
            )
        )
        XCTAssertEqual(next.url.lastPathComponent, "New Text Document 3.txt")
        XCTAssertEqual(next.index, 3)
    }

    func testNextAvailableURLWorksForExtensionlessFiles() throws {
        try Data().write(to: tempDir.appendingPathComponent("New Makefile"))

        let next = try XCTUnwrap(
            FileNameGenerator.nextAvailableURL(
                in: tempDir,
                baseName: "New Makefile",
                fileExtension: ""
            )
        )
        XCTAssertEqual(next.url.lastPathComponent, "New Makefile 2")
        XCTAssertEqual(next.index, 2)
    }

    func testNextAvailableURLTreatsBrokenSymlinkAsOccupied() throws {
        let brokenLink = tempDir.appendingPathComponent("New Note.txt")
        try FileManager.default.createSymbolicLink(
            atPath: brokenLink.path,
            withDestinationPath: "/nonexistent/path/target.txt"
        )

        let next = try XCTUnwrap(
            FileNameGenerator.nextAvailableURL(
                in: tempDir,
                baseName: "New Note",
                fileExtension: "txt"
            )
        )
        XCTAssertEqual(next.url.lastPathComponent, "New Note 2.txt")
        XCTAssertEqual(next.index, 2)
    }

    func testNextAvailableURLRespectsMaxSearchCount() throws {
        try Data().write(to: tempDir.appendingPathComponent("New File.txt"))
        try Data().write(to: tempDir.appendingPathComponent("New File 2.txt"))

        let exhausted = FileNameGenerator.nextAvailableURL(
            in: tempDir,
            baseName: "New File",
            fileExtension: "txt",
            startingAt: 1,
            maxSearchCount: 2
        )
        XCTAssertNil(exhausted)
    }
}
