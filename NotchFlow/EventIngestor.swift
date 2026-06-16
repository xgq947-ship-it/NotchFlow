import AppKit
import Foundation
import NotchFlowCore

/// 事件入库的唯一收口：URL Scheme 与 文件 inbox 两种 transport 都最终调用 `ingest`，
/// 由它统一负责写模型、按状态调度自动移除/失活定时器、刷新窗口可见性。
@MainActor
final class EventIngestor {
    private let model: NotchStatusModel
    private let windowController: NotchWindowController
    private var workflowTimers: [String: DispatchWorkItem] = [:]

    init(model: NotchStatusModel, windowController: NotchWindowController) {
        self.model = model
        self.windowController = windowController
    }

    func ingest(_ event: WorkflowEvent) {
        model.apply(event)
        cancelTimer(for: event.workflowId)
        switch event.status {
        case .success:
            scheduleRemoval(for: event.workflowId, after: 3.5)
        case .running:
            scheduleStaleRemoval(for: event.workflowId, after: 600)
        case .failed, .waiting, .idle:
            break
        }
        updateWindowVisibility()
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
