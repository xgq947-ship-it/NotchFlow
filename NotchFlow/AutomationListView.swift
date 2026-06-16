import NotchFlowCore
import SwiftUI

@MainActor
final class AutomationListViewModel: ObservableObject {
    @Published private(set) var snapshot: AutomationSnapshot?
    @Published private(set) var isLoading = false
    @Published var searchText = ""
    @Published var statusFilter: AutomationStatus?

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

    /// 扁平化所有条目，用于顶部健康概览统计。
    var allItems: [AutomationItem] {
        snapshot?.domains.flatMap { $0.subgroups.flatMap(\.items) } ?? []
    }

    var totalCount: Int { allItems.count }

    func count(of status: AutomationStatus) -> Int {
        allItems.filter { $0.status == status }.count
    }

    /// 应用搜索词 + 状态筛选后的 domains；过滤后为空的子组 / domain 自动隐藏（有错误通知的 domain 仍保留）。
    var filteredDomains: [AutomationDomain] {
        guard let domains = snapshot?.domains else {
            return []
        }
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return domains.compactMap { domain in
            let subgroups = domain.subgroups.compactMap { subgroup -> AutomationSubgroup? in
                let items = subgroup.items.filter { item in
                    let matchStatus = statusFilter == nil || item.status == statusFilter
                    let matchQuery = query.isEmpty
                        || item.name.lowercased().contains(query)
                        || (item.summary?.lowercased().contains(query) ?? false)
                        || item.detail.lowercased().contains(query)
                    return matchStatus && matchQuery
                }
                return items.isEmpty
                    ? nil
                    : AutomationSubgroup(title: subgroup.title, systemImage: subgroup.systemImage, items: items)
            }
            if subgroups.isEmpty && domain.notices.isEmpty {
                return nil
            }
            return AutomationDomain(
                title: domain.title,
                systemImage: domain.systemImage,
                note: domain.note,
                subgroups: subgroups,
                notices: domain.notices
            )
        }
    }
}

struct AutomationListView: View {
    @StateObject private var viewModel = AutomationListViewModel()

    private let summaryStatuses: [AutomationStatus] = [.running, .scheduled, .loaded, .paused, .error]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if viewModel.snapshot != nil {
                summaryBar
            }
            Divider()
            content
        }
        .frame(minWidth: 720, minHeight: 540)
        .onAppear {
            if viewModel.snapshot == nil {
                viewModel.refresh()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("自动化列表")
                    .font(.title2.weight(.semibold))
                Text(readAtText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            searchField
            Button {
                viewModel.refresh()
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .disabled(viewModel.isLoading)
        }
        .padding(16)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("搜索名称 / 描述", text: $viewModel.searchText)
                .textFieldStyle(.plain)
                .frame(width: 170)
            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.06), in: Capsule())
    }

    private var summaryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                StatChip(
                    label: "全部",
                    count: viewModel.totalCount,
                    color: .secondary,
                    selected: viewModel.statusFilter == nil
                ) {
                    viewModel.statusFilter = nil
                }
                ForEach(summaryStatuses, id: \.self) { status in
                    let count = viewModel.count(of: status)
                    if count > 0 {
                        StatChip(
                            label: status.label,
                            count: count,
                            color: status.accentColor,
                            selected: viewModel.statusFilter == status
                        ) {
                            viewModel.statusFilter = (viewModel.statusFilter == status) ? nil : status
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.snapshot != nil {
            let domains = viewModel.filteredDomains
            if domains.isEmpty {
                emptyState(icon: "magnifyingglass", text: "没有匹配的自动化项")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        ForEach(domains) { domain in
                            DomainView(domain: domain)
                        }
                    }
                    .padding(16)
                }
            }
        } else if viewModel.isLoading {
            ProgressView("正在读取…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            emptyState(icon: "tray", text: "暂无数据，点击刷新")
        }
    }

    private func emptyState(icon: String, text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30))
                .foregroundStyle(.tertiary)
            Text(text)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var readAtText: String {
        guard let readAt = viewModel.snapshot?.readAt else {
            return "只读查询，不会修改 / 启停任何任务"
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return "读取于 \(formatter.string(from: readAt)) · 只读"
    }
}

private struct StatChip: View {
    let label: String
    let count: Int
    let color: Color
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                Text("\(count)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                selected ? color.opacity(0.18) : Color.primary.opacity(0.05),
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(selected ? color.opacity(0.6) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct DomainView: View {
    let domain: AutomationDomain

    private var itemCount: Int {
        domain.subgroups.reduce(0) { $0 + $1.items.count }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(domain.title, systemImage: domain.systemImage)
                    .font(.title3.weight(.semibold))
                if itemCount > 0 {
                    CountPill(count: itemCount)
                }
                Spacer()
            }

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

            if itemCount == 0 && domain.notices.isEmpty {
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
        VStack(alignment: .leading, spacing: 6) {
            if showTitle {
                HStack(spacing: 6) {
                    Label(subgroup.title, systemImage: subgroup.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("\(subgroup.items.count)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
            }
            VStack(spacing: 4) {
                ForEach(subgroup.items) { item in
                    AutomationRow(item: item)
                }
            }
        }
    }
}

private struct AutomationRow: View {
    let item: AutomationItem
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.category == .hermesCron ? "clock.arrow.circlepath" : "gearshape.2.fill")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.summary ?? item.name)
                    .font(.body.weight(.medium))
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

            if let schedule = item.schedule, !schedule.isEmpty {
                Label(schedule, systemImage: "calendar.badge.clock")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }

            StatusBadge(status: item.status)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            hovering ? Color.primary.opacity(0.08) : Color.primary.opacity(0.035),
            in: RoundedRectangle(cornerRadius: 9)
        )
        .onHover { hovering = $0 }
    }
}

private struct StatusBadge: View {
    let status: AutomationStatus

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: status.systemImage)
                .font(.system(size: 9, weight: .bold))
            Text(status.label)
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(status.accentColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(status.accentColor.opacity(0.14), in: Capsule())
    }
}

private struct CountPill: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.caption.weight(.bold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.08), in: Capsule())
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
