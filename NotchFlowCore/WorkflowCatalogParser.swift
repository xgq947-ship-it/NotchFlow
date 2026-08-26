import Foundation

/// One运营 workflow definition, read from the AI 知识库 per-workflow markdown
/// frontmatter (`电商Brain-AI-Knowledge/01-工作流/<id>.md`). This is a read-only
/// catalog of "what can be run", not a live runtime status.
public struct WorkflowDefinition: Equatable, Sendable {
    public var workflowID: String
    /// 中文展示名（cn_name），缺失时回退到 workflowID。
    public var name: String
    /// 平台标识，如 `tmcs` / `jst` / `jd` / `pdd` / `local` / `multi` / `all`，可为复合 `local/jst`。
    public var platform: String
    /// frontmatter `status`，通常为 `active`。
    public var status: String
    /// 是否允许 Hermes 自动调用（frontmatter `hermes_auto`）。
    public var hermesAuto: Bool
    /// 真实执行命令（`run_cmd`），缺失时回退 dry-run。
    public var runCommand: String?
    /// frontmatter `updated` 日期字符串。
    public var updated: String?

    public init(
        workflowID: String,
        name: String,
        platform: String,
        status: String,
        hermesAuto: Bool,
        runCommand: String?,
        updated: String?
    ) {
        self.workflowID = workflowID
        self.name = name
        self.platform = platform
        self.status = status
        self.hermesAuto = hermesAuto
        self.runCommand = runCommand
        self.updated = updated
    }
}

public enum WorkflowCatalogParser {
    /// Parse the YAML frontmatter block of a `01-工作流/<id>.md` file into a
    /// `WorkflowDefinition`. Returns nil when the document is not a `type:
    /// workflow` entry or has no usable id. Tolerant of quoting and field order.
    public static func parseFrontmatter(_ text: String, fallbackID: String? = nil) -> WorkflowDefinition? {
        guard let fields = frontmatterFields(text) else {
            return fallbackID.map { emptyDefinition(id: $0) }
        }

        // Only surface workflow documents; the KB also holds overview/SOP files
        // that share the directory layout in other folders.
        if let type = fields["type"], type != "workflow" {
            return nil
        }

        let workflowID = fields["workflow_id"] ?? fallbackID
        guard let workflowID, !workflowID.isEmpty else {
            return nil
        }

        let name = fields["cn_name"].flatMap { $0.isEmpty ? nil : $0 } ?? workflowID
        let platform = fields["platform"].flatMap { $0.isEmpty ? nil : $0 } ?? "all"
        let status = fields["status"] ?? "active"
        let hermesAuto = boolValue(fields["hermes_auto"])
        let runCommand = nonEmpty(fields["run_cmd"]) ?? nonEmpty(fields["dry_run_cmd"])

        return WorkflowDefinition(
            workflowID: workflowID,
            name: name,
            platform: platform,
            status: status,
            hermesAuto: hermesAuto,
            runCommand: runCommand,
            updated: nonEmpty(fields["updated"])
        )
    }

    /// Chinese label for a platform token, e.g. `tmcs` → 猫超. Compound tokens
    /// like `local/jst` map each segment and rejoin with `/`.
    public static func platformLabel(_ platform: String) -> String {
        platform
            .split(separator: "/", omittingEmptySubsequences: true)
            .map { segment -> String in
                switch segment.trimmingCharacters(in: .whitespaces).lowercased() {
                case "tmcs": return "猫超"
                case "jst": return "聚水潭"
                case "jd": return "京东"
                case "pdd": return "拼多多"
                case "local": return "本地"
                case "nas": return "网盘"
                case "multi": return "多平台"
                case "all": return "通用"
                default: return String(segment)
                }
            }
            .joined(separator: "/")
    }

    /// Primary grouping token (first platform segment, lowercased).
    public static func primaryPlatform(_ platform: String) -> String {
        platform
            .split(separator: "/", omittingEmptySubsequences: true)
            .first
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            ?? "all"
    }

    /// Map the frontmatter status string onto a normalized AutomationStatus.
    /// Active catalog entries are `.available`; archived/disabled ones `.paused`.
    public static func automationStatus(for status: String) -> AutomationStatus {
        let normalized = status.lowercased()
        if normalized.contains("archiv") || normalized.contains("deprecat")
            || normalized.contains("disabled") || normalized.contains("paused") {
            return .paused
        }
        return .available
    }

    // MARK: - Helpers

    private static func emptyDefinition(id: String) -> WorkflowDefinition {
        WorkflowDefinition(
            workflowID: id,
            name: id,
            platform: "all",
            status: "active",
            hermesAuto: false,
            runCommand: nil,
            updated: nil
        )
    }

    /// Extract the top `---` … `---` frontmatter block into a flat key/value map.
    /// Nested/array values (e.g. `triggers: [...]`) are ignored; we only need
    /// the scalar fields. Returns nil when no frontmatter block is present.
    private static func frontmatterFields(_ text: String) -> [String: String]? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var index = 0
        // Skip leading blank lines, then require an opening fence.
        while index < lines.count, lines[index].trimmingCharacters(in: .whitespaces).isEmpty {
            index += 1
        }
        guard index < lines.count, lines[index].trimmingCharacters(in: .whitespaces) == "---" else {
            return nil
        }
        index += 1

        var fields: [String: String] = [:]
        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "---" {
                return fields
            }
            // Only parse top-level `key: value` pairs (no indentation → not a
            // nested list/dict member).
            if !line.hasPrefix(" "), !line.hasPrefix("\t"),
               let colon = line.firstIndex(of: ":") {
                let key = String(line[line.startIndex..<colon]).trimmingCharacters(in: .whitespaces)
                let rawValue = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                if !key.isEmpty {
                    fields[key] = unquote(rawValue)
                }
            }
            index += 1
        }
        // Unterminated frontmatter — treat what we collected as usable.
        return fields
    }

    private static func unquote(_ value: String) -> String {
        guard value.count >= 2 else {
            return value
        }
        let first = value.first
        let last = value.last
        if (first == "\"" && last == "\"") || (first == "'" && last == "'") {
            return String(value.dropFirst().dropLast())
        }
        return value
    }

    private static func boolValue(_ value: String?) -> Bool {
        switch value?.lowercased() {
        case "true", "yes", "1", "✅": return true
        default: return false
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else {
            return nil
        }
        return value
    }
}
