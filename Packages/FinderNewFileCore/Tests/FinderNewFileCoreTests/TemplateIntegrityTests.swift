import Foundation
import XCTest
@testable import FinderNewFileCore

final class TemplateIntegrityTests: XCTestCase {
    private var templatesDirectory: URL {
        // Packages/FinderNewFileCore/Tests/FinderNewFileCoreTests/TemplateIntegrityTests.swift
        // -> repo root is 5 levels up
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Templates", isDirectory: true)
    }

    func testAllDefaultTemplatesExist() {
        for filename in TemplateRepository.builtInPreferredOrder {
            let url = templatesDirectory.appendingPathComponent(filename)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: url.path),
                "Expected default template at \(url.path)"
            )
        }
    }

    func testDocxTemplateIntegrity() throws {
        try verifyOOXMLArchive(
            named: "Word Document.docx",
            requiredEntries: [
                "[Content_Types].xml",
                "_rels/.rels",
                "word/_rels/document.xml.rels",
                "word/document.xml",
                "word/styles.xml",
            ]
        )
    }

    func testPptxTemplateIntegrity() throws {
        try verifyOOXMLArchive(
            named: "PowerPoint Presentation.pptx",
            requiredEntries: [
                "[Content_Types].xml",
                "_rels/.rels",
                "ppt/_rels/presentation.xml.rels",
                "ppt/presentation.xml",
                "ppt/slides/slide1.xml",
                "ppt/slideLayouts/slideLayout1.xml",
                "ppt/slideMasters/slideMaster1.xml",
                "ppt/theme/theme1.xml",
            ]
        )
    }

    func testXlsxTemplateIntegrity() throws {
        try verifyOOXMLArchive(
            named: "Excel Workbook.xlsx",
            requiredEntries: [
                "[Content_Types].xml",
                "_rels/.rels",
                "xl/_rels/workbook.xml.rels",
                "xl/workbook.xml",
                "xl/styles.xml",
                "xl/worksheets/sheet1.xml",
            ]
        )
    }

    // MARK: - Helpers

    private func verifyOOXMLArchive(named filename: String, requiredEntries: [String]) throws {
        let archiveURL = templatesDirectory.appendingPathComponent(filename)
        XCTAssertTrue(FileManager.default.fileExists(atPath: archiveURL.path))

        // 1. Validate ZIP integrity with `unzip -t`
        let testStatus = try runUnzip(arguments: ["-t", archiveURL.path])
        XCTAssertEqual(testStatus.exitCode, 0, "unzip -t failed for \(filename): \(testStatus.output)")

        // 2. List entries with `unzip -Z1`
        let listResult = try runUnzip(arguments: ["-Z1", archiveURL.path])
        XCTAssertEqual(listResult.exitCode, 0, "unzip -Z1 failed for \(filename)")
        let entries = Set(
            listResult.output
                .split(whereSeparator: \.isNewline)
                .map(String.init)
        )

        for required in requiredEntries {
            XCTAssertTrue(
                entries.contains(required),
                "\(filename) missing required OOXML entry: \(required)"
            )
        }

        // 3. Extract archive to a temporary directory and verify every XML/rels file parses cleanly
        let extractDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("OOXMLVerify-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: extractDir) }

        let extractResult = try runUnzip(arguments: ["-qq", archiveURL.path, "-d", extractDir.path])
        XCTAssertEqual(extractResult.exitCode, 0, "unzip -qq failed for \(filename): \(extractResult.output)")

        for entry in entries {
            let extractedURL = extractDir.appendingPathComponent(entry)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: extractedURL.path),
                "Extracted entry missing: \(entry)"
            )
            let data = try Data(contentsOf: extractedURL)
            XCTAssertNoThrow(
                try XMLDocument(data: data, options: []),
                "Invalid XML in \(filename) -> \(entry)"
            )
        }
    }

    private func runUnzip(arguments: [String]) throws -> (exitCode: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let output = String(data: data, encoding: .utf8) ?? ""
        return (process.terminationStatus, output)
    }
}
