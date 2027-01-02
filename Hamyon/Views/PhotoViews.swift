import PhotosUI
import SwiftUI

#if os(iOS)
import UIKit
#endif

struct PhotoViewing: Identifiable {
    let id = UUID()
    let names: [String]
    var index: Int
}

/// The photos of a record in its form: the pictures with a cross on each, and the buttons that add more.
struct PhotoAttachments: View {
    @Binding var names: [String]
    /// The full-size viewer and the camera are shown by the form around this view, not from inside its list rows.
    @Binding var viewing: PhotoViewing?
    @Binding var takingPhoto: Bool
    /// Told about every file saved here, so a cancelled form can remove them again.
    var onAdded: (String) -> Void = { _ in }
    /// Asked for when the free room is used up; the form shows the subscription screen.
    var onLimit: () -> Void = {}
    /// Two big buttons side by side, on the last step of a new record; otherwise rows of a form.
    var inline = false

    @State private var picked: [PhotosPickerItem] = []
    @State private var problem: String?
    /// Photos from iCloud are downloaded first, and that can take a while.
    @State private var loading = false

    static func megabytes(_ bytes: Int) -> Int { bytes / 1_048_576 }

    private var room: Int { max(0, Record.maxPhotos - names.count) }

    var body: some View {
        Group {
            if !names.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(names.enumerated()), id: \.element) { index, name in
                            ZStack(alignment: .topTrailing) {
                                Button { viewing = PhotoViewing(names: names, index: index) } label: { PhotoThumb(name: name) }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Фото \(index + 1)")
                                Button { names.removeAll { $0 == name } } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.app(.title3))
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .black.opacity(0.55))
                                }
                                .buttonStyle(.plain)
                                .padding(4)
                                .accessibilityLabel("Убрать фото \(index + 1)")
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            if room > 0 && PhotoStore.isFull && !Entitlements.shared.isPlus {
                Button { onLimit() } label: {
                    Label("Место для фото закончилось (\(Entitlements.freePhotoBytes / 1_048_576) МБ). Оформите подписку", systemImage: "lock.fill")
                }
                .foregroundStyle(Palette.accent)
            } else if room > 0 && PhotoStore.isFull {
                Text("Фото занимают \(Self.megabytes(PhotoStore.totalBytes())) МБ — это предел. Удалите старые фото в «Настройки → Данные», чтобы добавить новые.")
                    .font(.app(.footnote)).foregroundStyle(Palette.note)
            } else if room > 0, inline {
                HStack(spacing: 8) {
                    #if os(iOS)
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { takingPhoto = true } label: { bigButton(tr("Снять"), "camera.fill") }
                    }
                    #endif
                    PhotosPicker(selection: $picked, maxSelectionCount: room, matching: .images) {
                        bigButton(tr("Из галереи"), "photo.on.rectangle", waiting: loading)
                    }
                    .disabled(loading)
                }
                .buttonStyle(.plain)
            } else if room > 0 {
                PhotosPicker(selection: $picked, maxSelectionCount: room, matching: .images) {
                    Label { Text("Фото из галереи") } icon: { WaitingIcon("photo.on.rectangle", waiting: loading) }
                }
                .disabled(loading)
                #if os(iOS)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { takingPhoto = true } label: { Label("Снять фото", systemImage: "camera") }
                }
                #endif
            } else {
                Text("Фото: \(names.count) из \(Record.maxPhotos). Больше к записи не прикрепить.").font(.app(.footnote)).foregroundStyle(Palette.note)
            }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            loading = true
            Task {
                defer { loading = false }
                for item in items {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { problem = tr("Не удалось прочитать фото."); continue }
                    add(data)
                }
            }
        }
        .alert(tr("Фото"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button(tr("Понятно"), role: .cancel) {}
        } message: { Text(problem ?? "") }
    }

    private func bigButton(_ title: String, _ icon: String, waiting: Bool = false) -> some View {
        Label { Text(title) } icon: { WaitingIcon(icon, waiting: waiting) }
            .font(.app(size: 15, weight: .semibold))
            .foregroundStyle(Palette.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
    }

    private func add(_ data: Data) {
        guard names.count < Record.maxPhotos else { return }
        guard !PhotoStore.isFull else {
            if Entitlements.shared.isPlus { problem = tr("Фото занимают слишком много места. Удалите старые в «Настройки → Данные».") } else { onLimit() }
            return
        }
        guard let name = PhotoStore.save(data) else { problem = tr("Не удалось сохранить фото."); return }
        names.append(name)
        onAdded(name)
    }
}

extension View {
    /// Shows the photo viewer and the camera over a form. Presented from the form itself: a cover opened from a list row takes its sheet down with it.
    func photoCovers(viewing: Binding<PhotoViewing?>, camera: Binding<Bool>, onCameraImage: @escaping (Data) -> Void) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: camera) { CameraPicker(onImage: onCameraImage).ignoresSafeArea() }
            .fullScreenCover(item: viewing) { PhotoViewer(names: $0.names, start: $0.index) }
        #else
        sheet(item: viewing) { PhotoViewer(names: $0.names, start: $0.index).frame(minWidth: 760, minHeight: 560) }
        #endif
    }
}

/// A small square picture.
struct PhotoThumb: View {
    let name: String
    var side: CGFloat = 76

    var body: some View {
        Group {
            if let image = PhotoStore.image(named: name, maxPixel: 400) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.secondary.opacity(0.15)
                    Image(systemName: "photo").foregroundStyle(Palette.note)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.cardStroke) }
    }
}

/// The photos full size, one page each; pinch to zoom, double tap to put it back.
struct PhotoViewer: View {
    let names: [String]
    let start: Int
    @Environment(\.dismiss) private var dismiss
    @State private var current: String?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(names, id: \.self) { name in
                        PhotoPage(name: name)
                            .containerRelativeFrame(.horizontal)
                            .id(name)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.app(.title))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .white.opacity(0.25))
                    .padding(16)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Закрыть")
        }
        .onAppear { current = names.indices.contains(start) ? names[start] : names.first }
        .preferredColorScheme(.dark)
    }
}

private struct PhotoPage: View {
    let name: String
    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1

    var body: some View {
        Group {
            if let image = PhotoStore.image(named: name, maxPixel: 2000) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { scale = min(5, max(1, baseScale * $0.magnification)) }
                            .onEnded { _ in baseScale = scale }
                    )
                    .onTapGesture(count: 2) { withAnimation { scale = 1; baseScale = 1 } }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.badge.exclamationmark").font(.app(.largeTitle))
                    Text("Фото недоступно").font(.app(.subheadline))
                }
                .foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#if os(iOS)
/// The system camera.
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) { parent.onImage(data) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
#endif
