import Foundation

/// One StartCalendarInterval entry. Any field may be absent.
public struct LaunchCalendarEntry: Equatable, Sendable {
    public var minute: Int?
    public var hour: Int?
    public var day: Int?
    public var weekday: Int?
    public var month: Int?

    public init(minute: Int? = nil, hour: Int? = nil, day: Int? = nil, weekday: Int? = nil, month: Int? = nil) {
        self.minute = minute
        self.hour = hour
        self.day = day
        self.weekday = weekday
        self.month = month
    }

    /// True when the entry recurs on a specific weekday/day/month rather than daily.
    var isCalendarBound: Bool {
        day != nil || weekday != nil || month != nil
    }

    var timeOfDay: String {
        String(format: "%02d:%02d", hour ?? 0, minute ?? 0)
    }
}

/// Where a launch agent belongs in the grouped automation view.
public enum LaunchdGroup: String, Equatable, Sendable {
    /// Always-on / launch-at-login services (KeepAlive / RunAtLoad, no schedule).
    case infrastructure
    /// Recurring within a day (StartCalendarInterval without weekday/day, or StartInterval).
    case daily
    /// Recurs on specific weekdays, days of month, or months.
    case weeklyMonthly
}

/// Structured view of the launchd plist fields we care about.
public struct LaunchAgentDefinition: Equatable, Sendable {
    public var label: String?
    public var program: String?
    public var programArguments: [String]
    public var runAtLoad: Bool
    public var keepAlive: Bool
    public var startInterval: Int?
    public var startCalendarEntries: [LaunchCalendarEntry]

    public init(
        label: String? = nil,
        program: String? = nil,
        programArguments: [String] = [],
        runAtLoad: Bool = false,
        keepAlive: Bool = false,
        startInterval: Int? = nil,
        startCalendarEntries: [LaunchCalendarEntry] = []
    ) {
        self.label = label
        self.program = program
        self.programArguments = programArguments
        self.runAtLoad = runAtLoad
        self.keepAlive = keepAlive
        self.startInterval = startInterval
        self.startCalendarEntries = startCalendarEntries
    }

    /// "HH:mm" strings for each calendar entry (kept for compatibility / display).
    public var startCalendarInterval: [String] {
        startCalendarEntries.map(\.timeOfDay)
    }

    /// Best-effort command string: Program, else joined ProgramArguments.
    public var command: String {
        if let program, !program.isEmpty {
            return program
        }
        return programArguments.joined(separator: " ")
    }

    /// Which section of the grouped view this agent belongs to.
    public var group: LaunchdGroup {
        if startCalendarEntries.contains(where: \.isCalendarBound) {
            return .weeklyMonthly
        }
        if !startCalendarEntries.isEmpty || startInterval != nil {
            return .daily
        }
        return .infrastructure
    }

    /// Human readable schedule, or nil when there is nothing meaningful to show.
    public var scheduleDescription: String? {
        switch group {
        case .infrastructure:
            return infrastructureDescription
        case .daily:
            return dailyDescription
        case .weeklyMonthly:
            let parts = startCalendarEntries.map(Self.calendarDescription)
            return parts.isEmpty ? nil : parts.joined(separator: ", ")
        }
    }

    private var infrastructureDescription: String? {
        switch (runAtLoad, keepAlive) {
        case (true, true): return "开机自启 + 崩溃重启"
        case (true, false): return "开机自启"
        case (false, true): return "崩溃重启常驻"
        case (false, false): return nil
        }
    }

    private var dailyDescription: String? {
        if startCalendarEntries.isEmpty, let startInterval {
            return Self.intervalDescription(seconds: startInterval)
        }
        let times = startCalendarEntries.map(\.timeOfDay)
        guard let first = times.first else {
            return nil
        }
        if times.count > 3 {
            return "\(first)–\(times.last ?? first)（共 \(times.count) 次）"
        }
        return times.joined(separator: ", ")
    }

    private static func intervalDescription(seconds: Int) -> String {
        if seconds % 3600 == 0 {
            return "每 \(seconds / 3600) 小时"
        }
        if seconds % 60 == 0 {
            return "每 \(seconds / 60) 分钟"
        }
        return "每 \(seconds) 秒"
    }

    private static func calendarDescription(_ entry: LaunchCalendarEntry) -> String {
        if let day = entry.day {
            return "每月\(day)号 \(entry.timeOfDay)"
        }
        if let weekday = entry.weekday {
            return "每周\(weekdayName(weekday)) \(entry.timeOfDay)"
        }
        return entry.timeOfDay
    }

    private static func weekdayName(_ weekday: Int) -> String {
        // launchd: 0 and 7 both mean Sunday; 1 = Monday ... 6 = Saturday.
        let names = ["日", "一", "二", "三", "四", "五", "六"]
        return names[((weekday % 7) + 7) % 7]
    }
}

public enum LaunchAgentPlistParser {
    public enum ParseError: LocalizedError {
        case notADictionary

        public var errorDescription: String? {
            switch self {
            case .notADictionary:
                return "plist 根节点不是字典"
            }
        }
    }

    /// Parse raw plist data (XML or binary) into a definition.
    public static func parse(data: Data) throws -> LaunchAgentDefinition {
        let object = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let dictionary = object as? [String: Any] else {
            throw ParseError.notADictionary
        }
        return parse(dictionary)
    }

    /// Parse an already-decoded plist dictionary.
    public static func parse(_ dictionary: [String: Any]) -> LaunchAgentDefinition {
        let programArguments: [String]
        if let arguments = dictionary["ProgramArguments"] as? [Any] {
            programArguments = arguments.compactMap { $0 as? String }
        } else {
            programArguments = []
        }

        return LaunchAgentDefinition(
            label: dictionary["Label"] as? String,
            program: dictionary["Program"] as? String,
            programArguments: programArguments,
            runAtLoad: (dictionary["RunAtLoad"] as? Bool) ?? false,
            keepAlive: keepAliveFlag(dictionary["KeepAlive"]),
            startInterval: (dictionary["StartInterval"] as? NSNumber)?.intValue,
            startCalendarEntries: calendarEntries(from: dictionary["StartCalendarInterval"])
        )
    }

    /// KeepAlive may be a Bool or a dictionary of conditions; treat any present
    /// dictionary as "keep alive" for grouping purposes.
    private static func keepAliveFlag(_ value: Any?) -> Bool {
        if let flag = value as? Bool {
            return flag
        }
        return value is [String: Any]
    }

    /// StartCalendarInterval may be a single dict or an array of dicts.
    private static func calendarEntries(from value: Any?) -> [LaunchCalendarEntry] {
        let dictionaries: [[String: Any]]
        if let single = value as? [String: Any] {
            dictionaries = [single]
        } else if let many = value as? [Any] {
            dictionaries = many.compactMap { $0 as? [String: Any] }
        } else {
            return []
        }

        return dictionaries.map { entry in
            LaunchCalendarEntry(
                minute: (entry["Minute"] as? NSNumber)?.intValue,
                hour: (entry["Hour"] as? NSNumber)?.intValue,
                day: (entry["Day"] as? NSNumber)?.intValue,
                weekday: (entry["Weekday"] as? NSNumber)?.intValue,
                month: (entry["Month"] as? NSNumber)?.intValue
            )
        }
    }
}
