import Foundation

/// One hermes cron job, normalized from JSON state or `hermes cron list` text.
public struct HermesCronJob: Equatable, Sendable {
    public var id: String?
    public var name: String
    public var status: AutomationStatus
    public var schedule: String?
    /// Script file or prompt that the job runs.
    public var command: String?
    /// True when the job runs a script directly without an agent turn.
    public var noAgent: Bool

    public init(
        id: String?,
        name: String,
        status: AutomationStatus,
        schedule: String?,
        command: String?,
        noAgent: Bool = false
    ) {
        self.id = id
        self.name = name
        self.status = status
        self.schedule = schedule
        self.command = command
        self.noAgent = noAgent
    }
}

public enum HermesCronParser {
    public enum ParseError: LocalizedError {
        case malformedJSON

        public var errorDescription: String? {
            switch self {
            case .malformedJSON:
                return "hermes cron jobs.json 结构无法解析"
            }
        }
    }

    /// Parse `~/.hermes/cron/jobs.json` into jobs. Tolerant of missing fields.
    public static func parseJSON(_ data: Data) throws -> [HermesCronJob] {
        let object = try JSONSerialization.jsonObject(with: data, options: [])

        let rawJobs: [[String: Any]]
        if let root = object as? [String: Any], let jobs = root["jobs"] as? [Any] {
            rawJobs = jobs.compactMap { $0 as? [String: Any] }
        } else if let jobs = object as? [Any] {
            rawJobs = jobs.compactMap { $0 as? [String: Any] }
        } else {
            throw ParseError.malformedJSON
        }

        return rawJobs.map(job(from:))
    }

    private static func job(from raw: [String: Any]) -> HermesCronJob {
        let id = raw["id"] as? String
        let name = trimmed(raw["name"] as? String) ?? id ?? "未命名任务"

        let schedule = scheduleString(from: raw)
        let command = commandString(from: raw)
        let status = statusFromJSON(raw)
        let noAgent = (raw["no_agent"] as? Bool) ?? false

        return HermesCronJob(
            id: id,
            name: name,
            status: status,
            schedule: schedule,
            command: command,
            noAgent: noAgent
        )
    }

    /// Convert a 5-field cron expression into a friendly Chinese schedule.
    /// Falls back to the raw expression for patterns we don't handle.
    public static func friendlySchedule(cron: String) -> String {
        let fields = cron.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard fields.count == 5 else {
            return cron
        }
        let (minute, hour, dayOfMonth, month, dayOfWeek) = (fields[0], fields[1], fields[2], fields[3], fields[4])

        // Only handle the common "minute hour day-of-month * *" monthly pattern.
        guard
            month == "*", dayOfWeek == "*",
            let minuteValue = Int(minute),
            let hourValue = Int(hour),
            let dayValue = Int(dayOfMonth)
        else {
            return cron
        }
        return String(format: "%d号 %02d:%02d", dayValue, hourValue, minuteValue)
    }

    private static func scheduleString(from raw: [String: Any]) -> String? {
        if let display = trimmed(raw["schedule_display"] as? String) {
            return display
        }
        if let schedule = raw["schedule"] as? [String: Any] {
            return trimmed(schedule["display"] as? String) ?? trimmed(schedule["expr"] as? String)
        }
        return trimmed(raw["schedule"] as? String)
    }

    private static func commandString(from raw: [String: Any]) -> String? {
        if let script = trimmed(raw["script"] as? String) {
            return script
        }
        return trimmed(raw["prompt"] as? String)
    }

    private static func statusFromJSON(_ raw: [String: Any]) -> AutomationStatus {
        let enabled = (raw["enabled"] as? Bool) ?? true
        let pausedAt = trimmed(raw["paused_at"] as? String)
        let state = (trimmed(raw["state"] as? String) ?? "").lowercased()

        if !enabled || pausedAt != nil || state == "paused" {
            return .paused
        }
        if (trimmed(raw["last_status"] as? String) ?? "").lowercased() == "error" {
            return .error
        }
        return .scheduled
    }

    /// Tolerant parse of `hermes cron list` plain-text output. Used as a fallback
    /// when structured JSON state is unavailable.
    public static func parseText(_ text: String) -> [HermesCronJob] {
        var jobs: [HermesCronJob] = []

        var currentID: String?
        var currentStatus: AutomationStatus = .unknown
        var currentName: String?
        var currentSchedule: String?
        var currentCommand: String?

        func flush() {
            guard currentID != nil || currentName != nil else {
                return
            }
            jobs.append(
                HermesCronJob(
                    id: currentID,
                    name: currentName ?? currentID ?? "未命名任务",
                    status: currentStatus,
                    schedule: currentSchedule,
                    command: currentCommand
                )
            )
            currentID = nil
            currentStatus = .unknown
            currentName = nil
            currentSchedule = nil
            currentCommand = nil
        }

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                continue
            }

            if let header = headerLine(line) {
                flush()
                currentID = header.id
                currentStatus = header.status
            } else if let value = fieldValue(line, key: "Name") {
                currentName = value
            } else if let value = fieldValue(line, key: "Schedule") {
                currentSchedule = value
            } else if let value = fieldValue(line, key: "Script") {
                currentCommand = value
            } else if let value = fieldValue(line, key: "Prompt"), currentCommand == nil {
                currentCommand = value
            }
        }
        flush()

        return jobs
    }

    /// Matches lines like "f17b1ee2382f [active]".
    private static func headerLine(_ line: String) -> (id: String, status: AutomationStatus)? {
        guard line.hasSuffix("]"), let open = line.lastIndex(of: "[") else {
            return nil
        }
        let id = line[line.startIndex..<open].trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty, !id.contains(" ") else {
            return nil
        }
        let bracket = line[line.index(after: open)..<line.index(before: line.endIndex)]
            .trimmingCharacters(in: .whitespaces)
            .lowercased()
        return (id, status(forBracket: bracket))
    }

    private static func status(forBracket bracket: String) -> AutomationStatus {
        switch bracket {
        case "active", "scheduled", "enabled":
            return .scheduled
        case "paused", "disabled":
            return .paused
        case "error", "failed":
            return .error
        default:
            return .unknown
        }
    }

    private static func fieldValue(_ line: String, key: String) -> String? {
        let prefix = "\(key):"
        guard line.hasPrefix(prefix) else {
            return nil
        }
        return trimmed(String(line.dropFirst(prefix.count)))
    }

    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}
