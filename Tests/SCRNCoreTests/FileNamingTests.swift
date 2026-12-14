import Testing
import Foundation
@testable import SCRNCore

private func tempDir() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("scrn-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Test func baseNameUsesSCRNDateAndDottedTime() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let date = cal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 10, minute: 32, second: 5))!
    #expect(screenshotBaseName(for: date, calendar: cal) == "SCRN 2026-12-14 at 10.32.05")
}

@Test func uniqueURLReturnsPlainNameWhenFree() throws {
    let dir = try tempDir()
    #expect(uniqueURL(in: dir, baseName: "X", ext: "png").lastPathComponent == "X.png")
}

@Test func uniqueURLAddsNumberWhenTaken() throws {
    let dir = try tempDir()
    FileManager.default.createFile(atPath: dir.appendingPathComponent("X.png").path, contents: Data())
    #expect(uniqueURL(in: dir, baseName: "X", ext: "png").lastPathComponent == "X (2).png")
    FileManager.default.createFile(atPath: dir.appendingPathComponent("X (2).png").path, contents: Data())
    #expect(uniqueURL(in: dir, baseName: "X", ext: "png").lastPathComponent == "X (3).png")
}

@Test func resolveSaveDirectoryFallsBackWhenMissing() throws {
    let fallback = try tempDir()
    let missing = fallback.appendingPathComponent("does-not-exist")
    let r = resolveSaveDirectory(preferred: missing, fallback: fallback)
    #expect(r.url == fallback)
    #expect(r.usedFallback)
}

@Test func resolveSaveDirectoryKeepsWritablePreferred() throws {
    let fallback = try tempDir()
    let preferred = try tempDir()
    let r = resolveSaveDirectory(preferred: preferred, fallback: fallback)
    #expect(r.url == preferred)
    #expect(!r.usedFallback)
}

@Test func resolveSaveDirectoryFallsBackWhenNil() throws {
    let fallback = try tempDir()
    let r = resolveSaveDirectory(preferred: nil, fallback: fallback)
    #expect(r.url == fallback)
    #expect(r.usedFallback)
}

@Test func imageFormatExtensions() {
    #expect(ImageFormat.png.fileExtension == "png")
    #expect(ImageFormat.jpg.fileExtension == "jpg")
}
