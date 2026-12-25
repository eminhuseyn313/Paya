import Foundation
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

// MARK: - Image Cache
// Two-tier memory+disk cache with off-thread decoding and target-size downsampling.
// Prevents main-thread stutter when scrolling through many image rows.

@MainActor
class ImageCache {

    static let shared = ImageCache()

    // Memory cache holds already-decoded UIImages ready to draw
    private let memoryCache = NSCache<NSString, UIImage>()

    // Dedupe concurrent requests for the same URL+size
    private var inflightTasks: [String: Task<UIImage?, Never>] = [:]

    private let cacheDirectory: URL
    private var lastDiskCacheMaintenance = Date.distantPast

    init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("ExerciseImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        cacheDirectory = directory

        memoryCache.countLimit = 300
        memoryCache.totalCostLimit = 50 * 1024 * 1024   // 50 MB decoded images
    }

    // MARK: - Load

    /// Loads and returns a UIImage decoded at approximately `targetSize` points.
    /// `targetSize.width == 0` means "no downsampling; decode at full size."
    func load(from url: URL, targetSize: CGSize = .zero) async -> UIImage? {
        let cacheKey = Self.key(url, targetSize)
        let nsKey = cacheKey as NSString

        // 1. Memory cache — instant hit path
        if let cached = memoryCache.object(forKey: nsKey) {
            return cached
        }

        // 2. Dedupe inflight downloads
        if let existing = inflightTasks[cacheKey] {
            return await existing.value
        }

        // 3. Build a new inflight task
        let task = Task<UIImage?, Never> { [weak self] in
            guard let self = self else { return nil }

            let diskPath = self.diskPath(for: url)

            // Try disk cache
            if let image = await Self.loadFromDisk(
                path: diskPath,
                targetSize: targetSize
            ) {
                 self.storeInMemory(image, forKey: nsKey)
                return image
            }

            // Download
            guard let data = await Self.download(url: url) else {
                return nil
            }

            // Disk writes and pruning run off the main actor so image loads
            // don't hitch scrolling.
            self.persistDownloadedData(data, to: diskPath)

            // Decode + downsample off-thread
            guard let image = await Self.decodeImage(
                from: data,
                targetSize: targetSize
            ) else {
                return nil
            }

            self.storeInMemory(image, forKey: nsKey)
            return image
        }

        inflightTasks[cacheKey] = task
        let result = await task.value
        inflightTasks[cacheKey] = nil
        return result
    }

    private static func key(_ url: URL, _ targetSize: CGSize) -> String {
        "\(url.absoluteString)|\(Int(targetSize.width))x\(Int(targetSize.height))"
    }

    /// Dec 25: the already-decoded image, if it is in memory (no disk, no network, no waiting).
    /// Lets a row that scrolls back into view show its photo in the first frame instead of
    /// flashing the placeholder and redrawing a moment later.
    func cachedImage(for url: URL, targetSize: CGSize = .zero) -> UIImage? {
        memoryCache.object(forKey: Self.key(url, targetSize) as NSString)
    }

    private func persistDownloadedData(_ data: Data, to url: URL) {
        let now = Date()
        let shouldPrune = now.timeIntervalSince(lastDiskCacheMaintenance) >= 24 * 60 * 60
        if shouldPrune {
            lastDiskCacheMaintenance = now
        }

        Task.detached(priority: .utility) {
            try? data.write(to: url, options: .atomic)
            if shouldPrune {
                Self.pruneDiskCache(at: url.deletingLastPathComponent())
            }
        }
    }

    nonisolated private static func pruneDiskCache(at directory: URL) {
        let fileManager = FileManager.default
        let resourceKeys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsHiddenFiles]
        ) else { return }

        let entries = urls.compactMap { url -> (url: URL, size: Int, modifiedAt: Date)? in
            guard let values = try? url.resourceValues(forKeys: resourceKeys),
                  let modifiedAt = values.contentModificationDate else { return nil }
            return (url, values.fileSize ?? 0, modifiedAt)
        }
        let expirationDate = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        var totalBytes = entries.reduce(0) { $0 + $1.size }

        for entry in entries where entry.modifiedAt < expirationDate {
            do {
                try fileManager.removeItem(at: entry.url)
                totalBytes -= entry.size
            } catch {
                continue
            }
        }

        let maximumBytes = 128 * 1024 * 1024
        guard totalBytes > maximumBytes else { return }

        for entry in entries.sorted(by: { $0.modifiedAt < $1.modifiedAt }) {
            guard totalBytes > maximumBytes else { break }
            do {
                try fileManager.removeItem(at: entry.url)
                totalBytes -= entry.size
            } catch {
                continue
            }
        }
    }

    private func storeInMemory(_ image: UIImage, forKey key: NSString) {
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale) * 4
        memoryCache.setObject(image, forKey: key, cost: cost)
    }

    private func diskPath(for url: URL) -> URL {
        let filename = url.absoluteString
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        return cacheDirectory.appendingPathComponent(filename)
    }

    // MARK: - Off-thread helpers (nonisolated statics)

    nonisolated static func download(url: URL) async -> Data? {
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            return data
        } catch {
            return nil
        }
    }

    nonisolated static func loadFromDisk(
        path: URL,
        targetSize: CGSize
    ) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard FileManager.default.fileExists(atPath: path.path) else { return nil }
            guard let data = try? Data(contentsOf: path) else { return nil }
            return decodeImageSync(data: data, targetSize: targetSize)
        }.value
    }

    nonisolated static func decodeImage(
        from data: Data,
        targetSize: CGSize
    ) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            decodeImageSync(data: data, targetSize: targetSize)
        }.value
    }

    /// Decodes with optional downsampling. Runs whatever thread caller is on;
    /// callers use it inside a detached Task.
    nonisolated static func decodeImageSync(
        data: Data,
        targetSize: CGSize
    ) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }

        var options: [CFString: Any] = [
            kCGImageSourceShouldCache: true,
            kCGImageSourceShouldCacheImmediately: true    // force-decode now, not on first draw
        ]

        // Downsample if a target size is provided
        if targetSize.width > 0 {
            // UITraitCollection.current.displayScale is the non-isolated,
            // non-deprecated replacement for UIScreen.main.scale — safe to
            // read from a background/nonisolated context, unlike UIScreen.
            // Off the main thread `current` can report a scale of 0, which made the
            // thumbnail size 0 (= no downsampling, full-size photos in 60 pt rows).
            let traitScale = UITraitCollection.current.displayScale
            let scale: CGFloat = traitScale > 0 ? traitScale : 3
            let maxDimensionInPixels = max(targetSize.width, targetSize.height) * scale
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            options[kCGImageSourceShouldCacheImmediately] = true
            options[kCGImageSourceCreateThumbnailWithTransform] = true
            options[kCGImageSourceThumbnailMaxPixelSize] = maxDimensionInPixels
        }

        let cgImage: CGImage?
        if targetSize.width > 0 {
            cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        } else {
            cgImage = CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary)
        }

        guard let cg = cgImage else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: - Clear (for debugging / Settings)

    func clearAll() {
        memoryCache.removeAllObjects()
        try? FileManager.default.removeItem(at: cacheDirectory)
        try? FileManager.default.createDirectory(
            at: cacheDirectory,
            withIntermediateDirectories: true
        )
    }
}

// MARK: - CachedAsyncImage
// Fixed-frame image view that decodes off-thread at target size.
// No layout shift when image loads.

struct CachedAsyncImage: View {
    let url: URL?
    var contentMode: ContentMode = .fit
    var targetSize: CGSize = .zero        // pass nonzero for downsampled thumbnails
    // Bundled illustration (Assets.xcassets) for exercises the free-
    // exercise-db photo dataset never covered — takes priority over the
    // remote URL since there won't be one to fetch.
    var localAssetName: String? = nil

    @State private var loadedImage: UIImage?

    init(url: URL?, contentMode: ContentMode = .fit, targetSize: CGSize = .zero, localAssetName: String? = nil) {
        self.url = url
        self.contentMode = contentMode
        self.targetSize = targetSize
        self.localAssetName = localAssetName
        // Start with the photo if it is already decoded in memory (no placeholder flash on scroll).
        let cached: UIImage? = (localAssetName == nil ? url : nil).flatMap { ImageCache.shared.cachedImage(for: $0, targetSize: targetSize) }
        _loadedImage = State(initialValue: cached)
    }

    var body: some View {
        ZStack {
            Pulse.surfaceElevatedFallback

            if let localAssetName {
                Image(localAssetName)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .padding(targetSize == .zero ? 0 : targetSize.width * 0.15)
            } else if let image = loadedImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Image(systemName: "photo")
                    .font(.pulse(size: 20))
                    .foregroundColor(.secondary.opacity(0.5))
            }
        }
        .task(id: url) {
            guard localAssetName == nil else { return }
            guard let url = url else { loadedImage = nil; return }
            if let hit = ImageCache.shared.cachedImage(for: url, targetSize: targetSize) {
                if loadedImage !== hit { loadedImage = hit }
                return
            }
            loadedImage = nil
            loadedImage = await ImageCache.shared.load(from: url, targetSize: targetSize)
        }
    }
}
