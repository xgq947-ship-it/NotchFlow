import Foundation
import SwiftUI

/// Which automation subsystem an item came from.
public enum AutomationCategory: String, Codable, Equatable, Sendable {
    case launchd
    case hermesCron
    /// 运营自动化 workflow 目录条目（只读，来自 AI 知识库 frontmatter）。
    case workflow

    public var title: String {
        switch self {
        case .launchd: return "Launchd"
        case .hermesCron: return "HermesCron"
        case .workflow: return "Workflow"
        }
    }
}

/// Normalized, read-only status shared across launchd and hermes cron jobs.
public enum AutomationStatus: String, Codable, Equatable, Sendable {
    /// launchd job currently has a live PID.
    case running
    /// launchd job is loaded but not currently running.
    case loaded
    /// Scheduled / enabled but waiting for its next trigger.
    case scheduled
    /// Explicitly paused or disabled.
    case paused
    /// Last run reported an error.
    case error
    /// Catalog entry that is available to run on demand (not a live runtime state).
    case available
    /// Status could not be determined.
    case unknown

    public var label: String {
        switch self {
        case .running: return "运行中"
        case .loaded: return "已加载"
        case .scheduled: return "启用"
        case .paused: return "已暂停"
        case .error: return "失败"
        case .available: return "可用"
        case .unknown: return "未知"
        }
    }

    public var accentColor: Color {
        switch self {
        // running 绿、loaded 青——拉开"运行中 vs 已加载未运行"的区分度。
        case .running: return Color(red: 0.20, green: 0.85, blue: 0.45)
        case .loaded: return Color(red: 0.30, green: 0.78, blue: 0.80)
        case .scheduled: return Color(red: 0.36, green: 0.65, blue: 0.98)
        case .paused: return Color(red: 1.0, green: 0.62, blue: 0.20)
        case .error: return Color(red: 0.95, green: 0.25, blue: 0.24)
        case .available: return Color(red: 0.55, green: 0.55, blue: 0.95)
        case .unknown: return .secondary
        }
    }

    public var systemImage: String {
        switch self {
        case .running: return "bolt.fill"
        case .loaded: return "circle.dashed"
        case .scheduled: return "clock.fill"
        case .paused: return "pause.fill"
        case .error: return "exclamationmark.triangle.fill"
        case .available: return "circle.grid.cross"
        case .unknown: return "questionmark.circle"
        }
    }
}

/// A single read-only automation entry shown in the list window.
public struct AutomationItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var category: AutomationCategory
    /// Label (launchd) or job name (hermes cron).
    public var name: String
    public var status: AutomationStatus
    /// Where the item was read from, e.g. "~/Library/LaunchAgents" or "hermes cron".
    public var source: String
    /// Program path or command associated with the item.
    public var detail: String
    /// Optional schedule description (StartInterval / StartCalendarInterval / cron expr).
    public var schedule: String?
    /// Curated human description (e.g. "代理客户端"), when available.
    public var summary: String?
    /// Short descriptive chips (e.g. 平台 / 是否可自动调用), rendered before the status badge.
    public var tags: [String]
    /// When this snapshot was read.
    public var readAt: Date

    public init(
        id: String,
        category: AutomationCategory,
        name: String,
        status: AutomationStatus,
        source: String,
        detail: String,
        schedule: String?,
        readAt: Date,
        summary: String? = nil,
        tags: [String] = []
    ) {
        self.id = id
        self.category = category
        self.name = name
        self.status = status
        self.source = source
        self.detail = detail
        self.schedule = schedule
        self.summary = summary
        self.tags = tags
        self.readAt = readAt
    }
}

/// Result of probing one automation source. A failed probe records an error
/// message instead of crashing so the UI can surface it.
public struct AutomationSourceResult: Equatable, Sendable {
    public var source: String
    public var items: [AutomationItem]
    public var errorMessage: String?

    public init(source: String, items: [AutomationItem] = [], errorMessage: String? = nil) {
        self.source = source
        self.items = items
        self.errorMessage = errorMessage
    }
}

/// Wraps a throwing read so any failure becomes an error result instead of a crash.
public enum AutomationProbe {
    public static func capture(
        source: String,
        _ perform: () throws -> [AutomationItem]
    ) -> AutomationSourceResult {
        do {
            return AutomationSourceResult(source: source, items: try perform())
        } catch {
            return AutomationSourceResult(
                source: source,
                items: [],
                errorMessage: describe(error)
            )
        }
    }

    public static func describe(_ error: Error) -> String {
        let localized = (error as? LocalizedError)?.errorDescription
        return localized ?? String(describing: error)
    }
}
