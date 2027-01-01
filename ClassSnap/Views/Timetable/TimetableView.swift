import SwiftUI

struct TimetableView: View {
    let stores: AppStores
    @State private var showAddClass = false
    @State private var showSettings = false
    @State private var editingSchedule: ClassSchedule?
    @State private var prefillSlot: PrefillSlot?
    @State private var shareData: TimetableShareData?

    /// 時間割の空きセルをタップしたときに「授業を追加」へ渡す初期値。
    struct PrefillSlot: Identifiable {
        let id = UUID()
        let day: Int
        let periodID: Int?      // コマ運用時のコマID（自動生成行では nil）
        let startSeconds: Int
        let endSeconds: Int
    }

    // MARK: - Layout constants
    private let periodColumnWidth: CGFloat = 46
    private let periodRowHeight: CGFloat = 88

    // MARK: - Card color palette
    // 授業セルの色は共有パレット（ClassColorPalette）を参照。
    private let palette: [Color] = ClassColorPalette.colors

    // MARK: - Period row model

    private struct PeriodRow: Identifiable {
        let id: Int
        let label: String
        let startSeconds: Int
        let endSeconds: Int

        var startDisplay: String { TimeFormat.hm(startSeconds) }
        var endDisplay: String   { TimeFormat.hm(endSeconds) }
    }

    // MARK: - Computed helpers

    private var allSchedules: [ClassSchedule] { stores.schedule.schedulesForSelectedTerm }

    private var periodRows: [PeriodRow] {
        if ClassPeriodStore.shared.hasPeriods {
            return ClassPeriodStore.shared.periods.map { p in
                PeriodRow(id: p.id, label: "\(p.id)", startSeconds: p.startSeconds, endSeconds: p.endSeconds)
            }
        }
        // Auto-derive from schedule start times when no periods are configured
        let uniqueStarts = Set(allSchedules.flatMap { sch in
            sch.daysOfWeek.map { sch.startTime(for: $0) }
        }).sorted()
        return uniqueStarts.enumerated().map { (idx, startSec) in
            let endSec = allSchedules.flatMap { sch in
                sch.daysOfWeek.compactMap { day -> Int? in
                    guard sch.startTime(for: day) == startSec else { return nil }
                    return sch.endTime(for: day)
                }
            }.max() ?? (startSec + 5400)
            return PeriodRow(id: idx + 1, label: "\(idx + 1)", startSeconds: startSec, endSeconds: endSec)
        }
    }

    private func colorFor(_ schedule: ClassSchedule) -> Color {
        // ユーザーが選んだ色を優先。未設定（既存授業）は並び順ベースの自動割当にフォールバック。
        if let i = schedule.colorIndex, palette.indices.contains(i) {
            return palette[i]
        }
        let idx = allSchedules.firstIndex(where: { $0.id == schedule.id }) ?? 0
        return palette[idx % palette.count]
    }

    /// 表示する曜日の列（土曜は授業があるときだけ）。
    private var dayColumns: ClosedRange<Int> {
        ClassDays.columns(for: allSchedules.flatMap(\.daysOfWeek))
    }

    private var todayAppDay: Int {
        Calendar(identifier: .gregorian).component(.weekday, from: Date()) - 1
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !stores.term.terms.isEmpty {
                    HStack(spacing: 10) {
                        termPickerView
                        TermReorderInfoButton()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
                    Divider().opacity(0.3)
                }

                dayHeader
                Divider().opacity(0.3)

                if stores.schedule.schedules.isEmpty {
                    ContentUnavailableView(
                        "授業が登録されていません",
                        systemImage: "calendar.badge.plus",
                        description: Text("右上の + ボタンから授業を追加してください。")
                    )
                } else if allSchedules.isEmpty {
                    ContentUnavailableView(
                        "この学期には授業がありません",
                        systemImage: "calendar.badge.exclamationmark",
                        description: Text("授業登録時に学期を選択してください。")
                    )
                } else {
                    periodGrid
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.appBackground)
            .onAppear { ensureTermSelected() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(Color.appTextPrimary)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("時間割")
                        .font(.headline)
                        .foregroundStyle(Color.appTextPrimary)
                }
                if !allSchedules.isEmpty {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button { shareData = makeShareData() } label: {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(Color.appTextPrimary)
                        }
                        .accessibilityLabel("時間割をシェア")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showAddClass = true } label: {
                        Image(systemName: "plus")
                            .foregroundStyle(Color.appTextPrimary)
                    }
                }
            }
            .sheet(isPresented: $showAddClass) { AddClassView(stores: stores) }
            .sheet(item: $editingSchedule) { EditClassView(stores: stores, schedule: $0) }
            .sheet(item: $prefillSlot) { slot in
                AddClassView(stores: stores,
                             prefillDay: slot.day,
                             prefillPeriodID: slot.periodID,
                             prefillStartSeconds: slot.startSeconds,
                             prefillEndSeconds: slot.endSeconds)
            }
            .sheet(isPresented: $showSettings) { ProfileView(stores: stores) }
            .sheet(item: $shareData) { TimetableShareView(data: $0) }
        }
    }

    // MARK: - Term chip picker

    /// 学期チップ。並び替えは「設定 → 学期の設定」のリスト（ドラッグハンドル）で行う。
    /// 「全期間」チップは廃止し、常にいずれかの学期を選択した状態にする。
    private var termPickerView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(stores.term.terms, id: \.id) { term in
                    TermChipButton(label: term.name,
                                   isSelected: stores.term.selectedTermID == term.id,
                                   isActive: term.isActive) {
                        stores.term.selectedTermID = term.id
                    }
                }
            }
        }
    }

    /// 「全期間」廃止に伴い、未選択（nil）のときは現在の学期（無ければ先頭）を選ぶ。
    private func ensureTermSelected() {
        guard stores.term.selectedTermID == nil, !stores.term.terms.isEmpty else { return }
        stores.term.selectedTermID = stores.term.currentTerm?.id ?? stores.term.terms.first?.id
    }

    // MARK: - Day header row

    private var dayHeader: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: periodColumnWidth)
            ForEach(dayColumns, id: \.self) { day in
                Text(WeekdayHelper.shortName(for: day))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(day == todayAppDay ? Color.appGreen : Color.appTextSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(day == todayAppDay ? Color.appGreen.opacity(0.07) : Color.clear)
            }
        }
        .frame(height: 36)
        .background(Color.appBackground)
    }

    // MARK: - Period grid

    private let dividerWidth: CGFloat = 0.5
    private let rowDividerHeight: CGFloat = 0.5

    private var periodGrid: some View {
        GeometryReader { geo in
            let colWidth = (geo.size.width - periodColumnWidth - dividerWidth * CGFloat(dayColumns.count)) / CGFloat(dayColumns.count)
            let rowStride = periodRowHeight + rowDividerHeight
            ScrollView(.vertical, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    // ベースのグリッド（時限ラベル・今日の列の色・罫線）
                    VStack(spacing: 0) {
                        ForEach(periodRows) { row in
                            HStack(spacing: 0) {
                                periodLabelView(row)
                                    .frame(width: periodColumnWidth, height: periodRowHeight)
                                ForEach(dayColumns, id: \.self) { day in
                                    Rectangle()
                                        .fill(Color.appTextSecondary.opacity(0.15))
                                        .frame(width: dividerWidth, height: periodRowHeight)
                                    // 空きセル：タップでその曜日・時限を初期値に授業追加
                                    Button {
                                        let hasPeriods = ClassPeriodStore.shared.hasPeriods
                                        prefillSlot = PrefillSlot(
                                            day: day,
                                            periodID: hasPeriods ? row.id : nil,
                                            startSeconds: row.startSeconds,
                                            endSeconds: row.endSeconds
                                        )
                                    } label: {
                                        ZStack {
                                            if day == todayAppDay {
                                                Color.appGreen.opacity(0.04)
                                            } else {
                                                Color.clear
                                            }
                                        }
                                        .frame(width: colWidth, height: periodRowHeight)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Rectangle()
                                .fill(Color.appTextSecondary.opacity(0.15))
                                .frame(height: rowDividerHeight)
                        }
                    }
                    // 授業カード（複数コマにまたがって配置）
                    ForEach(gridCards(colWidth: colWidth, rowStride: rowStride)) { card in
                        periodClassCard(card.schedule)
                            .frame(width: colWidth - 6, height: card.height - 6)
                            .offset(x: card.x + 3, y: card.y + 3)
                    }
                }
            }
        }
    }

    // MARK: - Spanning card layout

    private struct GridCard: Identifiable {
        let id: String
        let schedule: ClassSchedule
        let day: Int
        let firstRow: Int
        let rowCount: Int
        let x: CGFloat
        let y: CGFloat
        let height: CGFloat
    }

    /// 表示中の学期の時間割を、シェア画像用のデータにする。
    private func makeShareData() -> TimetableShareData {
        let termName = stores.term.terms.first { $0.id == stores.term.selectedTermID }?.name
        return TimetableShareData(
            title: termName.map { "\($0)の時間割" } ?? "私の時間割",
            days: Array(dayColumns),
            rows: periodRows.enumerated().map { index, row in
                .init(id: index, label: row.label, start: row.startDisplay)
            },
            // 位置は行番号だけを使うため、列幅・行の高さは任意の値でよい
            entries: gridCards(colWidth: 0, rowStride: 0).map { card in
                .init(id: card.id, name: card.schedule.subjectName, room: card.schedule.room,
                      color: colorFor(card.schedule), day: card.day,
                      firstRow: card.firstRow, rowCount: card.rowCount)
            }
        )
    }

    private func gridCards(colWidth: CGFloat, rowStride: CGFloat) -> [GridCard] {
        let rows = periodRows
        let hasPeriods = ClassPeriodStore.shared.hasPeriods
        var result: [GridCard] = []
        for sch in allSchedules {
            for day in sch.daysOfWeek where dayColumns.contains(day) {
                let s = sch.startTime(for: day)
                let e = sch.endTime(for: day)
                let spannedIndices = rows.indices.filter { i in
                    if hasPeriods {
                        // この時限が授業時間と重なるか
                        return rows[i].startSeconds < e && rows[i].endSeconds > s
                    } else {
                        return rows[i].startSeconds == s
                    }
                }
                let first: Int
                let last: Int
                if let f = spannedIndices.first, let l = spannedIndices.last {
                    first = f
                    last = l
                } else if !rows.isEmpty {
                    // どの時限とも重ならない時刻の授業（コマ範囲外のカスタム時刻など）も、
                    // 最も近い時限の行に表示して編集・削除の導線を確保する
                    let nearest = rows.indices.min {
                        abs(rows[$0].startSeconds - s) < abs(rows[$1].startSeconds - s)
                    } ?? 0
                    first = nearest
                    last = nearest
                } else {
                    continue
                }
                let count = last - first + 1
                let y = CGFloat(first) * rowStride
                let height = CGFloat(count) * periodRowHeight + CGFloat(count - 1) * rowDividerHeight
                let x = periodColumnWidth + CGFloat(day - 1) * (colWidth + dividerWidth) + dividerWidth
                result.append(GridCard(id: "\(sch.id.uuidString)_\(day)",
                                       schedule: sch, day: day, firstRow: first, rowCount: count,
                                       x: x, y: y, height: height))
            }
        }
        return result
    }

    // MARK: - Period label (left column)

    private func periodLabelView(_ row: PeriodRow) -> some View {
        VStack(spacing: 2) {
            Text(row.startDisplay)
                .font(.system(size: 9))
                .foregroundStyle(Color.appTextSecondary)
            Text(row.label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.appTextSecondary)
            Text(row.endDisplay)
                .font(.system(size: 9))
                .foregroundStyle(Color.appTextSecondary)
        }
    }

    // MARK: - Class card

    private func periodClassCard(_ schedule: ClassSchedule) -> some View {
        let color = colorFor(schedule)
        return Button { editingSchedule = schedule } label: {
            RoundedRectangle(cornerRadius: 5)
                .fill(color)
                .overlay(alignment: .topLeading) {
                    Text(schedule.subjectName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.75))
                        .lineLimit(4)
                        .padding(.horizontal, 5)
                        .padding(.top, 5)
                }
                .overlay(alignment: .bottomTrailing) {
                    if !schedule.room.isEmpty {
                        Text(schedule.room)
                            .font(.system(size: 9))
                            .foregroundStyle(.black.opacity(0.55))
                            .lineLimit(1)
                            .padding(.horizontal, 5)
                            .padding(.bottom, 5)
                    }
                }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - TermChipButton (also used by AlbumListView)

struct TermChipButton: View {
    let label: String
    let isSelected: Bool
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isActive {
                    Circle()
                        .fill(isSelected ? Color.appOnAccent : Color.appGreen)
                        .frame(width: 6, height: 6)
                }
                Text(label)
                    .font(.subheadline).fontWeight(isSelected ? .semibold : .regular)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(isSelected ? Color.appGreen : Color.appCard)
            .foregroundStyle(isSelected ? Color.appOnAccent : Color.appTextPrimary)
            .clipShape(Capsule())
        }
    }
}

// MARK: - TermReorderInfoButton (time-table / album tabs)

/// 学期チップの横に置く丸い (i) ボタン。タップすると「並び替えは設定でできる」こと、
/// 「一番左の学期がデフォルト表示」であることを説明するポップオーバーを出す。
/// 並び替え自体は「設定 →『学期の設定』」のリスト（編集→ドラッグ）で行う。
struct TermReorderInfoButton: View {
    @State private var showInfo = false

    var body: some View {
        Button { showInfo = true } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 17))
                .foregroundStyle(Color.appTextSecondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("学期の並び替えについて")
        .popover(isPresented: $showInfo) {
            TermReorderInfoContent()
                .presentationCompactAdaptation(.popover)
        }
    }
}

private struct TermReorderInfoContent: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.arrow.down.circle.fill")
                    .foregroundStyle(Color.appGreen)
                Text("学期の並び替え")
                    .font(.subheadline).fontWeight(.bold)
                    .foregroundStyle(Color.appTextPrimary)
            }
            infoRow(
                icon: "hand.draw",
                text: "「設定」→「学期の設定」で学期を長押ししてドラッグすると、順番を並び替えできます。"
            )
            infoRow(
                icon: "arrow.left.to.line",
                text: "一番左の学期が、時間割・アルバムのタブで最初に表示されます。"
            )
        }
        .padding(18)
        .frame(width: 290)
    }

    private func infoRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(Color.appGreen)
                .frame(width: 20)
            Text(text)
                .font(.footnote)
                .foregroundStyle(Color.appTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
