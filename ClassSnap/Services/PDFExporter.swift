import UIKit
import Photos

struct PDFExporter {

    /// PDF描画用の最大長辺(px)。A4@2x相当で、板書の文字が読める解像度を保ちつつメモリを抑える。
    private static let maxImageLongEdge: CGFloat = 2048

    static func export(photos: [AlbumPhoto], title: String) async -> Data? {
        // 全フル解像度画像を同時にメモリ展開すると枚数次第で数GBに達しクラッシュするため、
        // 1枚ずつ縮小して圧縮データ(JPEG)で保持し、描画時に1枚ずつ展開する。
        var imageDatas: [Data] = []
        for photo in photos {
            guard let img = await photo.loadFullImage() else { continue }
            let data = autoreleasepool { () -> Data? in
                downsampled(img, maxLongEdge: maxImageLongEdge)
                    .jpegData(compressionQuality: 0.85)
            }
            if let data { imageDatas.append(data) }
        }

        guard !imageDatas.isEmpty else { return nil }

        // A4 縦 (pt): 595 × 842
        let pageSize = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 24

        let addsCaption = AppSettings.shared.addsShareCaption
        let renderer = UIGraphicsPDFRenderer(bounds: pageSize)
        let data = renderer.pdfData { ctx in

            // タイトルページ
            ctx.beginPage()
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 22, weight: .bold),
                .foregroundColor: UIColor.black
            ]
            let dateStr = DateFormatter.localizedString(
                from: Date(), dateStyle: .medium, timeStyle: .none)
            let titleText = "\(title)\n\(dateStr)"
            titleText.draw(
                with: CGRect(x: margin, y: margin, width: pageSize.width - margin * 2, height: 100),
                options: .usesLineFragmentOrigin,
                attributes: titleAttrs,
                context: nil
            )
            if addsCaption { drawAppCard(in: ctx, pageSize: pageSize) }

            // 写真ページ (1枚/ページ)。デコードはページ描画時に1枚ずつ行い、描画後に解放する。
            for imageData in imageDatas {
                autoreleasepool {
                    guard let image = UIImage(data: imageData) else { return }
                    ctx.beginPage()
                    let availW = pageSize.width - margin * 2
                    let availH = pageSize.height - margin * 2
                    let scale = min(availW / image.size.width, availH / image.size.height)
                    let drawW = image.size.width * scale
                    let drawH = image.size.height * scale
                    let drawX = margin + (availW - drawW) / 2
                    let drawY = margin + (availH - drawH) / 2
                    image.draw(in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))
                    if addsCaption {
                        // 下の余白に収め、写真には重ねない
                        ("\(title)  |  コマフォトで整理" as NSString).draw(
                            in: CGRect(x: margin, y: pageSize.height - 18, width: availW, height: 12),
                            withAttributes: [.font: UIFont.systemFont(ofSize: 8),
                                             .foregroundColor: UIColor.gray])
                    }
                }
            }
        }
        return data
    }

    /// 表紙に載せるアプリの紹介（タップで App Store を開く）。
    /// PDF のリンクは座標の上下が反転して扱われることがあるため、反転しても位置が変わらないよう
    /// ページの上下中央に置く。
    private static func drawAppCard(in ctx: UIGraphicsPDFRendererContext, pageSize: CGRect) {
        let card = CGRect(x: pageSize.midX - 190, y: pageSize.midY - 60, width: 380, height: 120)
        UIColor(red: 0.91, green: 0.96, blue: 0.99, alpha: 1).setFill()
        UIBezierPath(roundedRect: card, cornerRadius: 16).fill()
        AppLinks.shareQRCode?.draw(in: CGRect(x: card.minX + 16, y: card.minY + 16, width: 88, height: 88))

        let textX = card.minX + 120
        func draw(_ text: String, y: CGFloat, size: CGFloat, weight: UIFont.Weight, color: UIColor) {
            (text as NSString).draw(at: CGPoint(x: textX, y: card.minY + y),
                                    withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: weight),
                                                     .foregroundColor: color])
        }
        draw("コマフォトで整理しました", y: 26, size: 17, weight: .bold, color: .black)
        draw("板書の写真を、授業ごとに自動で整理", y: 54, size: 12, weight: .regular, color: .darkGray)
        draw("App Storeで見る ›", y: 78, size: 13, weight: .semibold,
             color: UIColor(red: 0.09, green: 0.42, blue: 0.60, alpha: 1))
        ctx.setURL(AppLinks.share, for: card)
    }

    /// 長辺が maxLongEdge を超える画像を縮小する（向きの正規化も兼ねる）
    private static func downsampled(_ image: UIImage, maxLongEdge: CGFloat) -> UIImage {
        let longEdge = max(image.size.width, image.size.height)
        guard longEdge > 0 else { return image }
        let ratio = min(1, maxLongEdge / longEdge)
        let newSize = CGSize(width: image.size.width * ratio,
                             height: image.size.height * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
