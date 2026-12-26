import SwiftUI
import Vision
import CryptoKit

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

    // Dec 25 (Emin: "Şöşü downloaded last version but picture is not visible"): say why, never show nothing.
    enum FriendState { case notShared, loadFailed }
    private(set) var friendState: [UUID: FriendState] = [:]
    /// Plain status of my own photo for the sharing sheet ("Sent at 14:20", "No picture yet", …).
    private(set) var myNote: String?
    private static let sentAtKey = "crew_photo_sent_at"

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
        let rows: [Row]
        do {
            rows = try await api.fetch(table: "crew_photos", type: Row.self,
                                       query: "user_id=in.(\(ids.joined(separator: ",")))")
        } catch {
            for p in people where !p.isMe && friends[p.id] == nil { friendState[p.id] = .loadFailed }
            DebugLog.log("crew", "photo fetch failed: \(error)")
            return
        }
        var out: [UUID: UIImage] = [:]
        for r in rows {
            if let s = r.photoJpeg, let d = Data(base64Encoded: s), let img = UIImage(data: d) { out[r.userId] = img }
        }
        friends = out
        for p in people where !p.isMe { friendState[p.id] = out[p.id] == nil ? .notShared : nil }
    }

    /// Sends my picture when sharing is on and it changed; deletes it when sharing is off.
    func sync(myPicture: UIImage?) async {
        guard let uid = api.userId, api.isSignedIn else {
            myNote = NCopy.t("Sign in to Paya to share your photo.", "Şəklini paylaşmaq üçün Paya hesabına daxil ol.")
            return
        }
        if !shareOn {
            if UserDefaults.standard.string(forKey: Self.sentKey) != nil {
                try? await api.upsert(table: "crew_photos", rows: [Row(userId: uid, photoJpeg: nil, updatedAt: .now)])
                UserDefaults.standard.removeObject(forKey: Self.sentKey)
            }
            return
        }
        guard let pic = myPicture else {
            myNote = NCopy.t("No picture yet: add a front progress photo or your body picture.", "Hələ şəkil yoxdur: öndən irəliləyiş şəkli və ya bədən şəkli əlavə et.")
            return
        }
        guard let crop = Self.portrait(pic, pixelScale: 1), let b64 = Self.smallBase64(crop) else {
            myNote = NCopy.t("Couldn't prepare your picture. Try another photo.", "Şəkil hazırlana bilmədi. Başqa şəkil yoxla.")
            return
        }
        // Dec 25 (QA): String.hashValue changes on every app launch, so the old check re-sent the photo each launch.
        // A SHA-256 of the picture is the same every time.
        let hash = SHA256.hash(data: Data(b64.utf8)).map { String(format: "%02x", $0) }.joined()
        // Same picture already sent today: nothing to do. Once a day it is sent again, in case the
        // server copy was lost (database reset, table made later).
        let sentAt = UserDefaults.standard.object(forKey: Self.sentAtKey) as? Date ?? .distantPast
        if UserDefaults.standard.string(forKey: Self.sentKey) == hash, Date().timeIntervalSince(sentAt) < 86_400 {
            myNote = Self.sentText(sentAt)
            return
        }
        do {
            try await api.upsert(table: "crew_photos", rows: [Row(userId: uid, photoJpeg: b64, updatedAt: .now)])
            UserDefaults.standard.set(hash, forKey: Self.sentKey)
            UserDefaults.standard.set(Date(), forKey: Self.sentAtKey)
            lastUploadFailed = false
            myNote = Self.sentText(.now)
        } catch {
            lastUploadFailed = true
            myNote = NCopy.t("Your photo didn't send. Check the internet; if it keeps failing, the database step isn't done yet.",
                             "Şəklin göndərilmədi. İnterneti yoxla; təkrarlanırsa, baza addımı hələ edilməyib.")
            DebugLog.log("crew", "photo upload failed (\(b64.count) chars)")
        }
    }

    private static func sentText(_ d: Date) -> String {
        NCopy.t("Sent · your crew sees it", "Göndərildi · komandan görür") + " · " + d.formatted(date: .omitted, time: .shortened)
    }

    /// Why a friend's tile shows a letter instead of a photo (nil when the photo is there or not checked yet).
    func friendNote(_ p: CrewPerson) -> String? {
        guard !p.isMe, friends[p.id] == nil else { return nil }
        switch friendState[p.id] {
        case .notShared: return NCopy.t("\(p.name) hasn't shared a photo yet", "\(p.name) hələ şəkil paylaşmayıb")
        case .loadFailed: return NCopy.t("Photo didn't load", "Şəkil yüklənmədi")
        case nil: return nil
        }
    }

    /// True when the last try to send my photo failed (no table yet, offline). Shown in the sharing sheet.
    private(set) var lastUploadFailed = false

    /// Server limit is 110,000 characters of base64 (about 80 KB of JPEG). Dec 25 (QA): the old code sent a
    /// 900 x 1200 picture on 3x iPhones (about 200-350k characters), the database refused it, and the
    /// partner never saw the photo. Now the picture is 300 x 400 pixels and the quality steps down until it fits.
    nonisolated static func smallBase64(_ image: UIImage, limit: Int = 100_000) -> String? {
        for q in [0.7, 0.55, 0.4, 0.3] as [CGFloat] {
            if let d = image.jpegData(compressionQuality: q) {
                let s = d.base64EncodedString()
                if s.count <= limit { return s }
            }
        }
        return nil
    }

    func setShare(_ on: Bool, myPicture: UIImage?) async {
        shareOn = on
        UserDefaults.standard.set(on, forKey: Self.shareKey)
        if !on { UserDefaults.standard.set("pending-delete", forKey: Self.sentKey) }
        await sync(myPicture: myPicture)
    }

    // MARK: Crop

    /// Head and shoulders, 3:4, about 300 x 400. Uses the face when Vision finds one, else the top of the picture.
    /// `pixelScale` 1 gives exactly 300 x 400 pixels (what is sent to the crew); nil keeps the sharp screen scale for this phone.
    nonisolated static func portrait(_ image: UIImage, pixelScale: CGFloat? = nil) -> UIImage? {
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
        let fmt = UIGraphicsImageRendererFormat.default()
        if let pixelScale { fmt.scale = pixelScale }   // Dec 25 (QA): upload uses 1 = 300 x 400 real pixels; the screen scale (3x) made 900 x 1200
        let r = UIGraphicsImageRenderer(size: out, format: fmt)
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
