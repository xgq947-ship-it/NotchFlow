import Foundation

/// A calendar date without a time component. Subscription expiry is a local
/// day, not an instant, so this avoids time-zone and daylight-saving drift.
public struct SubscriptionDate: Codable, Equatable, Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = components.year ?? 1970
        self.month = components.month ?? 1
        self.day = components.day ?? 1
    }

    public init?(iso8601: String) {
        let parts = iso8601.split(separator: "-", omittingEmptySubsequences: false)
        guard
            parts.count == 3,
            let year = Int(parts[0]),
            let month = Int(parts[1]),
            let day = Int(parts[2])
        else {
            return nil
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12

        guard let date = calendar.date(from: components) else {
            return nil
        }
        let verified = calendar.dateComponents([.year, .month, .day], from: date)
        guard verified.year == year, verified.month == month, verified.day == day else {
            return nil
        }

        self.init(year: year, month: month, day: day)
    }

    public var iso8601: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public func date(calendar: Calendar = .current) -> Date? {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return calendar.date(from: components)
    }

    public func daysRemaining(from now: Date = Date(), calendar: Calendar = .current) -> Int {
        let today = SubscriptionDate(date: now, calendar: calendar)
        guard
            let todayDate = today.date(calendar: calendar),
            let expiryDate = date(calendar: calendar)
        else {
            return 0
        }
        return calendar.dateComponents([.day], from: todayDate, to: expiryDate).day ?? 0
    }

    public static func < (lhs: SubscriptionDate, rhs: SubscriptionDate) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        if lhs.month != rhs.month { return lhs.month < rhs.month }
        return lhs.day < rhs.day
    }
}

public enum SubscriptionCycle: String, CaseIterable, Codable, Sendable {
    case monthly
    case yearly
    case oneTime
    case custom

    public var label: String {
        switch self {
        case .monthly: return "月付"
        case .yearly: return "年付"
        case .oneTime: return "一次性"
        case .custom: return "自定义"
        }
    }

    public func priceUnit(customLabel: String?) -> String {
        switch self {
        case .monthly: return "月"
        case .yearly: return "年"
        case .oneTime: return "一次性"
        case .custom:
            let trimmed = customLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? "自定义" : trimmed
        }
    }
}

public enum SubscriptionStatus: String, CaseIterable, Sendable {
    case normal
    case upcoming
    case warning
    case dueToday
    case expired

    public static func resolve(daysRemaining: Int) -> SubscriptionStatus {
        switch daysRemaining {
        case 31...: return .normal
        case 8...30: return .upcoming
        case 1...7: return .warning
        case 0: return .dueToday
        default: return .expired
        }
    }

    public var label: String {
        switch self {
        case .normal: return "正常"
        case .upcoming: return "即将到期"
        case .warning: return "警告"
        case .dueToday: return "到期"
        case .expired: return "已过期"
        }
    }

    public static func remainingText(daysRemaining: Int) -> String {
        switch daysRemaining {
        case 1...: return "还有 \(daysRemaining) 天到期"
        case 0: return "今天到期"
        default: return "已过期 \(-daysRemaining) 天"
        }
    }
}

public struct SubscriptionRecord: Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var account: String?
    public var plan: String?
    public var price: Decimal?
    public var currency: String?
    public var startDate: SubscriptionDate?
    public var expiryDate: SubscriptionDate
    public var cycle: SubscriptionCycle
    public var customCycle: String?
    public var isAutoRenew: Bool
    public var notes: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        account: String? = nil,
        plan: String? = nil,
        price: Decimal? = nil,
        currency: String? = nil,
        startDate: SubscriptionDate? = nil,
        expiryDate: SubscriptionDate,
        cycle: SubscriptionCycle = .monthly,
        customCycle: String? = nil,
        isAutoRenew: Bool = false,
        notes: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.account = account
        self.plan = plan
        self.price = price
        self.currency = currency
        self.startDate = startDate
        self.expiryDate = expiryDate
        self.cycle = cycle
        self.customCycle = customCycle
        self.isAutoRenew = isAutoRenew
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func daysRemaining(from now: Date = Date(), calendar: Calendar = .current) -> Int {
        expiryDate.daysRemaining(from: now, calendar: calendar)
    }

    public func status(from now: Date = Date(), calendar: Calendar = .current) -> SubscriptionStatus {
        SubscriptionStatus.resolve(daysRemaining: daysRemaining(from: now, calendar: calendar))
    }
}

public enum SubscriptionFilter: String, CaseIterable, Sendable {
    case all
    case upcoming
    case expired
    case autoRenew

    public var label: String {
        switch self {
        case .all: return "全部"
        case .upcoming: return "即将到期"
        case .expired: return "已过期"
        case .autoRenew: return "自动续费"
        }
    }
}

public enum SubscriptionSort: String, CaseIterable, Sendable {
    case expiryDate
    case name
    case createdAt

    public var label: String {
        switch self {
        case .expiryDate: return "到期时间"
        case .name: return "软件名称"
        case .createdAt: return "创建时间"
        }
    }
}

public struct SubscriptionStatistics: Equatable, Sendable {
    public let total: Int
    public let dueWithinSevenDays: Int
    public let expired: Int

    public init(total: Int, dueWithinSevenDays: Int, expired: Int) {
        self.total = total
        self.dueWithinSevenDays = dueWithinSevenDays
        self.expired = expired
    }
}

public enum SubscriptionQuery {
    public static func apply(
        records: [SubscriptionRecord],
        searchText: String,
        filter: SubscriptionFilter,
        sort: SubscriptionSort,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [SubscriptionRecord] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = records.filter { record in
            let matchesSearch = query.isEmpty
                || record.name.localizedCaseInsensitiveContains(query)
                || (record.account?.localizedCaseInsensitiveContains(query) ?? false)
                || (record.notes?.localizedCaseInsensitiveContains(query) ?? false)
            guard matchesSearch else {
                return false
            }

            let days = record.daysRemaining(from: now, calendar: calendar)
            switch filter {
            case .all:
                return true
            case .upcoming:
                return (0...30).contains(days)
            case .expired:
                return days < 0
            case .autoRenew:
                return record.isAutoRenew
            }
        }

        return filtered.sorted { lhs, rhs in
            switch sort {
            case .expiryDate:
                if lhs.expiryDate != rhs.expiryDate {
                    return lhs.expiryDate < rhs.expiryDate
                }
            case .name:
                let comparison = lhs.name.localizedStandardCompare(rhs.name)
                if comparison != .orderedSame {
                    return comparison == .orderedAscending
                }
            case .createdAt:
                if lhs.createdAt != rhs.createdAt {
                    return lhs.createdAt > rhs.createdAt
                }
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    public static func statistics(
        records: [SubscriptionRecord],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> SubscriptionStatistics {
        var dueWithinSevenDays = 0
        var expired = 0
        for record in records {
            let days = record.daysRemaining(from: now, calendar: calendar)
            if (0...7).contains(days) {
                dueWithinSevenDays += 1
            } else if days < 0 {
                expired += 1
            }
        }
        return SubscriptionStatistics(
            total: records.count,
            dueWithinSevenDays: dueWithinSevenDays,
            expired: expired
        )
    }
}
