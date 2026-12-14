import Foundation

public enum ImageFormat: String, CaseIterable, Codable, Sendable {
    case png, jpg
    public var fileExtension: String { rawValue }
    public var displayName: String { self == .png ? "PNG" : "JPG" }
}

public enum AfterCaptureAction: String, CaseIterable, Codable, Sendable {
    case showPreview, save, copy, edit
    public var displayName: String {
        switch self {
        case .showPreview: return "Show preview (Save / Copy / Edit)"
        case .save: return "Save to folder"
        case .copy: return "Copy to clipboard"
        case .edit: return "Open editor"
        }
    }
}

public enum CaptureMode: String, CaseIterable, Codable, Sendable {
    case area, fullScreen, window
    public var displayName: String {
        switch self {
        case .area: return "Capture Area"
        case .fullScreen: return "Capture Full Screen"
        case .window: return "Capture Window"
        }
    }
}

/// "SCRN 2026-12-14 at 10.32.05"
public func screenshotBaseName(for date: Date, calendar: Calendar = .current) -> String {
    let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    return String(format: "SCRN %04d-%02d-%02d at %02d.%02d.%02d",
                  c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
}

/// Returns `dir/baseName.ext`, or `dir/baseName (n).ext` (n ≥ 2) if taken.
public func uniqueURL(in dir: URL, baseName: String, ext: String, fileManager: FileManager = .default) -> URL {
    var candidate = dir.appendingPathComponent("\(baseName).\(ext)")
    var n = 2
    while fileManager.fileExists(atPath: candidate.path) {
        candidate = dir.appendingPathComponent("\(baseName) (\(n)).\(ext)")
        n += 1
    }
    return candidate
}

/// Uses `preferred` if it is an existing writable directory; otherwise `fallback`.
public func resolveSaveDirectory(preferred: URL?, fallback: URL, fileManager: FileManager = .default) -> (url: URL, usedFallback: Bool) {
    if let preferred {
        var isDir: ObjCBool = false
        if fileManager.fileExists(atPath: preferred.path, isDirectory: &isDir), isDir.boolValue,
           fileManager.isWritableFile(atPath: preferred.path) {
            return (preferred, false)
        }
    }
    return (fallback, true)
}

/// Writes `data` into `preferred` (if it looks usable) or `fallback`. If the write to `preferred` fails
/// (privacy-protected folder, full disk, …) it retries in `fallback`. Returns nil if both fail.
public func saveWithFallback(_ data: Data, preferred: URL?, fallback: URL, baseName: String, ext: String,
                             fileManager: FileManager = .default,
                             write: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) })
    -> (url: URL, usedFallback: Bool)? {
    let (dir, usedFallback) = resolveSaveDirectory(preferred: preferred, fallback: fallback, fileManager: fileManager)
    let first = uniqueURL(in: dir, baseName: baseName, ext: ext, fileManager: fileManager)
    if (try? write(data, first)) != nil { return (first, usedFallback) }
    guard !usedFallback else { return nil }
    let second = uniqueURL(in: fallback, baseName: baseName, ext: ext, fileManager: fileManager)
    if (try? write(data, second)) != nil { return (second, true) }
    return nil
}
