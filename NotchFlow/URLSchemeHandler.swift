import AppKit
import Foundation
import NotchFlowCore

@MainActor
final class URLSchemeHandler: NSObject {
    private let model: NotchStatusModel
    private let windowController: NotchWindowController
    private var workflowTimers: [String: DispatchWorkItem] = [:]

    init(model: NotchStatusModel, windowController: NotchWindowController) {
        self.model = model
        self.windowController = windowController
    }

    func handle(_ url: URL) {
        guard let event = Self.event(from: url) else {
            return
        }
        model.apply(event)
        cancelTimer(for: event.workflowId)
        switch event.status {
        case .success:
            scheduleRemoval(for: event.workflowId, after: 2)
        case .running:
            scheduleStaleRemoval(for: event.workflowId, after: 600)
        case .failed, .waiting:
            break
        case .idle:
            break
        }
        updateWindowVisibility()
    }

    nonisolated static func event(from url: URL) -> WorkflowEvent? {
        guard url.scheme == "notchflow", url.host == "workflow" else {
            return nil
        }
        let action = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let defaultStatus = status(for: action) else {
            return nil
        }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        let workflowId = (items["workflow_id"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !workflowId.isEmpty else {
            return nil
        }
        let taskName = nonEmpty(items["task_name"]) ?? workflowId
        let message = nonEmpty(items["message"]) ?? defaultMessage(for: action)
        let progress = Double(nonEmpty(items["progress"]) ?? "")
        let status = items["status"].flatMap(WorkflowDisplayStatus.init(rawValue:)) ?? defaultStatus
        return WorkflowEvent(
            workflowId: workflowId,
            taskName: taskName,
            message: message,
            progress: progress.map { min(max($0, 0), 1) },
            status: status,
            updatedAt: .now
        )
    }

    private nonisolated static func status(for action: String) -> WorkflowDisplayStatus? {
        switch action {
        case "start", "update": return .running
        case "success": return .success
        case "failed": return .failed
        case "waiting": return .waiting
        default: return nil
        }
    }

    private nonisolated static func defaultMessage(for action: String) -> String {
        switch action {
        case "start": return "开始执行"
        case "success": return "执行完成"
        case "failed": return "执行失败"
        case "waiting": return "等待人工处理"
        default: return "正在执行"
        }
    }

    private nonisolated static func nonEmpty(_ value: String?) -> String? {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func scheduleRemoval(for workflowId: String, after delay: TimeInterval) {
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else {
                    return
                }
                self.workflowTimers.removeValue(forKey: workflowId)
                self.model.removeWorkflow(workflowId)
                self.updateWindowVisibility()
            }
        }
        workflowTimers[workflowId] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func scheduleStaleRemoval(for workflowId: String, after delay: TimeInterval) {
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else {
                    return
                }
                self.workflowTimers.removeValue(forKey: workflowId)
                self.model.removeStaleRunningWorkflows(staleAfter: delay)
                self.updateWindowVisibility()
            }
        }
        workflowTimers[workflowId] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func cancelTimer(for workflowId: String) {
        workflowTimers[workflowId]?.cancel()
        workflowTimers.removeValue(forKey: workflowId)
    }

    private func updateWindowVisibility() {
        if model.hasActiveItems {
            windowController.show()
        } else {
            windowController.hide()
        }
    }
}
