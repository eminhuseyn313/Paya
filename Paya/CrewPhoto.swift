import SwiftUI
import Vision

/// Backlog BF2 (Emin, 24 Dec: "my picture is not visible" on his wife's phone).
/// Gym Duo pictures were only ever on your own phone, so a friend saw your initial.
/// Now you can switch on "My photo" (Gym Duo → sharing). Paya then sends ONE small head-and-shoulders
/// picture (about 300 x 400, cut from your latest front progress photo or your body picture) to your crew.
/// Only crew-mates who haven't been blocked can read it; turning it off deletes it from the server.
@MainActor @Observable
final class CrewPhotoStore {
    static let shared = CrewPhotoStore()
    static let shareKey = "crew_photo_share"
    private static let sentKey = "crew_photo_sent_hash"

    var shareOn: Bool = UserDefaults.standard.bool(forKey: CrewPhotoStore.shareKey)
    private(set) var friends: [UUID: UIImage] = [:]

    private let api = SupabaseClient.shared

    struct Row: Codable {
        var userId: UUID
        var photoJpeg: String?
        var updatedAt: Date?

        enum CodingKeys: String, CodingKey { case userId, photoJpeg, updatedAt }

        /// photo_jpeg is always written, so switching off sends null and the picture is gone from the server.
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(userId, forKey: .userId)
            if let photoJpeg { try c.encode(photoJpeg, forKey: .photoJpeg) } else { try c.encodeNil(forKey: .photoJpeg) }
            try c.encode(updatedAt ?? Date(), forKey: .updatedAt)
        }
    }

    func photo(for person: CrewPerson) -> UIImage? { person.isMe ? nil : friends[person.id] }

    /// Loads friends' pictures (people who shared one).
    func fetch(_ people: [CrewPerson]) async {
        let ids = people.filter { !$0.isMe }.map { $0.id.uuidString }
        guard !ids.isEmpty, api.isSignedIn else { return }
        guard let rows = try? await api.fetch(table: "crew_photos", type: Row.self,
                                              query: "user_id=in.(\(ids.joined(separator: ",")))") else { return }
        var out: [UUID: UIImage] = [:]
        for r in rows {
            if let s = r.photoJpeg, let d = Data(base64Encoded: s), let img = UIImage(data: d) { out[r.userId] = img }
        }
        friends = out
    }

    /// Sends my picture when sharing is on and it changed; deletes it when sharing is off.
    func sync(myPicture: UIImage?) async {
        guard let uid = api.userId, api.isSignedIn else { return }
        if !shareOn {
            if UserDefaults.standard.string(forKey: Self.sentKey) != nil {
                try? await api.upsert(table: "crew_photos", rows: [Row(userId: uid, photoJpeg: nil, updatedAt: .now)])
                UserDefaults.standard.removeObject(forKey: Self.sentKey)
            }
            return
        }
        guard let pic = myPicture, let crop = Self.portrait(pic),
              let jpeg = crop.jpegData(compressionQuality: 0.7) else { return }
        let b64 = jpeg.base64EncodedString()
        let hash = String(b64.hashValue)
        guard UserDefaults.standard.string(forKey: Self.sentKey) != hash else { return }
        do {
            try await api.upsert(table: "crew_photos", rows: [Row(userId: uid, photoJpeg: b64, updatedAt: .now)])
            UserDefaults.standard.set(hash, forKey: Self.sentKey)
        } catch { DebugLog.log("crew", "photo upload failed") }
    }

    func setShare(_ on: Bool, myPicture: UIImage?) async {
        shareOn = on
        UserDefaults.standard.set(on, forKey: Self.shareKey)
        if !on { UserDefaults.standard.set("pending-delete", forKey: Self.sentKey) }
        await sync(myPicture: myPicture)
    }

    // MARK: Crop

    /// Head and shoulders, 3:4, about 300 x 400. Uses the face when Vision finds one, else the top of the picture.
    nonisolated static func portrait(_ image: UIImage) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let W = CGFloat(cg.width), H = CGFloat(cg.height)
        var rect: CGRect
        let req = VNDetectFaceRectanglesRequest()
        if (try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])) != nil,
           let f = req.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width })?.boundingBox {
            let face = CGRect(x: f.minX * W, y: (1 - f.maxY) * H, width: f.width * W, height: f.height * H)
            let w = face.width * 3.2, h = w * 4 / 3
            rect = CGRect(x: face.midX - w / 2, y: face.minY - face.height * 0.8, width: w, height: h)
        } else {
            let w = min(W, H * 0.45 * 3 / 4), h = w * 4 / 3
            rect = CGRect(x: (W - w) / 2, y: H * 0.04, width: w, height: h)
        }
        rect = rect.intersection(CGRect(x: 0, y: 0, width: W, height: H))
        guard rect.width > 20, rect.height > 20, let cut = cg.cropping(to: rect) else { return nil }
        let out = CGSize(width: 300, height: 400)
        let r = UIGraphicsImageRenderer(size: out)
        return r.image { ctx in
            UIColor(white: 0.12, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: out))
            let scale = max(out.width / rect.width, out.height / rect.height)
            let dw = rect.width * scale, dh = rect.height * scale
            UIImage(cgImage: cut).draw(in: CGRect(x: (out.width - dw) / 2, y: 0, width: dw, height: dh))
        }
    }
}

/// A picture that always fills its frame and never spills out of it (top-aligned, for people).
struct CrewFill: View {
    let image: UIImage
    var body: some View {
        Color.clear
            .overlay(alignment: .top) { Image(uiImage: image).resizable().scaledToFill() }
            .clipped()
    }
}
