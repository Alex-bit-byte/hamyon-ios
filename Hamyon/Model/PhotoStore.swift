import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The photos attached to records: small JPEG files next to the data file, named by the record's `photos`.
enum PhotoStore {
    /// Where the files live. Tests point it at a temporary folder.
    nonisolated(unsafe) static var directory: URL = {
        let fileManager = FileManager.default
        let folder: URL
        if LaunchArguments.contains("-HamyonInMemory") {
            folder = fileManager.temporaryDirectory.appendingPathComponent("HamyonPhotos", isDirectory: true)
        } else if let support = try? fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) {
            folder = support.appendingPathComponent("Hamyon", isDirectory: true).appendingPathComponent("Photos", isDirectory: true)
        } else {
            folder = fileManager.temporaryDirectory.appendingPathComponent("HamyonPhotos", isDirectory: true)
        }
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }() { didSet { bytes = nil } }

    /// Pictures are kept at most this many pixels on the long side: enough to read a receipt, small enough to store.
    static let maxPixel = 1200

    /// All photos together may take this much room on the device.
    static let maxTotalBytes = 300 * 1_048_576

    /// The size counted last; nil after the files changed. Forms ask for it at every redraw.
    nonisolated(unsafe) private static var bytes: Int?

    /// Bytes the photo files take now.
    static func totalBytes() -> Int {
        if let bytes { return bytes }
        let counted = countBytes()
        bytes = counted
        return counted
    }

    private static func countBytes() -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    }

    /// The room left is used up: the free limit without the subscription, `maxTotalBytes` with it.
    static var isFull: Bool { totalBytes() >= Entitlements.shared.photoLimitBytes }

    /// Only the last part of the name counts: names come from the data file, and a copy made by someone else
    /// must not reach files outside the folder.
    static func url(for name: String) -> URL {
        let last = (name as NSString).lastPathComponent
        return directory.appendingPathComponent(["", ".", "..", "/"].contains(last) ? "invalid" : last)
    }

    /// Saves a picture (any format the system reads), turned upright and scaled down, as a JPEG. Returns its file name.
    static func save(_ data: Data) -> String? {
        defer { bytes = nil }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = thumbnail(from: source, maxPixel: maxPixel) else { return nil }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".jpg"
        guard let destination = CGImageDestinationCreateWithURL(url(for: name) as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: url(for: name))
            return nil
        }
        return name
    }

    /// The picture for the screen, at most `maxPixel` wide or high. Nil when the file is missing.
    static func image(named name: String, maxPixel: Int) -> CGImage? {
        let key = "\(name)@\(maxPixel)" as NSString
        if let cached = cache.object(forKey: key) { return cached.image }
        guard let source = CGImageSourceCreateWithURL(url(for: name) as CFURL, nil),
              let image = thumbnail(from: source, maxPixel: maxPixel) else { return nil }
        cache.setObject(Box(image), forKey: key)
        return image
    }

    /// Puts a file that came from the cloud in its place.
    static func write(_ data: Data, as name: String) throws {
        defer { bytes = nil }
        try data.write(to: url(for: name), options: .atomic)
    }

    static func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: url(for: name).path) }

    static func delete(_ names: [String]) {
        defer { bytes = nil }
        for name in names {
            try? FileManager.default.removeItem(at: url(for: name))
            for size in [160, 400, 2000] { cache.removeObject(forKey: "\(name)@\(size)" as NSString) }
        }
    }

    /// A copy of the file under a new name, for a duplicated record.
    static func copy(_ name: String) -> String? {
        defer { bytes = nil }
        let copy = UUID().uuidString + ".jpg"
        do { try FileManager.default.copyItem(at: url(for: name), to: url(for: copy)) } catch { return nil }
        return copy
    }

    /// Removes files nothing refers to any more. Files younger than `olderThan` stay: a form may still be open.
    @discardableResult
    static func sweep(keeping used: Set<String>, olderThan age: TimeInterval = 86_400, now: Date = .now) -> Int {
        defer { bytes = nil }
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var removed = 0
        for file in files where !used.contains(file.lastPathComponent) {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? now
            guard now.timeIntervalSince(modified) >= age else { continue }
            try? FileManager.default.removeItem(at: file)
            removed += 1
        }
        return removed
    }

    private static func thumbnail(from source: CGImageSource, maxPixel: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary)
    }

    private final class Box { let image: CGImage; init(_ image: CGImage) { self.image = image } }
    nonisolated(unsafe) private static let cache = NSCache<NSString, Box>()
}
