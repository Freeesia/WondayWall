import SwiftUI

// ホーム画面 — 最新壁紙プレビュー・生成ボタン・アクション
struct HomeView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var viewModel: HomeViewModel?
    @State private var selectedCalendarEvent: CalendarEventItem?

    var body: some View {
        NavigationStack {
            Group {
                if let vm = viewModel {
                    HomeContentView(selectedCalendarEvent: $selectedCalendarEvent, vm: vm)
                } else {
                    ProgressView()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        viewModel?.showWallpaperInstructions()
                    } label: {
                        Image(systemName: "info.circle")
                    }
                }
            }
        }
        .sheet(item: $selectedCalendarEvent) { event in
            CalendarEventDetailSheet(
                event: event,
                calendarService: environment.calendarService
            )
        }
        .task {
            if viewModel == nil {
                viewModel = HomeViewModel(environment: environment)
            }
            if let slotStartedAt = environment.pendingWidgetGenerationSlotStartedAt {
                await handleWidgetGenerationRequest(slotStartedAt)
            }
            if let eventID = environment.pendingWidgetCalendarEventID {
                handleWidgetCalendarEventRequest(eventID)
            }
        }
        .onReceive(environment.$pendingWidgetGenerationSlotStartedAt) { slotStartedAt in
            guard let slotStartedAt else { return }
            Task {
                await handleWidgetGenerationRequest(slotStartedAt)
            }
        }
        .onReceive(environment.$pendingWidgetCalendarEventID) { eventID in
            guard let eventID else { return }
            handleWidgetCalendarEventRequest(eventID)
        }
    }

    @MainActor
    private func handleWidgetGenerationRequest(_ slotStartedAt: Date) async {
        guard let viewModel else { return }
        await viewModel.openGenerationSheetIfStillAllowed(slotStartedAt: slotStartedAt)
        environment.clearWidgetGenerationConfirmationRequest()
    }

    @MainActor
    private func handleWidgetCalendarEventRequest(_ eventID: String) {
        defer { environment.clearWidgetCalendarEventDetailRequest() }
        guard let event = environment.historyService.findCalendarEvent(id: eventID) else { return }
        selectedCalendarEvent = event
    }
}

// ホーム画面のコンテンツ本体
private struct HomeContentView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Binding var selectedCalendarEvent: CalendarEventItem?
    var vm: HomeViewModel

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    if vm.latestImage != nil {
                        // 無の領域 — 背景画像を見せるための空白（画面の2/3）
                        Color.clear
                            .frame(height: geo.size.height * 2.0 / 3.0)
                    }

                    // 広い画面だけ予定とニュースを横に並べる。壁紙は共通の全画面背景とする。
                    if horizontalSizeClass == .regular {
                        HStack(alignment: .top, spacing: 0) {
                            usedEventsContent
                            usedNewsContent
                        }
                    } else {
                        usedEventsContent
                        usedNewsContent
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollContentBackground(.hidden)
            .sheet(isPresented: Binding(
                get: { vm.showInstructions },
                set: { vm.showInstructions = $0 }
            )) {
                WallpaperInstructionsView(
                    hasSavedWallpaper: vm.latestHistory?.photoAssetId != nil && vm.latestImage != nil
                )
            }
            .sheet(isPresented: Binding(
                get: { vm.showGenerationSheet },
                set: { vm.showGenerationSheet = $0 }
            )) {
                GenerationConfirmSheet(vm: vm)
            }
            .background{
                // 最新壁紙を全画面背景として表示する（タブバー裏まで伸ばす）
                if let image = vm.latestImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .ignoresSafeArea(.container, edges: .all)
                } else {
                    ZStack() {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(.systemGray5))
                        VStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 48))
                                .foregroundStyle(.secondary)
                            Text("まだ壁紙がありません")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding()
                }
            }
            .safeAreaInset(edge: .bottom) {
                // 壁紙生成フローティングボタン（右下固定）
                generateFloatButton
                    .padding(.trailing, 24)
                    .padding(.bottom, 12)
            }
        }
    }

    @ViewBuilder
    private var usedEventsContent: some View {
        if let events = vm.latestHistory?.usedCalendarEvents, !events.isEmpty {
            VStack(spacing: 0) {
                contextGradient
                usedEventsSection(events)
                    .padding(.horizontal)
                    .background(LinearGradient(colors: [Color(.systemGray5).opacity(0.8), .clear], startPoint: .top, endPoint: .bottom))
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var usedNewsContent: some View {
        if let news = vm.latestHistory?.usedNewsTopics, !news.isEmpty {
            VStack(spacing: 0) {
                contextGradient
                usedNewsSection(news)
                    .padding(.horizontal)
                    .background(LinearGradient(colors: [Color(.systemGray5).opacity(0.8), .clear], startPoint: .top, endPoint: .bottom))
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var contextGradient: some View {
        LinearGradient(colors: [.clear, Color(.systemGray5).opacity(0.8)], startPoint: .top, endPoint: .bottom)
            .frame(height: 24)
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
    }

    // 使用した予定セクション
    @ViewBuilder
    private func usedEventsSection(_ events: [CalendarEventItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("使用した予定", systemImage: "calendar")
                .font(.headline)
            VStack(spacing: 0) {
                ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                    if index > 0 {
                        Divider()
                            .padding(.leading, 12)
                    }
                    Button {
                        selectedCalendarEvent = event
                    } label: {
                        calendarEventRow(event)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.primary)
                }
            }
            .background(AnyShapeStyle(.regularMaterial))
            .cornerRadius(10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func calendarEventRow(_ event: CalendarEventItem) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.subheadline)
                HStack {
                    if event.isAllDay {
                        Text(event.startTime, style: .date)
                            .font(.caption).foregroundStyle(.secondary)
                        Text("終日")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(event.startTime, style: .date)
                            .font(.caption).foregroundStyle(.secondary)
                        Text(event.startTime, style: .time)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let location = displayText(event.location) {
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text(location)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 8)
        }
        .contentShape(Rectangle())
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func displayText(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    // 使用したニュース一覧
    @ViewBuilder
    private func usedNewsSection(_ news: [NewsTopicItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("使用したニュース", systemImage: "newspaper")
                .font(.headline)
            VStack(spacing: 0) {
                ForEach(Array(news.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().padding(.leading, 44) }
                    let row = newsRow(item)
                    if let urlString = item.url, let url = URL(string: urlString) {
                        Button { openURL(url) } label: { row }
                            .foregroundStyle(.primary)
                    } else {
                        row
                    }
                }
            }
            .background(AnyShapeStyle(.regularMaterial))
            .cornerRadius(10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func newsRow(_ item: NewsTopicItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            FaviconImage(urlString: item.url)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.subheadline)
                    .lineLimit(2)
                Text(item.publishedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // 壁紙生成フローティングボタン
    @ViewBuilder
    private var generateFloatButton: some View {
        Button {
            if !environment.isGenerating {
                vm.showGenerationSheet = true
            }
        } label: {
            HStack(spacing: 6) {
                if environment.isGenerating {
                    ProgressView()
                        .tint(.white)
                        .frame(width: 20, height: 20)
                    Text("生成中...")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("壁紙生成")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(environment.isGenerating ? Color.gray : Color.accentColor)
            .clipShape(Capsule())
            .shadow(radius: 6)
        }
        .disabled(environment.isGenerating)
    }

    private func statusIcon(_ item: HistoryItem) -> String {
        if item.status == .generating { return "hourglass" }
        if item.isSkipped { return "minus.circle" }
        if item.isSuccess { return "checkmark.circle.fill" }
        return "xmark.circle.fill"
    }

    private func statusColor(_ item: HistoryItem) -> Color {
        if item.status == .generating { return .orange }
        if item.isSkipped { return .gray }
        if item.isSuccess { return .green }
        return .red
    }

    private func statusText(_ item: HistoryItem) -> String {
        if item.status == .generating { return "生成中..." }
        if item.isSkipped { return "前回: スキップ" }
        if item.isSuccess { return "前回: 生成成功" }
        return "前回: 失敗"
    }
}

// 予定詳細シート — 保存済み情報を表示しつつ EventKit から最新詳細を取得する
private struct CalendarEventDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let event: CalendarEventItem
    private let calendarService: EventKitCalendarService
    @State private var detail: CalendarEventDetail
    @State private var isLoadingDetail = false
    @State private var didAttemptLoad = false

    init(event: CalendarEventItem, calendarService: EventKitCalendarService) {
        self.event = event
        self.calendarService = calendarService
        _detail = State(initialValue: CalendarEventDetail(savedEvent: event))
    }

    var body: some View {
        NavigationStack {
            List {
                if isLoadingDetail {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("予定の詳細を取得中...")
                                .foregroundStyle(.secondary)
                        }
                    }
                } else if didAttemptLoad && !detail.isLiveEventKitData {
                    Section {
                        Label("保存済みの予定情報を表示しています", systemImage: "tray")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("予定") {
                    detailRow(title: "タイトル", value: detail.title)
                    detailRow(
                        title: "日付",
                        value: detail.startTime.formatted(date: .abbreviated, time: .omitted)
                    )
                    if detail.isAllDay {
                        detailRow(title: "時間", value: "終日予定")
                    } else {
                        detailRow(
                            title: "開始",
                            value: detail.startTime.formatted(date: .abbreviated, time: .shortened)
                        )
                        if let endTime = detail.endTime {
                            detailRow(
                                title: "終了",
                                value: endTime.formatted(date: .abbreviated, time: .shortened)
                            )
                        }
                    }
                    calendarRow
                    optionalRow(title: "場所", value: detail.location)
                    urlRow
                    optionalRow(title: "主催者", value: detail.organizerName)
                }

                if !detail.attendeeNames.isEmpty {
                    Section("参加者") {
                        ForEach(detail.attendeeNames, id: \.self) { attendeeName in
                            Text(attendeeName)
                        }
                    }
                }

                if let notes = displayText(detail.notes) {
                    Section("メモ") {
                        Text(notes)
                    }
                }
            }
            .navigationTitle("予定詳細")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .task(id: event.id) {
            await loadDetail()
        }
    }

    @ViewBuilder
    private var calendarRow: some View {
        if let calendarTitle = displayText(detail.calendarTitle) {
            HStack(alignment: .top) {
                Text("カレンダー")
                    .foregroundStyle(.secondary)
                Spacer(minLength: 16)
                HStack(spacing: 6) {
                    if let colorHex = detail.calendarColorHex,
                       let color = Color(hex: colorHex) {
                        Circle()
                            .fill(color)
                            .frame(width: 10, height: 10)
                    }
                    Text(calendarTitle)
                        .multilineTextAlignment(.trailing)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    @ViewBuilder
    private var urlRow: some View {
        if let urlString = displayText(detail.urlString) {
            if let url = URL(string: urlString) {
                Link(destination: url) {
                    HStack(alignment: .top) {
                        Text("URL")
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 16)
                        Text(urlString)
                            .multilineTextAlignment(.trailing)
                    }
                }
            } else {
                detailRow(title: "URL", value: urlString)
            }
        }
    }

    @ViewBuilder
    private func optionalRow(title: String, value: String?) -> some View {
        if let value = displayText(value) {
            detailRow(title: title, value: value)
        }
    }

    private func detailRow(title: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer(minLength: 16)
            Text(value)
                .multilineTextAlignment(.trailing)
        }
    }

    @MainActor
    private func loadDetail() async {
        guard !isLoadingDetail else { return }
        isLoadingDetail = true
        didAttemptLoad = true
        defer { isLoadingDetail = false }

        if let liveDetail = calendarService.fetchEventDetail(for: event) {
            detail = liveDetail
        }
    }

    private func displayText(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

// 壁紙生成確認シート — 使用予定データを確認してから生成を実行する
private struct GenerationConfirmSheet: View {
    @EnvironmentObject private var environment: AppEnvironment
    var vm: HomeViewModel

    var body: some View {
        NavigationStack {
            List {
                // カレンダー予定セクション
                if !vm.sheetEvents.isEmpty {
                    Section("カレンダー予定") {
                        ForEach(vm.sheetEvents) { event in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(event.title).font(.body)
                                HStack {
                                    if event.isAllDay {
                                        Text(event.startTime, style: .date)
                                            .font(.caption).foregroundStyle(.secondary)
                                        Text("終日")
                                            .font(.caption).foregroundStyle(.secondary)
                                    } else {
                                        Text(event.startTime, style: .date)
                                            .font(.caption).foregroundStyle(.secondary)
                                        Text(event.startTime, style: .time)
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }

                // ニュースセクション
                if !vm.sheetNews.isEmpty {
                    Section("ニュース") {
                        ForEach(vm.sheetNews) { item in
                            HStack(alignment: .top, spacing: 8) {
                                FaviconImage(urlString: item.url)
                                    .padding(.top, 2)
                                Text(item.title)
                                    .font(.subheadline)
                                    .lineLimit(2)
                            }
                        }
                    }
                }

                // データなし
                if vm.sheetEvents.isEmpty && vm.sheetNews.isEmpty && !vm.isLoadingSheetData {
                    Section {
                        Text("利用できるカレンダー予定・ニュースがありません")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .overlay {
                if vm.isLoadingSheetData {
                    ProgressView()
                }
            }
            .navigationTitle("壁紙を生成する")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("キャンセル") { vm.showGenerationSheet = false }
                }
                ToolbarItem(placement: .status) {
                    Button {
                        Task { await vm.generate() }
                    } label: {
                        HStack(spacing: 6) {
                            if vm.isLoadingSheetData {
                                // ニュース取得中はビジーアイコンを表示する
                                ProgressView()
                                    .tint(.white)
                                    .frame(width: 16, height: 16)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text("生成！")
                        }
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(environment.isGenerating || vm.isLoadingSheetData)
                    .controlSize(.large)
                }
            }
        }
        .task { await vm.loadSheetData() }
    }
}

// UIActivityViewController の SwiftUI ラッパー
struct ActivityViewControllerRepresentable: UIViewControllerRepresentable {
    let controller: UIActivityViewController
    func makeUIViewController(context: Context) -> UIActivityViewController { controller }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// 壁紙設定手順シート
struct WallpaperInstructionsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var environment: AppEnvironment

    let hasSavedWallpaper: Bool

    @State private var settingsOpenResult: WallpaperSettingsOpenResult?
    @State private var isOpeningSettings = false

    private let appleSupportURL = URL(string: "https://support.apple.com/ja-jp/102638")!
    private let youtubeShortsURL = URL(string: "https://youtube.com/shorts/oM0G2Uk1Hjw?feature=share")!

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !hasSavedWallpaper {
                        missingWallpaperNotice
                    }

                    instructionsSection
                    settingsButtonSection
                }
                .padding()
            }
            .navigationTitle("壁紙の設定方法")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
    }

    private var missingWallpaperNotice: some View {
        Label {
            Text("WondayWall アルバムに保存済みの最新画像が見つかりません。先に壁紙を生成し、写真ライブラリへの保存を完了してください。")
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
        }
        .font(.subheadline)
        .foregroundStyle(.orange)
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }

    private var instructionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(environment.wallpaperService.wallpaperInstructions())
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            Link(destination: appleSupportURL) {
                Label("Apple 公式サポートページを開く", systemImage: "safari")
                    .font(.subheadline.weight(.semibold))
            }

            Link(destination: youtubeShortsURL) {
                Label("手順動画を開く", systemImage: "play.rectangle")
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    private var settingsButtonSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Task { await openSettingsApp() }
            } label: {
                Label(isOpeningSettings ? "起動中..." : "設定アプリを開く", systemImage: "gearshape")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isOpeningSettings)

            if let settingsOpenResult {
                Label {
                    Text(message(for: settingsOpenResult))
                } icon: {
                    Image(systemName: iconName(for: settingsOpenResult))
                }
                .font(.footnote)
                .foregroundStyle(color(for: settingsOpenResult))
            }
        }
    }

    @MainActor
    private func openSettingsApp() async {
        isOpeningSettings = true
        settingsOpenResult = await environment.wallpaperService.openWallpaperSettings()
        isOpeningSettings = false
    }

    private func message(for result: WallpaperSettingsOpenResult) -> String {
        switch result {
        case .settingsApp:
            return "設定アプリを開きました。表示中の画面から「壁紙」を選択してください。"
        case .failed:
            return "設定アプリを開けませんでした。画面内の手順と公式リンクを確認してください。"
        }
    }

    private func iconName(for result: WallpaperSettingsOpenResult) -> String {
        switch result {
        case .settingsApp:
            return "checkmark.circle.fill"
        case .failed:
            return "exclamationmark.circle.fill"
        }
    }

    private func color(for result: WallpaperSettingsOpenResult) -> Color {
        switch result {
        case .settingsApp:
            return .green
        case .failed:
            return .red
        }
    }
}
