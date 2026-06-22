import NotchFlowCore
import SwiftUI

/// 侧栏选择项。
enum AutomationSelection: Hashable {
    case overview
    case status(AutomationStatus)
    case group(String) // "<domainTitle>/<subgroupTitle>"
}

@MainActor
final class AutomationListViewModel: ObservableObject {
    @Published private(set) var snapshot: AutomationSnapshot?
    @Published private(set) var isLoading = false
    @Published private(set) var justRefreshed = false
    @Published var searchText = ""

    private let service = AutomationInventoryService()
    private var refreshToken = 0

    func refresh() {
        guard !isLoading else {
            return
        }
        isLoading = true
        refreshToken += 1
        let token = refreshToken
        Task {
            let service = self.service
            let snapshot = await Task.detached(priority: .userInitiated) {
                service.load()
            }.value
            self.snapshot = snapshot
            self.isLoading = false
            self.justRefreshed = true
            // Hide the "已更新" confirmation shortly after, unless another
            // refresh has started in the meantime.
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if self.refreshToken == token {
                self.justRefreshed = false
            }
        }
    }

    var domains: [AutomationDomain] { snapshot?.domains ?? [] }

    var allItems: [AutomationItem] {
        domains.flatMap { $0.subgroups.flatMap(\.items) }
    }

    /// Live runtime automations (launchd / cron) — excludes the read-only
    /// workflow catalog so the status overview stays truthful.
    var runtimeItems: [AutomationItem] {
        allItems.filter { $0.category != .workflow }
    }

    var totalCount: Int { runtimeItems.count }

    var workflowCount: Int {
        allItems.filter { $0.category == .workflow }.count
    }

    /// Sidebar selection for the first non-empty workflow subgroup, if any.
    var firstWorkflowSelection: AutomationSelection? {
        for domain in domains {
            guard let subgroup = domain.subgroups.first(where: {
                !$0.items.isEmpty && $0.items.allSatisfy { $0.category == .workflow }
            }) else {
                continue
            }
            return .group("\(domain.title)/\(subgroup.title)")
        }
        return nil
    }

    func count(of status: AutomationStatus) -> Int {
        runtimeItems.filter { $0.status == status }.count
    }

    var attentionItems: [AutomationItem] {
        runtimeItems.filter { $0.status == .error || $0.status == .paused }
    }

    func subgroup(id: String) -> (domain: AutomationDomain, subgroup: AutomationSubgroup)? {
        for domain in domains {
            for subgroup in domain.subgroups where "\(domain.title)/\(subgroup.title)" == id {
                return (domain, subgroup)
            }
        }
        return nil
    }

    func items(withStatus status: AutomationStatus) -> [AutomationItem] {
        runtimeItems.filter { $0.status == status }
    }

    func applySearch(_ items: [AutomationItem]) -> [AutomationItem] {
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else {
            return items
        }
        return items.filter { item in
            item.name.lowercased().contains(query)
                || (item.summary?.lowercased().contains(query) ?? false)
                || item.detail.lowercased().contains(query)
        }
    }

    var readAtText: String {
        guard let readAt = snapshot?.readAt else {
            return "只读查询"
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm:ss"
        return "读取于 \(formatter.string(from: readAt)) · 只读"
    }
}

struct AutomationListView: View {
    @StateObject private var viewModel = AutomationListViewModel()
    @State private var selection: AutomationSelection? = .overview
    @State private var refreshSpin = 0.0

    private let sidebarStatuses: [AutomationStatus] = [.running, .scheduled, .loaded, .paused, .error]

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 210, ideal: 234, max: 280)
        } detail: {
            detail
        }
        .frame(minWidth: 760, minHeight: 560)
        .onAppear {
            if viewModel.snapshot == nil {
                viewModel.refresh()
            }
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        List(selection: $selection) {
            Label("概览", systemImage: "square.grid.2x2")
                .tag(AutomationSelection.overview)

            if viewModel.snapshot != nil {
                Section("状态") {
                    ForEach(sidebarStatuses, id: \.self) { status in
                        let count = viewModel.count(of: status)
                        if count > 0 {
                            sidebarRow(
                                title: status.label,
                                systemImage: status.systemImage,
                                tint: status.accentColor,
                                count: count
                            )
                            .tag(AutomationSelection.status(status))
                        }
                    }
                }

                ForEach(viewModel.domains) { domain in
                    Section(domain.title) {
                        ForEach(domain.subgroups) { subgroup in
                            if !subgroup.items.isEmpty {
                                sidebarRow(
                                    title: subgroup.title,
                                    systemImage: subgroup.systemImage,
                                    tint: .secondary,
                                    count: subgroup.items.count
                                )
                                .tag(AutomationSelection.group("\(domain.title)/\(subgroup.title)"))
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            if viewModel.snapshot != nil {
                Text(viewModel.readAtText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
        }
    }

    private func sidebarRow(title: String, systemImage: String, tint: Color, count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .frame(width: 18)
            Text(title)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text("\(count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Detail

    @ViewBuilder
    private var detail: some View {
        Group {
            if viewModel.snapshot == nil {
                if viewModel.isLoading {
                    ProgressView("正在读取…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    emptyState(icon: "tray", text: "暂无数据，点击刷新")
                }
            } else {
                switch selection ?? .overview {
                case .overview:
                    OverviewDetail(viewModel: viewModel, selection: $selection)
                case let .status(status):
                    ItemListDetail(
                        title: status.label,
                        systemImage: status.systemImage,
                        items: viewModel.applySearch(viewModel.items(withStatus: status)),
                        searchText: $viewModel.searchText
                    )
                case let .group(id):
                    if let found = viewModel.subgroup(id: id) {
                        ItemListDetail(
                            title: found.subgroup.title,
                            systemImage: found.subgroup.systemImage,
                            items: viewModel.applySearch(found.subgroup.items),
                            searchText: $viewModel.searchText
                        )
                    } else {
                        emptyState(icon: "questionmark.folder", text: "分组已不存在，请刷新")
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .status) {
                Label("已更新", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                    .opacity(viewModel.justRefreshed ? 1 : 0)
                    .animation(.easeInOut(duration: 0.25), value: viewModel.justRefreshed)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    withAnimation(.easeInOut(duration: 0.6)) { refreshSpin += 360 }
                    viewModel.refresh()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                        .rotationEffect(.degrees(refreshSpin))
                }
                .help("重新读取 launchd 与 Hermes Cron 状态")
                .disabled(viewModel.isLoading)
            }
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
}

// MARK: - 概览

private struct OverviewDetail: View {
    @ObservedObject var viewModel: AutomationListViewModel
    @Binding var selection: AutomationSelection?

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]
    private let statuses: [AutomationStatus] = [.running, .scheduled, .loaded, .paused, .error]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LazyVGrid(columns: columns, spacing: 12) {
                    StatCard(label: "全部任务", count: viewModel.totalCount, color: .accentColor, systemImage: "square.stack.3d.up")
                        .onTapGesture { selection = .overview }
                    ForEach(statuses, id: \.self) { status in
                        let count = viewModel.count(of: status)
                        if count > 0 {
                            StatCard(
                                label: status.label,
                                count: count,
                                color: status.accentColor,
                                systemImage: status.systemImage
                            )
                            .onTapGesture { selection = .status(status) }
                        }
                    }
                    if viewModel.workflowCount > 0, let target = viewModel.firstWorkflowSelection {
                        StatCard(
                            label: "Workflow",
                            count: viewModel.workflowCount,
                            color: AutomationStatus.available.accentColor,
                            systemImage: "flowchart"
                        )
                        .onTapGesture { selection = target }
                    }
                }

                let attention = viewModel.attentionItems
                if !attention.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("需要关注", systemImage: "exclamationmark.bubble")
                            .font(.headline)
                        VStack(spacing: 4) {
                            ForEach(attention) { item in
                                AutomationRow(item: item)
                            }
                        }
                    }
                }

                ForEach(viewModel.domains) { domain in
                    let notices = domain.notices
                    if !notices.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(domain.title, systemImage: domain.systemImage)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach(notices) { NoticeView(notice: $0) }
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("概览")
    }
}

private struct StatCard: View {
    let label: String
    let count: Int
    let color: Color
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 38, height: 38)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(count)")
                    .font(.title2.weight(.bold))
                    .contentTransition(.numericText())
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }
}

// MARK: - 列表详情

private struct ItemListDetail: View {
    let title: String
    let systemImage: String
    let items: [AutomationItem]
    @Binding var searchText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Label(title, systemImage: systemImage)
                    .font(.title3.weight(.semibold))
                Text("\(items.count)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                Spacer()
                searchField
            }
            .padding(16)
            Divider()

            if items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 28))
                        .foregroundStyle(.tertiary)
                    Text("没有匹配的条目")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(items) { item in
                            AutomationRow(item: item)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .navigationTitle(title)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("搜索", text: $searchText)
                .textFieldStyle(.plain)
                .frame(width: 150)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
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
}

// MARK: - 行 / 徽章 / 通知

private struct AutomationRow: View {
    let item: AutomationItem
    @State private var hovering = false

    private var rowIcon: String {
        switch item.category {
        case .hermesCron: return "clock.arrow.circlepath"
        case .workflow: return "flowchart"
        case .launchd: return "gearshape.2.fill"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: rowIcon)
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

            ForEach(item.tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }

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
