import Foundation
import NotchFlowCore

/// A short info/error line shown within a domain.
struct AutomationNotice: Identifiable, Equatable {
    enum Kind: Equatable {
        case info
        case error
    }

    let id = UUID()
    var text: String
    var kind: Kind
}

/// A titled card of items (e.g. "基础设施", "每日定时").
struct AutomationSubgroup: Identifiable, Equatable {
    var id: String { title }
    var title: String
    var systemImage: String
    var items: [AutomationItem]
}

/// A top-level domain shown as a section in the window.
struct AutomationDomain: Identifiable, Equatable {
    var id: String { title }
    var title: String
    var systemImage: String
    var note: String?
    var subgroups: [AutomationSubgroup]
    var notices: [AutomationNotice]

    var isEmpty: Bool {
        subgroups.allSatisfy { $0.items.isEmpty }
    }
}

/// Full snapshot returned by a single refresh.
struct AutomationSnapshot: Equatable {
    var domains: [AutomationDomain]
    var readAt: Date
}

/// Reads launchd and hermes cron state with read-only commands and file reads,
/// then organizes them into the curated grouped view. Never mutates any task.
struct AutomationInventoryService {
    private let fileManager = FileManager.default

    func load() -> AutomationSnapshot {
        let readAt = Date()
        return AutomationSnapshot(
            domains: [
                loadCron(readAt: readAt),
                loadLaunchd(readAt: readAt),
                loadWorkflows(readAt: readAt)
            ],
            readAt: readAt
        )
    }

    // MARK: - Hermes cron

    private func loadCron(readAt: Date) -> AutomationDomain {
        var notices: [AutomationNotice] = []
        var jobs: [HermesCronJob] = []

        let jobsURL = homeURL(".hermes/cron/jobs.json")

        if let hermescron = locateExecutable("hermescron") {
            // Honor a real `hermescron` command if one ever exists (read-only list).
            do {
                jobs = HermesCronParser.parseText(try runProcess(hermescron, arguments: ["list"]))
            } catch {
                notices.append(AutomationNotice(
                    text: "hermescron 读取失败：\(AutomationProbe.describe(error))",
                    kind: .error
                ))
            }
        } else if fileManager.fileExists(atPath: jobsURL.path) {
            do {
                jobs = try HermesCronParser.parseJSON(try Data(contentsOf: jobsURL))
            } catch {
                notices.append(AutomationNotice(
                    text: "读取 \(jobsURL.path) 失败：\(AutomationProbe.describe(error))",
                    kind: .error
                ))
            }
        } else if let hermes = locateHermesBinary() {
            do {
                jobs = HermesCronParser.parseText(try runProcess(hermes, arguments: ["cron", "list"]))
            } catch {
                notices.append(AutomationNotice(
                    text: "hermes cron list 读取失败：\(AutomationProbe.describe(error))",
                    kind: .error
                ))
            }
        } else {
            notices.append(AutomationNotice(text: "本机未发现 hermescron / hermes cron 配置", kind: .info))
        }

        let items = jobs.map { job -> AutomationItem in
            let friendly = job.schedule.map(HermesCronParser.friendlySchedule(cron:))
            return AutomationItem(
                id: "hermesCron:\(job.id ?? job.name)",
                category: .hermesCron,
                name: job.name,
                status: job.status,
                source: "hermes cron",
                detail: job.command ?? "",
                schedule: friendly ?? job.schedule,
                readAt: readAt,
                summary: nil
            )
        }
        .sorted { ($0.schedule ?? "") < ($1.schedule ?? "") }

        return AutomationDomain(
            title: "定时任务",
            systemImage: "clock",
            note: cronNote(for: jobs),
            subgroups: [AutomationSubgroup(title: "Hermes Cron", systemImage: "clock", items: items)],
            notices: notices
        )
    }

    private func cronNote(for jobs: [HermesCronJob]) -> String? {
        guard !jobs.isEmpty else {
            return nil
        }
        let allNoAgent = jobs.allSatisfy(\.noAgent)
        let allMonthlyDay1 = jobs.allSatisfy {
            guard let schedule = $0.schedule else { return false }
            return HermesCronParser.friendlySchedule(cron: schedule).hasPrefix("1号")
        }
        switch (allNoAgent, allMonthlyDay1) {
        case (true, true): return "所有定时任务均为脚本驱动（no_agent），每月 1 号自动执行。"
        case (true, false): return "所有定时任务均为脚本驱动（no_agent）。"
        default: return nil
        }
    }

    // MARK: - 运营 workflow（AI 知识库目录）

    /// Workflow ids whose dir name encodes the platform grouping order.
    private static let workflowPlatformOrder: [(key: String, image: String)] = [
        ("tmcs", "cart"),
        ("jst", "shippingbox"),
        ("jd", "bag"),
        ("pdd", "tag"),
        ("multi", "arrow.triangle.2.circlepath"),
        ("local", "internaldrive"),
        ("all", "square.grid.2x2")
    ]

    /// Reads the AI 知识库 per-workflow markdown frontmatter into a read-only
    /// catalog domain, grouped by platform. Never executes any workflow.
    private func loadWorkflows(readAt: Date) -> AutomationDomain {
        var notices: [AutomationNotice] = []
        let dir = homeURL("Desktop/电商Brain-AI-Knowledge/01-工作流")

        var definitions: [WorkflowDefinition] = []
        if fileManager.fileExists(atPath: dir.path) {
            do {
                let contents = try fileManager.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
                for url in contents where url.pathExtension == "md" {
                    let fallbackID = url.deletingPathExtension().lastPathComponent
                    let text = String(decoding: (try? Data(contentsOf: url)) ?? Data(), as: UTF8.self)
                    if let definition = WorkflowCatalogParser.parseFrontmatter(text, fallbackID: fallbackID) {
                        definitions.append(definition)
                    }
                }
            } catch {
                notices.append(AutomationNotice(
                    text: "读取 \(dir.path) 失败：\(AutomationProbe.describe(error))",
                    kind: .error
                ))
            }
        } else {
            notices.append(AutomationNotice(
                text: "未发现 AI 知识库 workflow 目录（\(dir.path)）",
                kind: .info
            ))
        }

        let items = definitions.map { definition -> AutomationItem in
            let platformLabel = WorkflowCatalogParser.platformLabel(definition.platform)
            return AutomationItem(
                id: "workflow:\(definition.workflowID)",
                category: .workflow,
                name: definition.name,
                status: WorkflowCatalogParser.automationStatus(for: definition.status),
                source: "AI 知识库",
                detail: definition.workflowID,
                schedule: nil,
                readAt: readAt,
                summary: nil,
                tags: [platformLabel, definition.hermesAuto ? "可自动" : "需确认"]
            )
        }

        // Bucket by primary platform, preserving a curated order; unknown
        // platforms fall into "其他".
        var byPlatform: [String: [AutomationItem]] = [:]
        for (definition, item) in zip(definitions, items) {
            byPlatform[WorkflowCatalogParser.primaryPlatform(definition.platform), default: []].append(item)
        }

        var subgroups: [AutomationSubgroup] = []
        var consumed = Set<String>()
        for entry in Self.workflowPlatformOrder {
            guard let bucket = byPlatform[entry.key], !bucket.isEmpty else {
                continue
            }
            consumed.insert(entry.key)
            subgroups.append(AutomationSubgroup(
                title: WorkflowCatalogParser.platformLabel(entry.key),
                systemImage: entry.image,
                items: bucket.sorted { $0.name < $1.name }
            ))
        }
        let leftovers = byPlatform
            .filter { !consumed.contains($0.key) }
            .flatMap(\.value)
            .sorted { $0.name < $1.name }
        if !leftovers.isEmpty {
            subgroups.append(AutomationSubgroup(title: "其他", systemImage: "square.grid.2x2", items: leftovers))
        }

        return AutomationDomain(
            title: "运营 Workflow",
            systemImage: "flowchart",
            note: definitions.isEmpty ? nil : "来自 AI 知识库的只读 workflow 目录，共 \(definitions.count) 个。",
            subgroups: subgroups,
            notices: notices
        )
    }

    // MARK: - launchd

    private func loadLaunchd(readAt: Date) -> AutomationDomain {
        var notices: [AutomationNotice] = []

        // launchctl list gives live PID / status per label.
        var runtime: [String: LaunchctlEntry] = [:]
        do {
            runtime = Dictionary(
                try launchctlEntries().map { ($0.label, $0) },
                uniquingKeysWith: { first, _ in first }
            )
        } catch {
            notices.append(AutomationNotice(
                text: "launchctl list 读取失败：\(AutomationProbe.describe(error))",
                kind: .error
            ))
        }

        let directories: [(label: String, url: URL)] = [
            ("~/Library/LaunchAgents", homeURL("Library/LaunchAgents")),
            ("/Library/LaunchAgents", URL(fileURLWithPath: "/Library/LaunchAgents")),
            ("/Library/LaunchDaemons", URL(fileURLWithPath: "/Library/LaunchDaemons"))
        ]

        var byGroup: [LaunchdGroup: [AutomationItem]] = [:]
        var seenLabels = Set<String>()

        for directory in directories {
            do {
                let entries = try launchdItems(
                    in: directory.url,
                    sourceLabel: directory.label,
                    runtime: runtime,
                    readAt: readAt
                )
                for (group, item) in entries where !seenLabels.contains(item.name + item.source) {
                    seenLabels.insert(item.name + item.source)
                    byGroup[group, default: []].append(item)
                }
            } catch {
                notices.append(AutomationNotice(
                    text: "\(directory.label) 读取失败：\(AutomationProbe.describe(error))",
                    kind: .error
                ))
            }
        }

        func subgroup(_ title: String, _ image: String, _ group: LaunchdGroup) -> AutomationSubgroup {
            // Curated items (with a known Chinese description) lead; uncurated
            // system services (e.g. Google updaters) sort to the bottom.
            let items = (byGroup[group] ?? []).sorted { lhs, rhs in
                let lhsCurated = lhs.summary != nil
                let rhsCurated = rhs.summary != nil
                if lhsCurated != rhsCurated {
                    return lhsCurated
                }
                return (lhs.schedule ?? "") < (rhs.schedule ?? "")
            }
            return AutomationSubgroup(title: title, systemImage: image, items: items)
        }

        return AutomationDomain(
            title: "macOS launchd 服务",
            systemImage: "desktopcomputer",
            note: nil,
            subgroups: [
                subgroup("基础设施", "wrench.and.screwdriver", .infrastructure),
                subgroup("每日定时", "chart.bar", .daily),
                subgroup("每周 / 每月", "calendar", .weeklyMonthly)
            ],
            notices: notices
        )
    }

    private struct LaunchctlEntry {
        var label: String
        var pid: Int?
        var status: AutomationStatus
    }

    private func launchctlEntries() throws -> [LaunchctlEntry] {
        let output = try runProcess(URL(fileURLWithPath: "/bin/launchctl"), arguments: ["list"])
        var entries: [LaunchctlEntry] = []
        for (index, line) in output.split(separator: "\n", omittingEmptySubsequences: true).enumerated() {
            if index == 0, line.hasPrefix("PID") {
                continue
            }
            let columns = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard columns.count >= 3 else {
                continue
            }
            let pid = Int(columns[0].trimmingCharacters(in: .whitespaces))
            let label = columns[2].trimmingCharacters(in: .whitespaces)
            guard !label.isEmpty else {
                continue
            }
            entries.append(LaunchctlEntry(label: label, pid: pid, status: pid != nil ? .running : .loaded))
        }
        return entries
    }

    /// Returns each plist-backed item paired with its derived group.
    private func launchdItems(
        in directory: URL,
        sourceLabel: String,
        runtime: [String: LaunchctlEntry],
        readAt: Date
    ) throws -> [(group: LaunchdGroup, item: AutomationItem)] {
        guard fileManager.fileExists(atPath: directory.path) else {
            return []
        }
        let contents = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        var results: [(LaunchdGroup, AutomationItem)] = []
        for url in contents where url.pathExtension == "plist" {
            let definition = try LaunchAgentPlistParser.parse(data: try Data(contentsOf: url))
            let label = definition.label ?? url.deletingPathExtension().lastPathComponent
            let entry = runtime[label]
            let status = entry?.status ?? (definition.group == .infrastructure ? .loaded : .scheduled)

            var detail = definition.command.isEmpty ? url.path : definition.command
            if let pid = entry?.pid {
                detail = "PID \(pid) · \(detail)"
            }

            let item = AutomationItem(
                id: "launchd:\(sourceLabel):\(label)",
                category: .launchd,
                name: CuratedAutomationCatalog.displayName(forLabel: label),
                status: status,
                source: sourceLabel,
                detail: detail,
                schedule: definition.scheduleDescription,
                readAt: readAt,
                summary: CuratedAutomationCatalog.summary(forLabel: label)
            )
            results.append((definition.group, item))
        }
        return results
    }

    // MARK: - Process / paths helpers

    private func homeURL(_ relativePath: String) -> URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(relativePath)
    }

    private func locateHermesBinary() -> URL? {
        if let hermes = locateExecutable("hermes") {
            return hermes
        }
        let candidate = homeURL(".hermes/hermes-agent/venv/bin/hermes")
        return fileManager.isExecutableFile(atPath: candidate.path) ? candidate : nil
    }

    private func locateExecutable(_ name: String) -> URL? {
        guard let output = try? runProcess(
            URL(fileURLWithPath: "/bin/bash"),
            arguments: ["-lc", "command -v \(name)"]
        ) else {
            return nil
        }
        let path = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty, fileManager.isExecutableFile(atPath: path) else {
            return nil
        }
        return URL(fileURLWithPath: path)
    }

    enum ProcessError: LocalizedError {
        case nonZeroExit(code: Int32, message: String)

        var errorDescription: String? {
            switch self {
            case let .nonZeroExit(code, message):
                let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? "退出码 \(code)" : "退出码 \(code)：\(trimmed)"
            }
        }
    }

    private func runProcess(_ executable: URL, arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        let outData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errData = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw ProcessError.nonZeroExit(
                code: process.terminationStatus,
                message: String(decoding: errData, as: UTF8.self)
            )
        }
        return String(decoding: outData, as: UTF8.self)
    }
}
