import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Bədən şəklim wizard · "B · Addım-addım" (Emin picked, 23 Dec)
//
// Mock: paya-redesign-dec20/bedenim/index.html, tab "B · Addım-addım". Four steps, one job each:
//   1/4 Şəkil çək        two photos of the person (front, back), Camera or Photos
//   2/4 AI ilə şəklin    the prompt to copy (EN / AZ), send photos + prompt to Gemini / ChatGPT
//   3/4 Nəticəni yüklə   pick the two AI pictures from Photos
//   4/4 Hazırdır         preview on the muscle map, "Gym Duo-da göstər", save
// The photos from step 1 stay in memory only (Paya does not save them); they leave the phone
// only if the person shares them. The saved picture is the one from step 3, after
// BodyPictureStore cuts it out and fits it to the muscle map's frame.

/// Every visible word of the feature (EN, AZ, TR, RU).
enum BodyPictureText {
    static var isAZ: Bool { DeepL10n.t("en", az: "az", tr: "en", ru: "en") == "az" }

    static var myPicture: String { DeepL10n.t("My body picture", az: "Bədən şəklim", tr: "Vücut fotoğrafım", ru: "Моё фото тела") }
    static var addOwn: String { DeepL10n.t("Add your picture", az: "Öz şəklini qoy", tr: "Kendi fotoğrafını ekle", ru: "Добавь своё фото") }
    static var takePhoto: String { DeepL10n.t("Take a photo", az: "Şəkil çək", tr: "Fotoğraf çek", ru: "Сделай фото") }
    static var front: String { DeepL10n.t("Front", az: "Ön", tr: "Ön", ru: "Спереди") }
    static var back: String { DeepL10n.t("Back", az: "Arxa", tr: "Arka", ru: "Сзади") }
    static var withAI: String { DeepL10n.t("Your picture with AI", az: "AI ilə şəklin", tr: "AI ile fotoğrafın", ru: "Твоё фото с ИИ") }
    static var copyPrompt: String { DeepL10n.t("Copy prompt", az: "Promptu kopyala", tr: "Promptu kopyala", ru: "Скопировать промпт") }
    static var copied: String { DeepL10n.t("Copied", az: "Kopyalandı", tr: "Kopyalandı", ru: "Скопировано") }
    static var sendBoth: String { DeepL10n.t("Send photos + prompt", az: "Şəkil və promptu göndər", tr: "Fotoğrafları ve promptu gönder", ru: "Отправить фото и промпт") }
    static var upload: String { DeepL10n.t("Upload the result", az: "Nəticəni yüklə", tr: "Sonucu yükle", ru: "Загрузи результат") }
    static var ready: String { DeepL10n.t("Ready", az: "Hazırdır", tr: "Hazır", ru: "Готово") }
    static var showInDuo: String { DeepL10n.t("Show in Gym Duo", az: "Gym Duo-da göstər", tr: "Gym Duo'da göster", ru: "Показывать в Gym Duo") }
    static var save: String { DeepL10n.t("Save", az: "Yadda saxla", tr: "Kaydet", ru: "Сохранить") }
    static var change: String { DeepL10n.t("Change", az: "Dəyiş", tr: "Değiştir", ru: "Изменить") }
    static var delete: String { DeepL10n.t("Delete", az: "Sil", tr: "Sil", ru: "Удалить") }
    static var deleteQuestion: String { DeepL10n.t("Delete your body picture?", az: "Bədən şəklin silinsin?", tr: "Vücut fotoğrafın silinsin mi?", ru: "Удалить фото тела?") }
    static var camera: String { DeepL10n.t("Camera", az: "Kamera", tr: "Kamera", ru: "Камера") }
    static var photos: String { DeepL10n.t("Photos", az: "Şəkillər", tr: "Fotoğraflar", ru: "Фото") }
    static var next: String { DeepL10n.t("Next", az: "Növbəti", tr: "İleri", ru: "Далее") }
    static var goBack: String { DeepL10n.t("Back", az: "Geri", tr: "Geri", ru: "Назад") }
    static var close: String { DeepL10n.t("Close", az: "Bağla", tr: "Kapat", ru: "Закрыть") }
    static var cancel: String { DeepL10n.t("Cancel", az: "Ləğv et", tr: "Vazgeç", ru: "Отмена") }
    static var standStraight: String { DeepL10n.t("Stand straight, arms a little apart", az: "Düz dur, qollar bir az aralı", tr: "Dik dur, kollar biraz açık", ru: "Стой прямо, руки чуть в стороны") }
    static var saveToPhotos: String { DeepL10n.t("Save the result to Photos", az: "Nəticəni Şəkillərə saxla", tr: "Sonucu Fotoğraflar'a kaydet", ru: "Сохрани результат в Фото") }
    static var onlyThisPhone: String { DeepL10n.t("Stored only on this phone", az: "Ancaq bu telefonda saxlanır", tr: "Yalnızca bu telefonda saklanır", ru: "Хранится только на этом телефоне") }
    static var didNotWork: String { DeepL10n.t("This picture didn't work. Pick another.", az: "Bu şəkil alınmadı. Başqasını seç.", tr: "Bu fotoğraf olmadı. Başka birini seç.", ru: "Это фото не подошло. Выбери другое.") }

    // The prompt (paya-redesign-dec20/BODY-RENDER-PROMPT.md, Dec 23), word for word.
    // TR and RU users get the English one; AZ users see the Azerbaijani one first (EN / AZ switch).
    static let promptEN = """
Use the 2 photos I attached (me from the front and from the back). Make 2 photorealistic full-body pictures of the same person: one from the front, one from the back.
Keep my real face, body shape, skin tone and proportions exactly. Do not make me more muscular or slimmer.
Pose: standing straight, feet hip-width apart, arms relaxed and a little away from the body, palms facing forward.
Clothes: plain black athletic shorts (add a plain black sports top if I am wearing one). Barefoot. No jewellery, no logos, no text.
Background: plain dark grey-blue (#11141B), soft even studio light, no floor shadow.
Camera: straight on, at chest height. Portrait 9:16 (1080×1920). Top of the head 5% below the top edge, feet 5% above the bottom edge, body centred.
Both pictures must have exactly the same size, pose and framing.
"""

    static let promptAZ = """
Əlavə etdiyim 2 şəkildən (öndən və arxadan) istifadə et. Eyni insanın 2 fotoreal, boy-boyu şəklini yarat: biri öndən, biri arxadan.
Üzümü, bədən formamı, dəri rəngimi və ölçülərimi olduğu kimi saxla. Məni daha əzələli və ya arıq etmə.
Poza: düz dur, ayaqlar çiyin enində, qollar boş və bədəndən bir az aralı, ovuclar önə baxır.
Geyim: sadə qara idman şortu (şəkildə idman topu varsa, sadə qara top). Ayaqyalın. Bəzək, loqo, yazı olmasın.
Fon: sadə tünd boz-mavi (#11141B), yumşaq bərabər işıq, yerdə kölgə olmasın.
Kamera: düz qarşıdan, sinə hündürlüyündə. Şaquli 9:16 (1080×1920). Başın üstü yuxarı kənardan 5%, ayaqlar aşağı kənardan 5% aralı, bədən mərkəzdə.
Hər iki şəklin ölçüsü, pozası və kadrı tam eyni olsun.
"""
}

/// One of the step-1 photos as a JPEG file for the share sheet (Gemini / ChatGPT read it as a picture).
nonisolated struct BodyShotJPEG: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { shot in shot.data }
    }
}

struct BodyPictureWizard: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private enum Slot: Int, Identifiable {
        case shotFront, shotBack, resultFront, resultBack
        var id: Int { rawValue }
        var isFront: Bool { self == .shotFront || self == .resultFront }
        var isResult: Bool { self == .resultFront || self == .resultBack }
    }

    @State private var step = 1
    /// What each slot shows.
    @State private var images: [Slot: UIImage] = [:]
    /// Step 1: upright JPEG for sharing. Step 3: the picked file as it came.
    @State private var files: [Slot: Data] = [:]

    @State private var pickerTarget: Slot?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showPicker = false
    @State private var cameraTarget: Slot?

    @State private var promptInAZ = BodyPictureText.isAZ
    @State private var copied = false

    @State private var preparedFront: Data?
    @State private var preparedBack: Data?
    @State private var previewFront: UIImage?
    @State private var preparing = false
    @State private var failed = false
    @State private var saving = false
    @State private var showInDuo = BodyPictureStore.shared.useInGymDuo

    private var cameraAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
    private var prompt: String { promptInAZ ? BodyPictureText.promptAZ : BodyPictureText.promptEN }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(showsIndicators: false) {
                content
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
            }
            footer
        }
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .interactiveDismissDisabled(saving)
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in loadPicked(item) }
        .fullScreenCover(item: $cameraTarget) { slot in
            FoodPhotoPicker(onCaptured: { img in
                cameraTarget = nil
                if let d = img.jpegData(compressionQuality: 0.9) { Task { await assign(d, to: slot) } }
            }, onCancel: { cameraTarget = nil })
            .ignoresSafeArea()
        }
    }

    // MARK: Header / footer

    private var header: some View {
        ZStack {
            Text(verbatim: "\(step) / 4")
                .font(.pulse(size: 15, weight: .semibold)).monospacedDigit()
                .foregroundColor(Pulse.textSecondary)
            HStack {
                if step > 1 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { step -= 1 }
                    } label: {
                        Label(BodyPictureText.goBack, systemImage: "chevron.left")
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(saving)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(saving)
                .accessibilityLabel(BodyPictureText.close)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private var canGoOn: Bool {
        switch step {
        case 1: return files[.shotFront] != nil && files[.shotBack] != nil
        case 2: return true
        case 3: return files[.resultFront] != nil && files[.resultBack] != nil
        default: return preparedFront != nil && preparedBack != nil && !saving
        }
    }

    private var footer: some View {
        Button(action: primaryAction) {
            ZStack {
                if step == 4 && (saving || preparing) {
                    ProgressView().tint(Pulse.onFill)
                } else {
                    Text(verbatim: step == 4 ? BodyPictureText.save : BodyPictureText.next)
                }
            }
            .font(.pulse(size: 17, weight: .bold))
            .foregroundColor(Pulse.onFill)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(canGoOn ? Pulse.energy : Pulse.energy.opacity(0.35)))
        }
        .buttonStyle(PulsePrimaryPress())
        .disabled(!canGoOn)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .padding(.top, 4)
    }

    private func primaryAction() {
        guard canGoOn else { return }
        Haptics.select()
        if step < 4 {
            withAnimation(.easeInOut(duration: 0.2)) { step += 1 }
            if step == 4, preparedFront == nil { prepare() }
        } else {
            save()
        }
    }

    // MARK: Steps

    @ViewBuilder
    private var content: some View {
        switch step {
        case 1: stepTake
        case 2: stepPrompt
        case 3: stepUpload
        default: stepReady
        }
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.pulse(size: 26, weight: .heavy))
            .foregroundColor(Pulse.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }

    private func line(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.pulse(size: 14))
            .foregroundColor(Pulse.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }

    // 1/4 Şəkil çək
    private var stepTake: some View {
        VStack(spacing: 18) {
            title(BodyPictureText.takePhoto)
            HStack(spacing: 14) {
                takeSlot(.shotFront)
                takeSlot(.shotBack)
            }
            line(BodyPictureText.standStraight)
        }
    }

    private func takeSlot(_ slot: Slot) -> some View {
        Menu {
            if cameraAvailable {
                Button { cameraTarget = slot } label: { Label(BodyPictureText.camera, systemImage: "camera") }
            }
            Button { openPhotos(for: slot) } label: { Label(BodyPictureText.photos, systemImage: "photo.on.rectangle") }
        } label: {
            slotView(slot)
        }
    }

    // 2/4 AI ilə şəklin
    private var stepPrompt: some View {
        VStack(spacing: 14) {
            HStack(alignment: .bottom) {
                title(BodyPictureText.withAI)
                Picker("", selection: $promptInAZ) {
                    Text(verbatim: "EN").tag(false)
                    Text(verbatim: "AZ").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 104)
                .accessibilityLabel(Text(verbatim: "EN / AZ"))
            }
            ScrollView {
                Text(verbatim: prompt)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(Pulse.textSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(height: 210)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Pulse.surfaceFallback))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 0.5))

            Button {
                UIPasteboard.general.string = prompt
                Haptics.success()
                copied = true
            } label: {
                Label(copied ? BodyPictureText.copied : BodyPictureText.copyPrompt,
                      systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.pulse(size: 16, weight: .bold))
                    .foregroundColor(Pulse.energy)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Pulse.energy.opacity(0.14)))
            }
            .buttonStyle(PulsePress())
            .onChange(of: promptInAZ) { _, _ in copied = false }

            ShareLink(items: sharedShots, subject: Text(verbatim: "Paya"), message: Text(verbatim: prompt),
                      preview: { shot in
                          SharePreview(BodyPictureText.takePhoto, image: Image(uiImage: UIImage(data: shot.data) ?? UIImage()))
                      }) {
                Label(BodyPictureText.sendBoth, systemImage: "square.and.arrow.up")
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Pulse.surfaceFallback))
            }
            .buttonStyle(PulsePress())

            HStack(spacing: 10) {
                appChip("Gemini", url: "https://gemini.google.com/app")
                appChip("ChatGPT", url: "https://chatgpt.com")
                Spacer(minLength: 0)
            }
            line(BodyPictureText.saveToPhotos)
        }
    }

    private var sharedShots: [BodyShotJPEG] {
        [files[.shotFront], files[.shotBack]].compactMap { $0 }.map { BodyShotJPEG(data: $0) }
    }

    private func appChip(_ name: String, url: String) -> some View {
        Button {
            if let u = URL(string: url) { openURL(u) }
        } label: {
            HStack(spacing: 5) {
                Text(verbatim: name)
                Image(systemName: "arrow.up.right").font(.pulse(size: 11, weight: .bold))
            }
            .font(.pulse(size: 14, weight: .semibold))
            .foregroundColor(Pulse.textPrimary)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(Capsule().fill(Pulse.surfaceElevatedFallback))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // 3/4 Nəticəni yüklə
    private var stepUpload: some View {
        VStack(spacing: 18) {
            title(BodyPictureText.upload)
            HStack(spacing: 14) {
                Button { openPhotos(for: .resultFront) } label: { slotView(.resultFront) }.buttonStyle(PulsePress())
                Button { openPhotos(for: .resultBack) } label: { slotView(.resultBack) }.buttonStyle(PulsePress())
            }
        }
    }

    // 4/4 Hazırdır
    private var stepReady: some View {
        VStack(spacing: 18) {
            title(BodyPictureText.ready)
            ZStack {
                if let previewFront {
                    // The real muscle map on the new picture, chest and shoulders lit as an example.
                    BodyFigureView(isFront: true, regionColors: [.chest: Pulse.energy, .frontDelts: Pulse.energy],
                                   fillOpacity: 0.6, height: 360, art: .own, ownImage: previewFront)
                } else if failed {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.pulse(size: 28, weight: .semibold))
                            .foregroundColor(Pulse.warning)
                        line(BodyPictureText.didNotWork)
                    }
                } else {
                    ProgressView().tint(Pulse.energy)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 360)
            .background(
                RadialGradient(colors: [Pulse.energy.opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: 190)
            )

            Toggle(isOn: $showInDuo) {
                Text(verbatim: BodyPictureText.showInDuo)
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
            }
            .tint(Pulse.energy)
            .frame(minHeight: 44)
            .payaCard(padding: 14)
        }
    }

    // MARK: Slots

    private func slotView(_ slot: Slot) -> some View {
        let picture = images[slot]
        let label = slot.isFront ? BodyPictureText.front : BodyPictureText.back
        return Color.clear
            .aspectRatio(9.0 / 16.0, contentMode: .fit)
            .overlay {
                if let picture {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFill()
                } else {
                    // Grey standard figure as a guide for the pose.
                    Image(slot.isFront ? "anatomy_front" : "anatomy_back")
                        .resizable()
                        .scaledToFit()
                        .saturation(0)
                        .opacity(0.3)
                        .padding(.horizontal, 18)
                        .padding(.top, 14)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 4) {
                    Text(verbatim: label)
                    if picture != nil { Image(systemName: "checkmark") }
                }
                .font(.pulse(size: 14, weight: .semibold))
                .foregroundColor(picture != nil ? Pulse.energy : Pulse.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(Color.black.opacity(0.5))
            }
            .overlay {
                if picture == nil {
                    Image(systemName: slot.isResult ? "photo.badge.plus" : "camera.fill")
                        .font(.pulse(size: 22, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                }
            }
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(picture != nil ? Pulse.energy : Color.white.opacity(0.08), lineWidth: picture != nil ? 1.5 : 1))
            .frame(maxWidth: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityAddTraits(.isButton)
    }

    // MARK: Picking

    private func openPhotos(for slot: Slot) {
        pickerTarget = slot
        showPicker = true
    }

    private func loadPicked(_ item: PhotosPickerItem?) {
        guard let item, let target = pickerTarget else { return }
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            pickerItem = nil
            guard let data else { return }
            await assign(data, to: target)
        }
    }

    /// Reads a photo (any format, any orientation) into a slot.
    private func assign(_ data: Data, to slot: Slot) async {
        let jpeg = await Task.detached(priority: .userInitiated) { BodyPictureProcessor.jpeg(data) }.value
        guard let jpeg, let img = UIImage(data: jpeg) else { return }
        images[slot] = img
        // Step 1 photos are shared as upright JPEGs; step 3 results keep the original file (PNG may carry transparency).
        files[slot] = slot.isResult ? data : jpeg
        if slot.isResult {
            preparedFront = nil; preparedBack = nil; previewFront = nil; failed = false
        }
    }

    // MARK: Save

    /// Cuts the person out of both results and fits them to the muscle map (off the main thread).
    private func prepare() {
        guard let f = files[.resultFront], let b = files[.resultBack], !preparing else { return }
        preparing = true
        failed = false
        Task {
            async let pf = BodyPictureProcessor.prepareInBackground(f)
            async let pb = BodyPictureProcessor.prepareInBackground(b)
            let rf = await pf
            let rb = await pb
            preparing = false
            guard let rf, let rb, let img = UIImage(data: rf) else {
                failed = true
                return
            }
            preparedFront = rf
            preparedBack = rb
            previewFront = img
        }
    }

    private func save() {
        guard let f = preparedFront, let b = preparedBack, !saving else { return }
        saving = true
        Task {
            let store = BodyPictureStore.shared
            let ok = await store.savePrepared(front: f, back: b)
            store.useInGymDuo = showInDuo
            saving = false
            if ok {
                Haptics.success()
                dismiss()
            } else {
                failed = true
                previewFront = nil
            }
        }
    }
}

// MARK: - Profile › Bədən şəklim (when a picture exists)

struct BodyPictureSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var store = BodyPictureStore.shared
    @State private var showWizard = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    HStack(spacing: 14) {
                        picture(front: true)
                        picture(front: false)
                    }
                    Text(verbatim: BodyPictureText.onlyThisPhone)
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textTertiary)
                        .frame(maxWidth: .infinity)

                    Toggle(isOn: $store.useInGymDuo) {
                        Text(verbatim: BodyPictureText.showInDuo)
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                    }
                    .tint(Pulse.energy)
                    .frame(minHeight: 44)
                    .payaCard(padding: 14)

                    HStack(spacing: 12) {
                        Button { showWizard = true } label: {
                            Label(BodyPictureText.change, systemImage: "arrow.triangle.2.circlepath")
                                .font(.pulse(size: 16, weight: .bold))
                                .foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Pulse.energy))
                        }
                        .buttonStyle(PulsePrimaryPress())
                        Button { confirmDelete = true } label: {
                            Label(BodyPictureText.delete, systemImage: "trash")
                                .font(.pulse(size: 16, weight: .semibold))
                                .foregroundColor(Pulse.criticalText)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Pulse.surfaceFallback))
                        }
                        .buttonStyle(PulsePress())
                    }
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BodyPictureText.myPicture)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(BodyPictureText.close) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .sheet(isPresented: $showWizard) { BodyPictureWizard() }
        .confirmationDialog(BodyPictureText.deleteQuestion, isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(BodyPictureText.delete, role: .destructive) {
                store.delete()
                dismiss()
            }
            Button(BodyPictureText.cancel, role: .cancel) {}
        }
    }

    private func picture(front: Bool) -> some View {
        Color.clear
            .aspectRatio(BodyArt.ownSize.width / BodyArt.ownSize.height, contentMode: .fit)
            .overlay {
                if let img = store.image(front: front) {
                    Image(uiImage: img).resizable().scaledToFit()
                }
            }
            .overlay(alignment: .bottom) {
                Text(verbatim: front ? BodyPictureText.front : BodyPictureText.back)
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                    .padding(.bottom, 6)
            }
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Pulse.surfaceFallback))
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: front ? BodyPictureText.front : BodyPictureText.back))
    }
}
