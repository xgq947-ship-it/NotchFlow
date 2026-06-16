import Foundation
import SwiftUI

public enum WorkflowDisplayStatus: String, Codable, Equatable, Sendable {
    case idle
    case running
    case success
    case failed
    case waiting

    public var label: String {
        switch self {
        case .idle: return "IDLE"
        case .running: return "RUNNING"
        case .success: return "DONE"
        case .failed: return "FAILED"
        case .waiting: return "WAITING"
        }
    }

    public var accentColor: Color {
        switch self {
        case .idle: return .secondary
        // running 用青蓝、success 用绿，拉开区分度（旧版两者都偏绿、难分辨）。
        case .running: return Color(red: 0.27, green: 0.67, blue: 1.0)
        case .success: return Color(red: 0.20, green: 0.85, blue: 0.45)
        case .failed: return Color(red: 0.95, green: 0.25, blue: 0.24)
        case .waiting: return Color(red: 1.0, green: 0.62, blue: 0.20)
        }
    }
}

public struct WorkflowEvent: Codable, Equatable, Sendable {
    public var workflowId: String
    public var taskName: String
    public var message: String
    public var progress: Double?
    public var status: WorkflowDisplayStatus
    public var updatedAt: Date

    public init(
        workflowId: String,
        taskName: String,
        message: String,
        progress: Double?,
        status: WorkflowDisplayStatus,
        updatedAt: Date
    ) {
        self.workflowId = workflowId
        self.taskName = taskName
        self.message = message
        self.progress = progress
        self.status = status
        self.updatedAt = updatedAt
    }
}

public struct WorkflowDisplayItem: Codable, Equatable, Identifiable, Sendable {
    public var workflowId: String
    public var taskName: String
    public var message: String
    public var progress: Double?
    public var status: WorkflowDisplayStatus
    public var updatedAt: Date

    public var id: String {
        workflowId
    }

    public init(event: WorkflowEvent) {
        workflowId = event.workflowId
        taskName = event.taskName
        message = event.message
        progress = event.progress
        status = event.status
        updatedAt = event.updatedAt
    }

    public static var idle: WorkflowDisplayItem {
        WorkflowDisplayItem(
            event: WorkflowEvent(
                workflowId: "notchflow",
                taskName: "NotchFlow",
                message: "等待 workflow 触发",
                progress: nil,
                status: .idle,
                updatedAt: .now
            )
        )
    }
}

@MainActor
public final class NotchStatusModel: ObservableObject {
    @Published public private(set) var workflowId: String = "notchflow"
    @Published public private(set) var taskName: String = "NotchFlow"
    @Published public private(set) var message: String = "等待 workflow 触发"
    @Published public private(set) var progress: Double?
    @Published public private(set) var status: WorkflowDisplayStatus = .idle
    @Published public private(set) var updatedAt: Date = .now
    @Published public private(set) var activeItems: [WorkflowDisplayItem] = []
    @Published public private(set) var history: [WorkflowEvent] = []

    private let paths: Paths
    private var itemsByWorkflowId: [String: WorkflowDisplayItem] = [:]

    public init(paths: Paths = .live) {
        self.paths = paths
    }

    public var hasActiveItems: Bool {
        !activeItems.isEmpty
    }

    public var primaryItem: WorkflowDisplayItem {
        activeItems.first ?? .idle
    }

    public func apply(_ event: WorkflowEvent) {
        if event.status == .idle {
            itemsByWorkflowId.removeValue(forKey: event.workflowId)
        } else {
            itemsByWorkflowId[event.workflowId] = WorkflowDisplayItem(event: event)
        }
        refreshActiveItems()
        history.append(event)
        if history.count > 80 {
            history.removeFirst(history.count - 80)
        }
        persist(event)
    }

    public func removeWorkflow(_ workflowId: String) {
        itemsByWorkflowId.removeValue(forKey: workflowId)
        refreshActiveItems()
    }

    public func removeStaleRunningWorkflows(now: Date = .now, staleAfter: TimeInterval) {
        itemsByWorkflowId = itemsByWorkflowId.filter { _, item in
            guard item.status == .running else {
                return true
            }
            return now.timeIntervalSince(item.updatedAt) < staleAfter
        }
        refreshActiveItems()
    }

    public func visibleItems(limit: Int) -> [WorkflowDisplayItem] {
        Array(activeItems.prefix(max(0, limit)))
    }

    public func overflowCount(limit: Int) -> Int {
        max(0, activeItems.count - max(0, limit))
    }

    public func resetToIdle() {
        itemsByWorkflowId.removeAll()
        refreshActiveItems()
    }

    private func refreshActiveItems() {
        activeItems = itemsByWorkflowId.values.sorted(by: Self.sortItems)
        let primary = primaryItem
        workflowId = primary.workflowId
        taskName = primary.taskName
        message = primary.message
        progress = primary.progress
        status = primary.status
        updatedAt = primary.updatedAt
    }

    private nonisolated static func sortItems(_ lhs: WorkflowDisplayItem, _ rhs: WorkflowDisplayItem) -> Bool {
        let leftPriority = priority(for: lhs.status)
        let rightPriority = priority(for: rhs.status)
        if leftPriority != rightPriority {
            return leftPriority < rightPriority
        }
        if lhs.updatedAt != rhs.updatedAt {
            return lhs.updatedAt > rhs.updatedAt
        }
        return lhs.workflowId < rhs.workflowId
    }

    private nonisolated static func priority(for status: WorkflowDisplayStatus) -> Int {
        switch status {
        case .failed: return 0
        case .waiting: return 1
        case .success: return 2
        case .running: return 3
        case .idle: return 4
        }
    }

    private func persist(_ event: WorkflowEvent) {
        do {
            try paths.writeStatus(event)
            try paths.writeHistory(history)
        } catch {
            // Cache/debug persistence must never affect the display app.
        }
    }
}
