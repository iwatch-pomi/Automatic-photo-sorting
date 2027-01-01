import CoreImage.CIFilterBuiltins
import Photos
import UIKit

/// App Store のページへのリンク。
enum AppLinks {
    /// アプリからの共有で使うリンク（App Store Connect のキャンペーン「share」で計測する）。
    static let share = URL(string: "https://apps.apple.com/app/apple-store/id6779217541?pt=129023686&ct=share&mt=8")!
    static let writeReview = URL(string: "https://apps.apple.com/jp/app/id6779217541?action=write-review")!

    /// `share` の QR コード。
    static let shareQRCode: UIImage? = {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(share.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }()
}

/// 写真の共有・出力に関する共通ロジック。
/// PhotoGridView（写真単位）・SessionListView（授業回単位）・PhotoDetailView（1枚）から利用する。
enum PhotoShareService {
    /// 画像共有時の最大枚数（AirDrop / メッセージ等の負荷を考慮）
    static let maxShareCount = 20

    /// 帯を付けた画像の最大長辺(px)。板書の文字が読める解像度を保ちつつメモリを抑える。
    private static let maxLongEdge: CGFloat = 3000

    /// 共有用の画像を作る（保存写真があればそれを使用）。
    /// 設定がオンなら、写真の下に授業名・日付・アプリ名の帯を足す。QRコードは1枚目だけに付ける。
    static func loadImages(items: [(photo: AlbumPhoto, title: String)]) async -> [UIImage] {
        let addsCaption = AppSettings.shared.addsShareCaption
        var images: [UIImage] = []
        for item in items {
            guard let image = await item.photo.loadFullImage() else { continue }
            guard addsCaption else {
                images.append(image)
                continue
            }
            let date = item.photo.creationDate.map { AppDateFormatters.mdJP.string(from: $0) } ?? ""
            let showsQRCode = images.isEmpty
            images.append(autoreleasepool {
                captioned(image, title: item.title, date: date, showsQRCode: showsQRCode)
            })
        }
        return images
    }

    /// 写真に添えるメッセージ。
    static func message(title: String, count: Int) -> String {
        let text = "\(title) の板書 \(count)枚をコマフォトで共有 📸"
        guard AppSettings.shared.addsShareCaption else { return text }
        return text + "\n板書の写真を、授業ごとに自動で整理するアプリ\n\(AppLinks.share.absoluteString)"
    }

    /// PDF に授業名のファイル名を付ける。書き出せないときは PDF データのまま共有する。
    static func pdfShareItem(data: Data, title: String) -> Any {
        let invalid = CharacterSet(charactersIn: "/:\\").union(.newlines)
        let name = title.components(separatedBy: invalid).joined(separator: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name.prefix(40))_コマフォト.pdf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return data
        }
    }

    /// 写真の下に白い帯を足す。板書が隠れないよう、写真の上には何も重ねない。
    private static func captioned(_ image: UIImage, title: String, date: String, showsQRCode: Bool) -> UIImage {
        let longEdge = max(image.size.width, image.size.height)
        guard longEdge > 0 else { return image }
        let ratio = min(1, maxLongEdge / longEdge)
        let photo = CGSize(width: (image.size.width * ratio).rounded(),
                           height: (image.size.height * ratio).rounded())
        let unit = min(photo.width, photo.height) * 0.11
        let qrCode = showsQRCode ? AppLinks.shareQRCode : nil
        let band = (qrCode == nil ? unit : unit * 1.6).rounded()
        let padding = unit * 0.3

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: photo.width, height: photo.height + band)
        let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: photo))

            let centerY = photo.height + band / 2
            var right = photo.width - padding
            if let qrCode {
                let side = band * 0.9
                ctx.cgContext.interpolationQuality = .none
                qrCode.draw(in: CGRect(x: right - side, y: centerY - side / 2, width: side, height: side))
                right -= side + padding
            }

            // 右：アプリ名（帯の右端にそろえる）
            let brandWidth = min(unit * 4.4, photo.width * 0.38)
            let brandX = right - brandWidth
            drawLines(top: "コマフォト", bottom: "板書を授業ごとに自動整理",
                      topColor: UIColor(red: 0.09, green: 0.42, blue: 0.60, alpha: 1),
                      unit: unit, rect: CGRect(x: brandX, y: centerY - unit / 2, width: brandWidth, height: unit),
                      alignment: .right)
            // 左：授業名と日付
            drawLines(top: title, bottom: date, topColor: UIColor(white: 0.15, alpha: 1),
                      unit: unit, rect: CGRect(x: padding, y: centerY - unit / 2,
                                               width: max(0, brandX - padding * 2), height: unit),
                      alignment: .left)
        }
        return UIImage(data: data) ?? image
    }

    private static func drawLines(top: String, bottom: String, topColor: UIColor, unit: CGFloat,
                                  rect: CGRect, alignment: NSTextAlignment) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineBreakMode = .byTruncatingTail
        (top as NSString).draw(
            in: CGRect(x: rect.minX, y: rect.minY + unit * 0.1, width: rect.width, height: unit * 0.46),
            withAttributes: [.font: UIFont.systemFont(ofSize: unit * 0.34, weight: .bold),
                             .foregroundColor: topColor, .paragraphStyle: style])
        (bottom as NSString).draw(
            in: CGRect(x: rect.minX, y: rect.minY + unit * 0.57, width: rect.width, height: unit * 0.32),
            withAttributes: [.font: UIFont.systemFont(ofSize: unit * 0.22, weight: .medium),
                             .foregroundColor: UIColor(white: 0.45, alpha: 1), .paragraphStyle: style])
    }
}
