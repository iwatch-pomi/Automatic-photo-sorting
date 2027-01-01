import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

/// App Store のページへのリンク。
enum AppLinks {
    static let store = URL(string: "https://apps.apple.com/jp/app/id6779217541")!
    static let writeReview = URL(string: "https://apps.apple.com/jp/app/id6779217541?action=write-review")!
}

/// シェア画像を描くためのデータ。画面側の状態に依存しないよう、表示に必要な値だけを持つ。
struct TimetableShareData: Identifiable {
    struct Row: Identifiable {
        let id: Int
        let label: String
        let start: String
    }
    struct Entry: Identifiable {
        let id: String
        let name: String
        let room: String
        let color: Color
        let day: Int        // 1=月 … 6=土
        let firstRow: Int
        let rowCount: Int
    }

    let id = UUID()
    let title: String
    let days: [Int]
    let rows: [Row]
    let entries: [Entry]
}

/// 時間割を画像にしてシェアするシート。
/// 教室は居場所の手がかりになるため、初期状態では画像に載せない。教員名は載せない。
struct TimetableShareView: View {
    let data: TimetableShareData
    @Environment(\.dismiss) private var dismiss
    @State private var showsRooms = false
    @State private var shareImage: ShareImage?

    private struct ShareImage: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                GeometryReader { geo in
                    let scale = min(geo.size.width / TimetableShareCard.size.width,
                                    geo.size.height / TimetableShareCard.size.height)
                    TimetableShareCard(data: data, showsRooms: showsRooms)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .scaleEffect(scale)
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                Toggle("教室も載せる", isOn: $showsRooms)
                    .tint(Color.appGreen)
                    .foregroundStyle(Color.appTextPrimary)

                Text("SNSに載せると、授業の時間が知らない人にも見えます。公開する範囲にご注意ください。")
                    .font(.caption)
                    .foregroundStyle(Color.appTextSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: share) {
                    Label("画像をシェア", systemImage: "square.and.arrow.up")
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Color.appGreen)
                        .foregroundStyle(Color.appOnAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(20)
            .background(Color.appBackground)
            .navigationTitle("時間割をシェア")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
            .sheet(item: $shareImage) { ShareSheet(items: [$0.image]) }
        }
    }

    private func share() {
        let renderer = ImageRenderer(content: TimetableShareCard(data: data, showsRooms: showsRooms))
        renderer.scale = 3      // 360×640pt → 1080×1920px（ストーリーの標準サイズ）
        renderer.isOpaque = true
        guard let image = renderer.uiImage else { return }
        shareImage = ShareImage(image: image)
    }
}

/// シェア用の縦長カード（9:16）。上下はストーリーのボタン類に隠れるため余白を広く取る。
struct TimetableShareCard: View {
    static let size = CGSize(width: 360, height: 640)

    let data: TimetableShareData
    let showsRooms: Bool

    private let labelWidth: CGFloat = 32
    private let gridWidth: CGFloat = 312
    private let gridHeight: CGFloat = 330

    private var colWidth: CGFloat { (gridWidth - labelWidth) / CGFloat(max(data.days.count, 1)) }
    private var rowHeight: CGFloat { min(66, gridHeight / CGFloat(max(data.rows.count, 1))) }

    var body: some View {
        VStack(spacing: 14) {
            Text(data.title)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color.appOnAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: labelWidth, height: 18)
                    ForEach(data.days, id: \.self) { day in
                        Text(WeekdayHelper.shortName(for: day))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.appTextSecondary)
                            .frame(width: colWidth, height: 18)
                    }
                }
                grid
            }
            .padding(10)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))

            footer
        }
        .padding(.horizontal, 14)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color.appGreen)
    }

    private var grid: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(data.rows) { row in
                    VStack(spacing: 1) {
                        Text(row.label).font(.system(size: 12, weight: .semibold))
                        Text(row.start).font(.system(size: 8))
                    }
                    .foregroundStyle(Color.appTextSecondary)
                    .frame(width: labelWidth, height: rowHeight)
                }
            }
            ForEach(data.entries) { entry in
                card(entry)
                    .frame(width: colWidth - 3, height: rowHeight * CGFloat(entry.rowCount) - 3)
                    .offset(x: labelWidth + colWidth * CGFloat(entry.day - 1) + 1.5,
                            y: rowHeight * CGFloat(entry.firstRow) + 1.5)
            }
        }
        .frame(width: gridWidth, height: rowHeight * CGFloat(data.rows.count), alignment: .topLeading)
    }

    private func card(_ entry: TimetableShareData.Entry) -> some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(entry.color)
            .overlay {
                VStack(spacing: 2) {
                    Text(entry.name)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.7)
                    if showsRooms, !entry.room.isEmpty {
                        Text(entry.room)
                            .font(.system(size: 8))
                            .foregroundStyle(.black.opacity(0.55))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .padding(2)
            }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if let qr = Self.qrCode {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 52, height: 52)
                    .padding(5)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("コマフォト")
                    .font(.system(size: 17, weight: .bold))
                Text("板書の写真を、授業ごとに自動で整理")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(Color.appOnAccent)
        }
    }

    /// App Store ページの QR コード。
    private static let qrCode: UIImage? = {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(AppLinks.store.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }()
}
