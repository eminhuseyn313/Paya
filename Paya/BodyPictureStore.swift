import SwiftUI
import UIKit
import Vision
import CoreImage
import CoreGraphics
import ImageIO
import CoreVideo

// MARK: - Bədən şəklim · the user's own body picture (Emin, 23 Dec)
//
// Every person uses THEIR OWN front and back picture under the muscle glow. Nobody sees
// anybody else's. The person makes the picture with an AI image app from the prompt the
// wizard gives (BodyPictureWizard), then picks the result from Photos.
//
// Where it lives: Application Support/BodyPicture/<profileId>/front.png and back.png,
// written with complete file protection. It stays on this phone (and in the phone's own
// backup). Paya never uploads it. Gym Duo shows it on THIS phone's duel card only when the
// person turns "Gym Duo-da göstər" on (off by default).
//
// On save each picture is normalised so the muscle shapes (traced on a 564 x 1008 render)
// land close: the person is cut out (Vision), cropped to their outline, then fitted into a
// 564 x 1008 transparent canvas, head about 6% from the top and feet about 4% from the bottom,
// centred.

extension Notification.Name {
    /// Posted on the main thread after the body picture was saved, deleted, or the profile changed.
    static let payaBodyPictureChanged = Notification.Name("payaBodyPictureChanged")
}

@MainActor @Observable
final class BodyPictureStore {

    static let shared = BodyPictureStore()

    // Static shortcuts (read through `shared`, so SwiftUI still tracks them).
    static var hasOwn: Bool { shared.hasOwn }
    static func image(front: Bool) -> UIImage? { shared.image(front: front) }

    /// Both pictures exist for the active profile.
    private(set) var hasOwn = false
    /// Bumped on every change, so views that draw the picture redraw.
    private(set) var version = 0
    /// Show my own picture on my Gym Duo card (this phone only). Off by default, per profile.
    var useInGymDuo = false {
        didSet {
            guard !loading, oldValue != useInGymDuo else { return }
            UserDefaults.standard.set(useInGymDuo, forKey: gymDuoKey)
            NotificationCenter.default.post(name: .payaBodyPictureChanged, object: nil)
        }
    }

    @ObservationIgnored private var pid = "none"
    @ObservationIgnored private var loading = false
    @ObservationIgnored private var cache: [Bool: UIImage] = [:]

    private init() {
        reload()
        // A profile switch changes "current_profile_id": load that profile's own picture.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if Self.currentPid != self.pid {
                    self.reload()
                    NotificationCenter.default.post(name: .payaBodyPictureChanged, object: nil)
                }
            }
        }
    }

    private static var currentPid: String { ActiveProfile.id?.uuidString ?? "none" }
    private var gymDuoKey: String { "bodyPicture_gymDuo_\(pid)" }

    // MARK: Files

    private static func folder(for pid: String) -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return base.appendingPathComponent("BodyPicture", isDirectory: true)
            .appendingPathComponent(pid, isDirectory: true)
    }

    private func fileURL(front: Bool) -> URL? {
        Self.folder(for: pid)?.appendingPathComponent(front ? "front.png" : "back.png")
    }

    /// Reads the active profile again (files, Gym Duo switch) and drops the memory cache.
    func reload() {
        loading = true
        pid = Self.currentPid
        cache = [:]
        let fm = FileManager.default
        if let f = fileURL(front: true), let b = fileURL(front: false) {
            hasOwn = fm.fileExists(atPath: f.path) && fm.fileExists(atPath: b.path)
        } else {
            hasOwn = false
        }
        useInGymDuo = UserDefaults.standard.bool(forKey: gymDuoKey)
        version += 1
        loading = false
    }

    /// The saved picture for this side (564 x 1008, transparent around the person), or nil.
    func image(front: Bool) -> UIImage? {
        _ = version            // observation: redraw when the picture changes
        guard hasOwn else { return nil }
        if let img = cache[front] { return img }
        guard let url = fileURL(front: front),
              let data = try? Data(contentsOf: url),
              let img = UIImage(data: data, scale: 1) else { return nil }
        cache[front] = img
        return img
    }

    // MARK: Save / delete

    /// Normalises both pictures (cut out, crop, fit into 564 x 1008) off the main thread and saves them.
    /// Returns false if a picture could not be read or written.
    @discardableResult
    func save(front: Data, back: Data) async -> Bool {
        async let f = BodyPictureProcessor.prepareInBackground(front)
        async let b = BodyPictureProcessor.prepareInBackground(back)
        guard let pf = await f, let pb = await b else { return false }
        return await savePrepared(front: pf, back: pb)
    }

    /// Saves two pictures that already went through `BodyPictureProcessor.prepare` (PNG data).
    @discardableResult
    func savePrepared(front: Data, back: Data) async -> Bool {
        guard let dir = Self.folder(for: pid) else { return false }
        let ok = await Task.detached(priority: .userInitiated) { () -> Bool in
            BodyPictureProcessor.write(front: front, back: back, to: dir)
        }.value
        reload()
        NotificationCenter.default.post(name: .payaBodyPictureChanged, object: nil)
        BodyFit.shared.pictureChanged()   // backlog Z1 A: find this person's joints for the muscle fit
        return ok
    }

    /// Sign-out: removes every profile's picture from this phone (LocalDataWiper).
    func wipeAll() {
        if let dir = Self.folder(for: pid)?.deletingLastPathComponent() { try? FileManager.default.removeItem(at: dir) }
        reload()
        NotificationCenter.default.post(name: .payaBodyPictureChanged, object: nil)
        BodyFit.shared.pictureChanged()
    }

    /// Removes both pictures of the active profile.
    func delete() {
        if let dir = Self.folder(for: pid) { try? FileManager.default.removeItem(at: dir) }
        reload()
        NotificationCenter.default.post(name: .payaBodyPictureChanged, object: nil)
        BodyFit.shared.pictureChanged()
    }
}

// MARK: - Image work (runs off the main thread)

nonisolated enum BodyPictureProcessor {
    /// Same frame as the 564 x 1008 render the muscle shapes were traced on.
    static let canvas = CGSize(width: 564, height: 1008)
    static let topMargin: CGFloat = 61      // top of the head
    static let bottomMargin: CGFloat = 43   // under the feet

    /// `prepare` on a background thread.
    static func prepareInBackground(_ data: Data) async -> Data? {
        await Task.detached(priority: .userInitiated) { prepare(data) }.value
    }

    /// Any photo data → upright JPEG, longest side at most `maxSide` (for sharing with an AI app).
    static func jpeg(_ data: Data, maxSide: Int = 2048) -> Data? {
        guard let cg = uprightImage(data, maxSide: maxSide) else { return nil }
        return UIImage(cgImage: cg).jpegData(compressionQuality: 0.88)
    }

    /// Photo data → normalised PNG (person cut out, cropped, fitted into 564 x 1008). nil if unreadable.
    static func prepare(_ data: Data) -> Data? {
        guard let source = uprightImage(data, maxSide: 2048) else { return nil }
        let person = cutOut(source) ?? source
        let cropped = cropToContent(person) ?? person
        guard let placed = place(cropped) else { return nil }
        return UIImage(cgImage: placed).pngData()
    }

    static func write(front: Data, back: Data, to dir: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: FileProtectionType.complete])
            try front.write(to: dir.appendingPathComponent("front.png"), options: [.atomic, .completeFileProtection])
            try back.write(to: dir.appendingPathComponent("back.png"), options: [.atomic, .completeFileProtection])
            return true
        } catch {
            return false
        }
    }

    /// Decodes with the photo's orientation applied, downsampled to `maxSide`.
    private static func uprightImage(_ data: Data, maxSide: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    /// The person (all foreground instances) on a transparent background, cropped to them. nil if Vision fails.
    private static func cutOut(_ image: CGImage) -> CGImage? {
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        do {
            try handler.perform([request])
            guard let obs = request.results?.first, !obs.allInstances.isEmpty else { return nil }
            let buffer = try obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler,
                                                     croppedToInstancesExtent: true)
            let ci = CIImage(cvPixelBuffer: buffer)
            return CIContext(options: nil).createCGImage(ci, from: ci.extent)
        } catch {
            return nil
        }
    }

    /// Crops to the non-transparent pixels (alpha > 8). nil when the image has no alpha or nothing to crop.
    private static func cropToContent(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return nil }
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return nil
        default: break
        }
        let bytesPerRow = w * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * h)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: bytesPerRow, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            let row = y * bytesPerRow
            for x in 0..<w where pixels[row + x * 4 + 3] > 8 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        // Memory rows run top to bottom, the same as CGImage.cropping(to:).
        let rect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        if rect.width == CGFloat(w) && rect.height == CGFloat(h) { return image }
        return image.cropping(to: rect)
    }

    /// Fits the person into the 564 x 1008 canvas: as tall as the margins allow, centred.
    private static func place(_ image: CGImage) -> CGImage? {
        let cw = Int(canvas.width), ch = Int(canvas.height)
        guard let ctx = CGContext(data: nil, width: cw, height: ch, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        let iw = CGFloat(image.width), ih = CGFloat(image.height)
        guard iw > 0, ih > 0 else { return nil }
        let boxH = canvas.height - topMargin - bottomMargin
        let boxW = canvas.width * 0.96
        let scale = min(boxH / ih, boxW / iw)
        let dw = iw * scale, dh = ih * scale
        let x = (canvas.width - dw) / 2
        // Top-down y of the picture's top edge: at the head margin when height fills the box,
        // else centred in the box.
        let topY = topMargin + (boxH - dh) / 2
        // Core Graphics counts y from the bottom.
        ctx.draw(image, in: CGRect(x: x, y: canvas.height - topY - dh, width: dw, height: dh))
        return ctx.makeImage()
    }
}
