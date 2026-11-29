import SwiftUI
import PhotosUI
import UIKit

/// 系统相册选择器（PHPicker）。只选图片、单选、不需要相册权限弹窗：
/// 选中的图由系统在进程外读好再交给我们，App 拿不到整个相册。
struct CoverPicker: UIViewControllerRepresentable {
    var onPick: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        config.preferredAssetRepresentationMode = .current
        let vc = PHPickerViewController(configuration: config)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: PHPickerViewController, context: Context) {
        context.coordinator.onPick = onPick
    }

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        var onPick: (UIImage?) -> Void
        init(onPick: @escaping (UIImage?) -> Void) { self.onPick = onPick }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else {
                onPick(nil)
                return
            }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                let image = object as? UIImage
                DispatchQueue.main.async { self.onPick(image) }
            }
        }
    }
}

/// 包成 sheet：选完先交给回调，再关掉自己。
struct CoverPickerSheet: View {
    var onPick: (UIImage?) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        CoverPicker { image in
            if let image = image { onPick(image) }
            dismiss()
        }
        .ignoresSafeArea()
    }
}

/// 书籍封面展示：有自定义图就用图，没有就用排版生成的默认封面。
struct BookCoverArt: View {
    let book: Book
    var image: UIImage?
    var cornerRadius: CGFloat = 14
    var titleSize: CGFloat = 17
    var showsMeta = true
    var inset: CGFloat = 14

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Ink.surface)

                VStack(alignment: .leading, spacing: 0) {
                    if showsMeta {
                        HStack {
                            Eyebrow(text: book.format.label)
                            Spacer()
                            if book.started {
                                Text("\(Int(book.progress * 100))%")
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundColor(Ink.faint)
                            }
                        }
                    }
                    Spacer(minLength: 12)
                    Hairline()
                        .padding(.bottom, 10)
                    Text(book.title)
                        .font(.system(size: titleSize, weight: .medium, design: .serif))
                        .foregroundColor(Ink.black)
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if !book.author.isEmpty {
                        Text(book.author)
                            .font(.system(size: 10.5))
                            .foregroundColor(Ink.dim)
                            .lineLimit(1)
                            .padding(.top, 5)
                    }
                }
                .padding(inset)
            }

            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Ink.line, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
