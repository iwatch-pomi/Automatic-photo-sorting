import SwiftUI

/// 授業の新規追加と編集を兼ねるフォーム。`schedule == nil` で新規、非nilで編集。
/// AddClassView / EditClassView は本ビューの薄いラッパー。
struct ClassFormView: View {
    let stores: AppStores
    let schedule: ClassSchedule?
    @Environment(\.dismiss) private var dismiss

    @State private var className: String
    @State private var professor: String
    @State private var room: String
    @State private var selectedDays: Set<Int>
    @State private var selectedTermIDs: Set<UUID>
    /// 曜日ごとのコマと時刻。選択を外した曜日の分も、選び直したときのために残しておく。
    @State private var timings: [Int: DayTiming]
    @State private var setFirstClassDate: Bool
    @State private var firstClassDate: Date
    @State private var savePhotosEnabled: Bool
    @State private var colorIndex: Int?
    @State private var excludeBreak: Bool
    @State private var breakStart: Date
    @State private var breakEnd: Date

    // 編集時のみ：保存OFF切替時の保存写真削除確認
    @State private var showDeleteSavedConfirm = false
    // 編集時のみ：授業そのものの削除確認
    @State private var showDeleteConfirm = false
    private let wasSavingEnabled: Bool

    private var isEditing: Bool { schedule != nil }

    /// ある曜日の授業時間。コマを選んでいるときは、start / end もそのコマに合わせてある。
    private struct DayTiming {
        var periodIDs: Set<Int> = []
        var start: Date
        var end: Date

        init(periodIDs: Set<Int> = [], startSeconds: Int, endSeconds: Int) {
            self.periodIDs = periodIDs
            start = Calendar.current.date(secondsFromMidnight: startSeconds)
            end = Calendar.current.date(secondsFromMidnight: endSeconds)
        }

        /// 保存済みの時刻から復元する。時間帯に収まるコマ（単一・連続）と一致すれば、コマの選択も戻す。
        init(savedStart: Int, savedEnd: Int) {
            let spanned = ClassPeriodStore.shared.periods.filter {
                $0.startSeconds >= savedStart && $0.endSeconds <= savedEnd
            }
            let matches = spanned.map(\.startSeconds).min() == savedStart
                && spanned.map(\.endSeconds).max() == savedEnd
            self.init(periodIDs: matches ? Set(spanned.map(\.id)) : [],
                      startSeconds: savedStart, endSeconds: savedEnd)
        }

        var isValid: Bool { start < end }

        /// コマを選び直す。連続コマは、最も早い開始から最も遅い終了までとして扱う。
        /// すべて外したときは、直前の時刻を残して手入力の初期値にする。
        mutating func selectPeriods(_ ids: Set<Int>) {
            periodIDs = ids
            let selected = ClassPeriodStore.shared.periods.filter { ids.contains($0.id) }
            guard let first = selected.map(\.startSeconds).min(),
                  let last = selected.map(\.endSeconds).max() else { return }
            start = Calendar.current.date(secondsFromMidnight: first)
            end = Calendar.current.date(secondsFromMidnight: last)
        }
    }

    /// 新規追加時の事前入力（時間割の空きセルをタップしたときに使用）。
    /// - prefillDay: 選択する曜日（1=月 ... 6=土）
    /// - prefillPeriodID: コマ運用時に選択するコマID（なければ nil）
    /// - prefillStartSeconds / prefillEndSeconds: コマ未運用時に入れる開始・終了時刻（深夜0時からの秒数）
    init(stores: AppStores, schedule: ClassSchedule?,
         prefillDay: Int? = nil, prefillPeriodID: Int? = nil,
         prefillStartSeconds: Int? = nil, prefillEndSeconds: Int? = nil) {
        self.stores = stores
        self.schedule = schedule
        let cal = Calendar.current

        if let schedule {
            // 編集：既存の値を復元
            _className = State(initialValue: schedule.subjectName)
            _professor = State(initialValue: schedule.professor)
            _room = State(initialValue: schedule.room)
            _selectedDays = State(initialValue: Set(schedule.daysOfWeek))
            _selectedTermIDs = State(initialValue: Set(schedule.termIDs))
            var saved: [Int: DayTiming] = [:]
            for day in schedule.daysOfWeek {
                saved[day] = DayTiming(savedStart: schedule.startTime(for: day),
                                       savedEnd: schedule.endTime(for: day))
            }
            _timings = State(initialValue: saved)
            _setFirstClassDate = State(initialValue: schedule.firstClassDate != nil)
            _firstClassDate = State(initialValue: schedule.firstClassDate ?? Date())
            _savePhotosEnabled = State(initialValue: schedule.savePhotosEnabled)
            _colorIndex = State(initialValue: schedule.colorIndex)
            wasSavingEnabled = schedule.savePhotosEnabled
            _excludeBreak = State(initialValue: schedule.breakStartSeconds != nil)
            _breakStart = State(initialValue: cal.date(secondsFromMidnight: schedule.breakStartSeconds ?? AppSettings.shared.lunchBreakStartSeconds))
            _breakEnd   = State(initialValue: cal.date(secondsFromMidnight: schedule.breakEndSeconds   ?? AppSettings.shared.lunchBreakEndSeconds))
        } else {
            // 新規：デフォルト値
            _className = State(initialValue: "")
            _professor = State(initialValue: "")
            _room = State(initialValue: "")
            // 空きセルからの追加なら、その曜日を初期選択にする
            _selectedDays = State(initialValue: prefillDay.map { [$0] } ?? [1])
            // 表示中（選択中）の学期を優先。未選択（全期間）のときのみ現在学期にフォールバック。
            // currentTerm をデフォルトにすると、別学期を表示中に追加した授業が直後に見えなくなる。
            let defaultTermID = stores.term.selectedTermID ?? stores.term.currentTerm?.id
            _selectedTermIDs = State(initialValue: defaultTermID.map { [$0] } ?? [])

            // コマ・時刻の初期値。空きセルからの追加なら、そのコマ（または時刻）を初期値にする。
            let hasPeriods = ClassPeriodStore.shared.hasPeriods
            let firstPeriod = ClassPeriodStore.shared.periods.first
            var periodIDs: Set<Int> = firstPeriod.map { [$0.id] } ?? []
            var startSec = firstPeriod?.startSeconds ?? 9 * 3600
            var endSec   = firstPeriod?.endSeconds ?? (9 * 3600 + 90 * 60)
            if hasPeriods, let pid = prefillPeriodID,
               let per = ClassPeriodStore.shared.periods.first(where: { $0.id == pid }) {
                periodIDs = [pid]
                startSec = per.startSeconds
                endSec   = per.endSeconds
            } else if let ps = prefillStartSeconds, let pe = prefillEndSeconds {
                // コマ未運用（自動生成の行）：コマ選択を外して時刻を直接入れる
                periodIDs = []
                startSec = ps
                endSec   = pe
            }
            _timings = State(initialValue: [
                prefillDay ?? 1: DayTiming(periodIDs: periodIDs, startSeconds: startSec, endSeconds: endSec)
            ])
            _setFirstClassDate = State(initialValue: false)
            _firstClassDate = State(initialValue: Date())
            _savePhotosEnabled = State(initialValue: false)
            _colorIndex = State(initialValue: nil)
            wasSavingEnabled = false
            _excludeBreak = State(initialValue: false)
            _breakStart = State(initialValue: cal.date(secondsFromMidnight: AppSettings.shared.lunchBreakStartSeconds))
            _breakEnd   = State(initialValue: cal.date(secondsFromMidnight: AppSettings.shared.lunchBreakEndSeconds))
        }
    }

    private var isValid: Bool {
        guard !className.trimmingCharacters(in: .whitespaces).isEmpty && !selectedDays.isEmpty else { return false }
        guard selectedDays.allSatisfy({ timing(for: $0).isValid }) else { return false }
        return !excludeBreak || breakStart < breakEnd
    }

    var body: some View {
        NavigationStack {
            Form {
                classInfoSection
                firstClassDateSection
                savePhotosSection
                timingSection
                breakSection
                if isEditing { deleteSection }
            }
            .navigationTitle(isEditing ? "授業を編集" : "授業を追加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { attemptSave() }
                        .disabled(!isValid)
                }
            }
            .confirmationDialog(
                "保存した写真を削除しますか？",
                isPresented: $showDeleteSavedConfirm,
                titleVisibility: .visible
            ) {
                Button("保存した写真を削除（\(savedSizeText)）", role: .destructive) {
                    if let schedule { stores.schedule.deleteSavedPhotos(for: schedule.id) }
                    save()
                    dismiss()
                }
                Button("アプリ内に残す（保存はオンのまま）") {
                    savePhotosEnabled = true
                    save()
                    dismiss()
                }
                Button("キャンセル", role: .cancel) {}
            } message: {
                Text("「アプリ内に保存」をオフにしました。この授業のためにアプリ内へ保存した写真を削除すると、写真アプリから削除済みの写真はアプリでも見られなくなります。")
            }
            .confirmationDialog(
                "この授業を削除しますか？",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("削除する", role: .destructive) {
                    if let schedule { stores.schedule.deleteSchedule(schedule) }
                    dismiss()
                }
                Button("キャンセル", role: .cancel) {}
            } message: {
                Text("この授業と、関連する補講・保存写真・テスト範囲などの設定も削除されます。この操作は取り消せません。")
            }
        }
    }

    // MARK: - Sections

    /// 編集時のみ表示する削除ボタン。実際の削除・関連データ整理は ScheduleStore.deleteSchedule に集約。
    private var deleteSection: some View {
        Section {
            Button(role: .destructive) {
                showDeleteConfirm = true
            } label: {
                HStack {
                    Spacer()
                    Label("この授業を削除", systemImage: "trash")
                    Spacer()
                }
            }
        }
    }

    /// 授業セルの色を8色パレットから選ぶ行。未選択時は自動割当（複数授業で同じ色も選択可）。
    private var colorPickerRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("色")
                .foregroundStyle(Color.appTextPrimary)
            HStack(spacing: 12) {
                ForEach(ClassColorPalette.colors.indices, id: \.self) { i in
                    let isSelected = colorIndex == i
                    Circle()
                        .fill(ClassColorPalette.colors[i])
                        .frame(width: 30, height: 30)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.appGreen, lineWidth: isSelected ? 3 : 0)
                        )
                        .overlay(
                            Image(systemName: "checkmark")
                                .font(.caption).fontWeight(.bold)
                                .foregroundStyle(Color.appGreen)
                                .opacity(isSelected ? 1 : 0)
                        )
                        .contentShape(Circle())
                        .onTapGesture { colorIndex = i }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var classInfoSection: some View {
        Section {
            TextField("授業名（例: 微生物学）", text: $className)
            TextField("担当教員（例: J. グライアン教授）", text: $professor)
            TextField("教室（例: Room 302）", text: $room)
            colorPickerRow
            if !stores.term.terms.isEmpty {
                ForEach(stores.term.terms, id: \.id) { term in
                    Toggle(isOn: Binding(
                        get: { selectedTermIDs.contains(term.id) },
                        set: { if $0 { selectedTermIDs.insert(term.id) } else { selectedTermIDs.remove(term.id) } }
                    )) {
                        HStack(spacing: 6) {
                            if term.isActive {
                                Circle().fill(Color.appGreen).frame(width: 6, height: 6)
                            }
                            Text(term.name)
                        }
                    }
                    .tint(Color.appGreen)
                }
            }
        } header: {
            Text("授業情報")
        } footer: {
            if !stores.term.terms.isEmpty {
                Text("複数の学期にまたがる授業は対象学期をすべてオンにしてください。選択なしの場合は全学期で表示されます。")
                    .font(.caption)
            }
        }
    }

    private var firstClassDateSection: some View {
        Section {
            Toggle("初回授業日を設定", isOn: $setFirstClassDate)
            if setFirstClassDate {
                DatePicker("初回日付", selection: $firstClassDate,
                           displayedComponents: .date)
            }
        } header: {
            Text("第N回の表示")
        } footer: {
            Text("設定すると写真に「第1回」「第2回」…と表示されます")
                .font(.caption)
        }
    }

    private var savePhotosSection: some View {
        Section {
            Toggle("写真をアプリ内に保存", isOn: $savePhotosEnabled)
                .tint(Color.appGreen)
        } header: {
            Text("アプリ内保存")
        } footer: {
            Text("オン：この授業に一致した写真をアプリ内にコピーします。iPhoneの写真アプリから削除しても、アプリ内に残り続けます（端末の保存容量を使用します）。\nオフ：アプリ内には保存しません。写真アプリから写真を削除すると、アプリのアルバムからも見られなくなります。")
                .font(.caption)
        }
    }

    private var timingSection: some View {
        Section("曜日・時間") {
            VStack(alignment: .leading, spacing: 8) {
                Text("曜日（複数選択可）")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(ClassDays.all, id: \.self) { day in
                        let isSelected = selectedDays.contains(day)
                        Button {
                            if isSelected {
                                if selectedDays.count > 1 { selectedDays.remove(day) }
                            } else {
                                // 同じ時間の授業が多いので、先に選んだ曜日と同じコマを初期値にする
                                if timings[day] == nil, let base = selectedDays.min() {
                                    timings[day] = timing(for: base)
                                }
                                selectedDays.insert(day)
                            }
                        } label: {
                            Text(WeekdayHelper.shortName(for: day))
                                .foregroundStyle(isSelected ? Color.appOnAccent : Color.appTextPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.borderedProminent)
                        .tint(isSelected ? Color.appGreen : Color.gray.opacity(0.25))
                    }
                }
                if selectedDays.isEmpty {
                    Label("曜日を1つ以上選択してください",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                if ClassPeriodStore.shared.hasPeriods {
                    Text("コマは続けて複数選べます。選ばない場合は、時刻を直接設定できます。")
                        .font(.caption)
                        .foregroundStyle(Color.appTextSecondary)
                }
            }
            .padding(.vertical, 4)

            ForEach(selectedDays.sorted(), id: \.self) { day in
                dayTimingRow(day)
            }
        }
    }

    /// 1つの曜日のコマ選択。コマを選んでいないとき（コマ未設定を含む）は時刻を直接入力する。
    private func dayTimingRow(_ day: Int) -> some View {
        let current = timing(for: day)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(WeekdayHelper.name(for: day))
                    .font(.subheadline).fontWeight(.bold)
                    .foregroundStyle(Color.appTextPrimary)
                Spacer()
                if !current.periodIDs.isEmpty {
                    Text(timeRangeText(current))
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                }
            }
            if ClassPeriodStore.shared.hasPeriods {
                PeriodSelectorView(
                    selectedPeriodIDs: Binding(
                        get: { timing(for: day).periodIDs },
                        set: { ids in updateTiming(day) { $0.selectPeriods(ids) } }
                    ),
                    periods: ClassPeriodStore.shared.periods
                )
            }
            if current.periodIDs.isEmpty {
                DatePicker("開始", selection: Binding(
                    get: { timing(for: day).start },
                    set: { date in updateTiming(day) { $0.start = date } }
                ), displayedComponents: .hourAndMinute)
                    .id("\(day)_startTime")
                DatePicker("終了", selection: Binding(
                    get: { timing(for: day).end },
                    set: { date in updateTiming(day) { $0.end = date } }
                ), displayedComponents: .hourAndMinute)
                    .id("\(day)_endTime")
            }
            if !current.isValid {
                Label("終了時刻は開始時刻より後に設定してください",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }

    private var breakSection: some View {
        Section {
            Toggle("昼休みの写真を除外する", isOn: $excludeBreak)
            if excludeBreak {
                DatePicker("休憩開始", selection: $breakStart, displayedComponents: .hourAndMinute)
                DatePicker("休憩終了", selection: $breakEnd,   displayedComponents: .hourAndMinute)
                if breakStart >= breakEnd {
                    Label("休憩終了は開始より後に設定してください",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Text("昼休み除外")
        } footer: {
            Text("授業時間が昼休みを跨ぐ場合、指定した時間帯の写真をアルバムから除外します")
                .font(.caption)
        }
    }

    // MARK: - Helpers

    private var savedSizeText: String {
        guard let schedule else { return "" }
        return ByteCountFormatter.string(fromByteCount: SavedPhotoStore.shared.totalBytes(for: schedule.id),
                                         countStyle: .file)
    }

    /// 編集時、保存をオフにした際に保存写真があれば確認ダイアログを出す。それ以外は即保存。
    private func attemptSave() {
        if let schedule, wasSavingEnabled, !savePhotosEnabled,
           SavedPhotoStore.shared.hasSavedPhotos(for: schedule.id) {
            showDeleteSavedConfirm = true
        } else {
            let isNewClass = (schedule == nil)
            save()
            dismiss()
            // 授業の新規追加という自然な区切りで、頻度制御付きの全画面広告を表示する。
            // （課金済み・頻度未達なら AdManager 側で表示しない）。シート dismiss の完了を待って提示。
            if isNewClass {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    AdManager.shared.maybeShowInterstitial()
                }
            }
        }
    }

    private func timing(for day: Int) -> DayTiming {
        timings[day] ?? DayTiming(startSeconds: 9 * 3600, endSeconds: 10 * 3600 + 30 * 60)
    }

    private func updateTiming(_ day: Int, _ change: (inout DayTiming) -> Void) {
        var updated = timing(for: day)
        change(&updated)
        timings[day] = updated
    }

    private func timeRangeText(_ timing: DayTiming) -> String {
        let cal = Calendar.current
        return "\(TimeFormat.hm(cal.secondsFromMidnight(for: timing.start)))〜\(TimeFormat.hm(cal.secondsFromMidnight(for: timing.end)))"
    }

    private func save() {
        let cal = Calendar.current
        let sortedDays = selectedDays.sorted()
        let starts = sortedDays.map { cal.secondsFromMidnight(for: timing(for: $0).start) }
        let ends = sortedDays.map { cal.secondsFromMidnight(for: timing(for: $0).end) }
        let trimmedName = className.trimmingCharacters(in: .whitespaces)
        let trimmedProf = professor.trimmingCharacters(in: .whitespaces)
        let trimmedRoom = room.trimmingCharacters(in: .whitespaces)
        let fcd = setFirstClassDate ? cal.startOfDay(for: firstClassDate) : nil
        let bStart = excludeBreak ? cal.secondsFromMidnight(for: breakStart) : nil
        let bEnd   = excludeBreak ? cal.secondsFromMidnight(for: breakEnd) : nil
        let termIDs = Array(selectedTermIDs)

        if let schedule {
            stores.schedule.updateSchedule(
                schedule,
                subjectName: trimmedName, professor: trimmedProf, room: trimmedRoom,
                daysOfWeek: sortedDays,
                startTimesSeconds: starts, endTimesSeconds: ends,
                firstClassDate: fcd,
                breakStartSeconds: bStart, breakEndSeconds: bEnd,
                termIDs: termIDs, savePhotosEnabled: savePhotosEnabled,
                colorIndex: colorIndex
            )
        } else {
            stores.schedule.addSchedule(
                subjectName: trimmedName, professor: trimmedProf, room: trimmedRoom,
                daysOfWeek: sortedDays,
                startTimesSeconds: starts, endTimesSeconds: ends,
                firstClassDate: fcd,
                breakStartSeconds: bStart, breakEndSeconds: bEnd,
                termIDs: termIDs, savePhotosEnabled: savePhotosEnabled,
                colorIndex: colorIndex
            )
        }
    }
}

// MARK: - 薄いラッパー（呼び出し側の互換性のため）

struct AddClassView: View {
    let stores: AppStores
    var prefillDay: Int? = nil
    var prefillPeriodID: Int? = nil
    var prefillStartSeconds: Int? = nil
    var prefillEndSeconds: Int? = nil
    var body: some View {
        ClassFormView(stores: stores, schedule: nil,
                      prefillDay: prefillDay, prefillPeriodID: prefillPeriodID,
                      prefillStartSeconds: prefillStartSeconds, prefillEndSeconds: prefillEndSeconds)
    }
}

// MARK: - コマ複数選択

/// コマ（時限）を複数選択できる横並びのボタン。
struct PeriodSelectorView: View {
    @Binding var selectedPeriodIDs: Set<Int>
    let periods: [ClassPeriod]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(periods) { period in
                    let isSelected = selectedPeriodIDs.contains(period.id)
                    Button {
                        if isSelected { selectedPeriodIDs.remove(period.id) }
                        else { selectedPeriodIDs.insert(period.id) }
                    } label: {
                        VStack(spacing: 2) {
                            Text("\(period.id)")
                                .font(.system(size: 15, weight: .bold))
                            Text(period.timeRange)
                                .font(.system(size: 9))
                        }
                        .frame(minWidth: 66)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 6)
                        .background(isSelected ? Color.appGreen : Color.gray.opacity(0.15))
                        .foregroundStyle(isSelected ? Color.appOnAccent : Color.appTextPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
