import Testing
import Foundation
import CoreGraphics
import ImageIO
@testable import SCRNCore

private func dir() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("scrn-fix-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

struct WriteRefused: Error {}

@Test func saveFallsBackToDesktopWhenWriteToPreferredFails() throws {
    let preferred = try dir(), fallback = try dir()
    let result = saveWithFallback(Data([1, 2, 3]), preferred: preferred, fallback: fallback, baseName: "S", ext: "png") { data, url in
        if url.deletingLastPathComponent().standardizedFileURL == preferred.standardizedFileURL { throw WriteRefused() }
        try data.write(to: url)
    }
    #expect(result?.usedFallback == true)
    #expect(result?.url.deletingLastPathComponent().standardizedFileURL == fallback.standardizedFileURL)
    #expect(FileManager.default.fileExists(atPath: fallback.appendingPathComponent("S.png").path))
}

@Test func saveUsesPreferredWhenWriteSucceeds() throws {
    let preferred = try dir(), fallback = try dir()
    let result = saveWithFallback(Data([1]), preferred: preferred, fallback: fallback, baseName: "S", ext: "png") { try $0.write(to: $1) }
    #expect(result?.usedFallback == false)
    #expect(FileManager.default.fileExists(atPath: preferred.appendingPathComponent("S.png").path))
}

@Test func saveReturnsNilWhenBothWritesFail() throws {
    let preferred = try dir(), fallback = try dir()
    let result = saveWithFallback(Data([1]), preferred: preferred, fallback: fallback, baseName: "S", ext: "png") { _, _ in throw WriteRefused() }
    #expect(result == nil)
}

@Test func jpegOfTransparentImageIsWhiteNotBlack() throws {
    let ctx = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.clear(CGRect(x: 0, y: 0, width: 8, height: 8))
    let data = encode(ctx.makeImage()!, as: .jpg)!
    let src = CGImageSourceCreateWithData(data as CFData, nil)!
    let decoded = CGImageSourceCreateImageAtIndex(src, 0, nil)!
    let out = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    out.draw(decoded, in: CGRect(x: 0, y: 0, width: 8, height: 8))
    let p = out.data!.assumingMemoryBound(to: UInt8.self)
    #expect(p[0] > 240 && p[1] > 240 && p[2] > 240)
}

@Test func commonEditingShortcutsAreRefusedAsGlobalHotkeys() {
    #expect(Hotkey(keyCode: 1, modifiers: [.command]).isCommonEditingShortcut)   // ⌘S
    #expect(Hotkey(keyCode: 8, modifiers: [.command]).isCommonEditingShortcut)   // ⌘C
    #expect(Hotkey(keyCode: 6, modifiers: [.command]).isCommonEditingShortcut)   // ⌘Z
    #expect(!Hotkey(keyCode: 1, modifiers: [.command, .option]).isCommonEditingShortcut)
    #expect(!Hotkey(keyCode: 19, modifiers: [.shift, .command]).isCommonEditingShortcut)
}
