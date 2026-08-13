import AppKit
import NotchFlowCore
import SwiftUI

private struct SubscriptionEditorContext: Identifiable {
    let id = UUID()
    let record: SubscriptionRecord?
}

@MainActor
struct SubscriptionListView: View {
    @StateObject private var store: SubscriptionStore
    @State private var searchText = ""
    @State private var selectedFilter: SubscriptionFilter = .all
    @State private var selectedSort: SubscriptionSort = .expiryDate
    @State private var editorContext: SubscriptionEditorContext?
    @State private var pendingDeletion: SubscriptionRecord?

    init(databaseURL: URL) {
        _store = StateObject(wrappedValue: SubscriptionStore(databaseURL: databaseURL))
    }

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 60)) { timeline in
            content(now: timeline.date)
        }
        .sheet(item: $editorContext) { context in
            SubscriptionEditorView(record: context.record) { values in
                store.save(values, editing: context.record)
            }
        }
        .alert(
            "删除订阅记录？",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { isPresented in
                    if !isPresented {
                        pendingDeletion = nil
                    }
                }
            ),
            presenting: pendingDeletion
        ) { record in
            Button("删除", role: .destructive) {
                store.delete(record)
                pendingDeletion = nil
            }
            Button("取消", role: .cancel) {
                pendingDeletion = nil
            }
        } message: { record in
            Text("“\(record.name)”将从本机永久删除，此操作无法撤销。")
        }
        .onAppear {
            store.reload()
        }
    }

    private func content(now: Date) -> some View {
        let visibleRecords = SubscriptionQuery.apply(
            records: store.records,
            searchText: searchText,
            filter: selectedFilter,
            sort: selectedSort,
            now: now
        )
        let statistics = SubscriptionQuery.statistics(records: store.records, now: now)

        return VStack(spacing: 0) {
            header
            Divider()

            if let databaseError = store.databaseError {
                databaseErrorBanner(databaseError)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    statisticsView(statistics)
                    controls

                    if visibleRecords.isEmpty {
                        emptyState(hasAnyRecords: !store.records.isEmpty)
                    } else {
                        LazyVStack(spacing: 9) {
                            ForEach(visibleRecords) { record in
                                SubscriptionCard(
                                    record: record,
                                    now: now,
                                    onEdit: {
                                        editorContext = SubscriptionEditorContext(record: record)
                                    },
                                    onDelete: {
                                        pendingDeletion = record
                                    }
                                )
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .frame(minWidth: 780, minHeight: 560)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("订阅记录")
                    .font(.title2.weight(.semibold))
                Text("软件、AI 工具、VPN 与会员服务")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            searchField

            Button {
                editorContext = SubscriptionEditorContext(record: nil)
            } label: {
                Label("新增订阅", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("n", modifiers: .command)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("搜索软件、账号或备注", text: $searchText)
                .textFieldStyle(.plain)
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
        .padding(.vertical, 7)
        .frame(width: 250)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func statisticsView(_ statistics: SubscriptionStatistics) -> some View {
        HStack(spacing: 12) {
            SubscriptionStatCard(
                label: "全部订阅",
                value: statistics.total,
                systemImage: "square.stack.3d.up.fill",
                color: .accentColor
            )
            SubscriptionStatCard(
                label: "7 天内到期",
                value: statistics.dueWithinSevenDays,
                systemImage: "calendar.badge.exclamationmark",
                color: .orange
            )
            SubscriptionStatCard(
                label: "已过期",
                value: statistics.expired,
                systemImage: "xmark.circle.fill",
                color: .red
            )
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Picker("状态", selection: $selectedFilter) {
                ForEach(SubscriptionFilter.allCases, id: \.self) { filter in
                    Text(filter.label).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 430)

            Spacer()

            Menu {
                ForEach(SubscriptionSort.allCases, id: \.self) { sort in
                    Button {
                        selectedSort = sort
                    } label: {
                        if selectedSort == sort {
                            Label(sort.label, systemImage: "checkmark")
                        } else {
                            Text(sort.label)
                        }
                    }
                }
            } label: {
                Label("按\(selectedSort.label)", systemImage: "arrow.up.arrow.down")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private func databaseErrorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.caption)
                .lineLimit(2)
            Spacer()
            Button("重试") {
                store.reload()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(Color.red.opacity(0.08))
    }

    private func emptyState(hasAnyRecords: Bool) -> some View {
        VStack(spacing: 11) {
            Image(systemName: hasAnyRecords ? "magnifyingglass" : "calendar.badge.plus")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.tertiary)
            Text(hasAnyRecords ? "没有匹配的订阅" : "还没有订阅记录")
                .font(.headline)
            Text(hasAnyRecords ? "调整搜索或筛选条件后再试。" : "登记一条订阅，就能随时查看还有多少天到期。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if !hasAnyRecords {
                Button("新增订阅") {
                    editorContext = SubscriptionEditorContext(record: nil)
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 76)
    }
}

private struct SubscriptionStatCard: View {
    let label: String
    let value: Int
    let systemImage: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 38, height: 38)
                .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text("\(value)")
                    .font(.title2.weight(.bold))
                    .contentTransition(.numericText())
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.055), lineWidth: 1)
        }
    }
}

private struct SubscriptionCard: View {
    let record: SubscriptionRecord
    let now: Date
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    private var daysRemaining: Int {
        record.daysRemaining(from: now)
    }

    private var status: SubscriptionStatus {
        SubscriptionStatus.resolve(daysRemaining: daysRemaining)
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "app.fill")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(status.accentColor)
                .frame(width: 40, height: 40)
                .background(
                    status.accentColor.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(record.name)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if record.isAutoRenew {
                        Text("自动续费")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                }

                if record.plan != nil || record.account != nil {
                    HStack(spacing: 7) {
                        if let plan = record.plan {
                            Text(plan)
                                .font(.caption)
                                .foregroundStyle(.primary.opacity(0.78))
                        }
                        if record.plan != nil, record.account != nil {
                            Text("·")
                                .foregroundStyle(.tertiary)
                        }
                        if let account = record.account {
                            Text(account)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }

                if let notes = record.notes {
                    Text(notes)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 3) {
                if let priceText = formattedPrice {
                    Text(priceText)
                        .font(.subheadline.weight(.medium))
                } else {
                    Text(record.cycle.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let startDate = record.startDate {
                    Text("开始 \(startDate.iso8601)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(minWidth: 116, alignment: .trailing)

            VStack(alignment: .trailing, spacing: 3) {
                Text(SubscriptionStatus.remainingText(daysRemaining: daysRemaining))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(status.accentColor)
                Text(record.expiryDate.iso8601)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 132, alignment: .trailing)

            StatusPill(status: status)

            HStack(spacing: 2) {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("编辑")

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .foregroundStyle(isHovering ? Color.red : Color.secondary)
                .help("删除")
            }
            .frame(width: 50)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            isHovering ? Color.primary.opacity(0.065) : Color.primary.opacity(0.035),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color.primary.opacity(isHovering ? 0.10 : 0.055), lineWidth: 1)
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
    }

    private var formattedPrice: String? {
        guard let price = record.price else {
            return nil
        }
        let amount = NSDecimalNumber(decimal: price).stringValue
        let currency = record.currency?.uppercased() ?? ""
        let prefix: String
        switch currency {
        case "CNY", "RMB": prefix = "¥"
        case "USD": prefix = "$"
        case "HKD": prefix = "HK$"
        case "EUR": prefix = "€"
        case "JPY": prefix = "JP¥"
        case "GBP": prefix = "£"
        case "": prefix = ""
        default: prefix = "\(currency) "
        }
        return "\(prefix)\(amount) / \(record.cycle.priceUnit(customLabel: record.customCycle))"
    }
}

private struct StatusPill: View {
    let status: SubscriptionStatus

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
        .background(status.accentColor.opacity(0.12), in: Capsule())
        .frame(width: 74)
    }
}

private extension SubscriptionStatus {
    var accentColor: Color {
        switch self {
        case .normal: return .green
        case .upcoming: return .orange
        case .warning: return Color(red: 0.93, green: 0.36, blue: 0.13)
        case .dueToday: return .red
        case .expired: return .secondary
        }
    }

    var systemImage: String {
        switch self {
        case .normal: return "checkmark"
        case .upcoming: return "clock"
        case .warning: return "exclamationmark"
        case .dueToday: return "calendar"
        case .expired: return "xmark"
        }
    }
}
