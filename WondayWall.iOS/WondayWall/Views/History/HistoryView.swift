import SwiftUI

// 履歴一覧画面
struct HistoryView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var viewModel: HistoryViewModel?
    @State private var selectedItemID: UUID?
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            Group {
                if let vm = viewModel {
                    HistoryContentView(vm: vm, selectedItemID: $selectedItemID)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("履歴")
            .navigationSplitViewColumnWidth(min: 200, ideal: 260, max: 320)
        } detail: {
            Group {
                if let vm = viewModel,
                   let selectedID = selectedItemID,
                   vm.items.contains(where: { $0.id == selectedID }) {
                    HistoryPhotoPagerView(items: vm.items, selectedItemID: $selectedItemID)
                } else {
                    ContentUnavailableView(
                        "履歴を選択してください",
                        systemImage: "photo.on.rectangle.angled"
                    )
                }
            }
            .padding(.leading, horizontalSizeClass == .regular && columnVisibility != .detailOnly ? 16 : 0)
        }
        .navigationSplitViewStyle(.balanced)
        .task {
            if viewModel == nil {
                viewModel = HistoryViewModel(environment: environment)
            } else {
                viewModel?.loadHistory()
            }
            updateSelection()
        }
        .onChange(of: horizontalSizeClass) { _, _ in
            updateSelection()
        }
        .onChange(of: viewModel?.items.map(\.id)) { _, _ in
            updateSelection()
        }
    }

    // 選択中の画像を開閉後も維持し、削除時は広い画面だけ次の履歴を選ぶ。
    private func updateSelection() {
        guard let vm = viewModel else { return }
        if let selectedItemID, vm.items.contains(where: { $0.id == selectedItemID }) {
            return
        }
        selectedItemID = horizontalSizeClass == .regular ? vm.items.first?.id : nil
    }
}

// 履歴一覧のコンテンツ本体
private struct HistoryContentView: View {
    @Bindable var vm: HistoryViewModel
    @Binding var selectedItemID: UUID?

    var body: some View {
        Group {
            if vm.items.isEmpty {
                ContentUnavailableView(
                    "履歴がありません",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("壁紙を生成すると履歴が表示されます")
                )
            } else {
                List(selection: $selectedItemID) {
                    ForEach(vm.items) { item in
                        NavigationLink(value: item.id) {
                            historyRow(item)
                        }
                        .tag(item.id)
                    }
                    .onDelete { indexSet in
                        indexSet.forEach { vm.delete(vm.items[$0]) }
                    }
                }
            }
        }
        .toolbar {
            if !vm.items.isEmpty {
                EditButton()
            }
        }
    }

    @ViewBuilder
    private func historyRow(_ item: HistoryItem) -> some View {
        HStack(spacing: 12) {
            // サムネイル（成功時のみ表示）
            if item.isSuccess {
                HistoryThumbnailView(item: item)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: statusIcon(item))
                        .foregroundStyle(statusColor(item))
                        .font(.caption)
                    Text(statusLabel(item))
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(statusColor(item))
                }
                Text(item.executedAt, style: .date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(item.executedAt, style: .time)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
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

    private func statusLabel(_ item: HistoryItem) -> String {
        if item.status == .generating { return "生成中" }
        if item.isSkipped { return "スキップ" }
        if item.isSuccess { return "成功" }
        return "失敗"
    }
}

// 履歴一覧のサムネイル表示（photoAssetId で Photos から非同期読み込み）
private struct HistoryThumbnailView: View {
    let item: HistoryItem
    @EnvironmentObject private var environment: AppEnvironment
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                Color(.systemGray5)
            }
        }
        .task {
            if let assetId = item.photoAssetId {
                image = await environment.wallpaperService.loadImage(
                    assetId: assetId,
                    targetSize: CGSize(width: 112, height: 112)
                )
            }
        }
    }
}
