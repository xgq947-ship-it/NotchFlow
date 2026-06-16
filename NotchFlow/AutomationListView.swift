import NotchFlowCore
import SwiftUI

@MainActor
final class AutomationListViewModel: ObservableObject {
    @Published private(set) var snapshot: AutomationSnapshot?
    @Published private(set) var isLoading = false

    private let service = AutomationInventoryService()

    func refresh() {
        guard !isLoading else {
            return
        }
        isLoading = true
        Task {
            let service = self.service
            let snapshot = await Task.detached(priority: .userInitiated) {
                service.load()
            }.value
            self.snapshot = snapshot
            self.isLoading = false
        }
    }
}

struct AutomationListView: View {
    @StateObject private var viewModel = AutomationListViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            content
        }
        .frame(minWidth: 620, minHeight: 480)
        .onAppear {
            if viewModel.snapshot == nil {
                viewModel.refresh()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("自动化列表")
                    .font(.title2.weight(.semibold))
                Text(readAtText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                viewModel.refresh()
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .disabled(viewModel.isLoading)
        }
        .padding(16)
    }

    private var readAtText: String {
        guard let readAt = viewModel.snapshot?.readAt else {
            return "只读查询，不会修改 / 启停任何任务"
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return "读取于 \(formatter.string(from: readAt)) · 只读"
    }

    @ViewBuilder
    private var content: some View {
        if let snapshot = viewModel.snapshot {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(snapshot.domains) { domain in
                        DomainView(domain: domain)
                    }
                }
                .padding(16)
            }
        } else if viewModel.isLoading {
            ProgressView("正在读取…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Text("暂无数据，点击刷新")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct DomainView: View {
    let domain: AutomationDomain

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(domain.title, systemImage: domain.systemImage)
                .font(.title3.weight(.semibold))

            if let note = domain.note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(domain.notices) { notice in
                NoticeView(notice: notice)
            }

            ForEach(domain.subgroups) { subgroup in
                if !subgroup.items.isEmpty {
                    SubgroupView(subgroup: subgroup, showTitle: domain.subgroups.count > 1)
                }
            }

            if domain.isEmpty {
                Text("没有可显示的条目")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct SubgroupView: View {
    let subgroup: AutomationSubgroup
    let showTitle: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showTitle {
                Label(subgroup.title, systemImage: subgroup.systemImage)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 4)
            }
            VStack(spacing: 0) {
                ForEach(Array(subgroup.items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Divider()
                    }
                    AutomationRow(item: item)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

private struct AutomationRow: View {
    let item: AutomationItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let schedule = item.schedule, !schedule.isEmpty {
                Text(schedule)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .frame(width: 140, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.summary ?? item.name)
                    .font(.body)
                    .lineLimit(1)
                    .truncationMode(.middle)
                let secondary = item.summary == nil ? item.detail : item.name
                if !secondary.isEmpty {
                    Text(secondary)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 8)
            Text(item.status.label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(item.status.accentColor)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct NoticeView: View {
    let notice: AutomationNotice

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: notice.kind == .error ? "exclamationmark.triangle.fill" : "info.circle")
                .foregroundStyle(notice.kind == .error ? Color(red: 0.95, green: 0.25, blue: 0.24) : .secondary)
            Text(notice.text)
                .font(.caption)
                .foregroundStyle(notice.kind == .error ? .primary : .secondary)
                .textSelection(.enabled)
            Spacer()
        }
        .padding(8)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
    }
}
