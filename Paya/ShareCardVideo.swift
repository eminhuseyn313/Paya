import SwiftUI
import AVFoundation
import UIKit

/// Backlog S4 (Dec 18 "10 has no video yet"): share card 10 "Moving story" as a short MP4.
/// The heart-rate line draws itself over 4 seconds, then holds for 1 second. Made on the phone,
/// saved to a temporary file, shared with the system sheet. Nothing is uploaded.
enum ShareCardVideo {
    nonisolated static let fps: Int32 = 15

    @MainActor
    static func make(spec: ShareCardSpec, style: ShareCardStyle, data: ShareCardData) async -> URL? {
        let full = data.hrSeries
        guard full.count >= 4 else { return nil }
        let drawFrames = Int(fps) * 4, holdFrames = Int(fps)
        var frames: [UIImage] = []
        for i in 1...drawFrames {
            var d = data
            let n = max(2, Int(Double(full.count) * Double(i) / Double(drawFrames)))
            d.hrSeries = Array(full.prefix(n))
            if let img = ShareCardRenderer.image(spec: spec, style: style, data: d, photo: nil) { frames.append(img) }
            if i % 10 == 0 { await Task.yield() }
        }
        guard let last = frames.last else { return nil }
        frames += Array(repeating: last, count: holdFrames)
        return await Task.detached(priority: .userInitiated) { write(frames) }.value
    }

    nonisolated private static func write(_ frames: [UIImage]) -> URL? {
        guard let first = frames.first?.cgImage else { return nil }
        // Even pixel sizes for H.264.
        let w = first.width / 2 * 2, h = first.height / 2 * 2
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("paya-moving-story-\(UUID().uuidString.prefix(6)).mp4")
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        guard writer.canAdd(input) else { return nil }
        writer.add(input)
        guard writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)
        for (i, img) in frames.enumerated() {
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }  // preflight-ok: runs in Task.detached, never on main
            guard let cg = img.cgImage, let pool = adaptor.pixelBufferPool else { continue }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
            guard let buf = pb else { continue }
            CVPixelBufferLockBaseAddress(buf, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buf), width: w, height: h, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(buf), space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) {
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            CVPixelBufferUnlockBaseAddress(buf, [])
            adaptor.append(buf, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
        }
        input.markAsFinished()
        let sem = DispatchSemaphore(value: 0)
        writer.finishWriting { sem.signal() }
        sem.wait()
        return writer.status == .completed ? url : nil
    }
}

/// Opens the system share sheet for a finished video file.
struct ShareVideoSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
