import Foundation
@testable import NotchFlowCore

@main
struct NotchFlowTestRunner {
    @MainActor
    static func main() {
        var failures = 0

        run("tracks multiple running workflows without overwriting earlier items", failures: &failures) {
            let model = NotchStatusModel(paths: temporaryPaths())

            model.apply(event(id: "orders", taskName: "订单同步", message: "读取订单", updatedAt: date(0)))
            model.apply(event(id: "profit", taskName: "利润分析", message: "生成报表", updatedAt: date(5)))

            try expectEqual(model.activeItems.map(\.workflowId), ["profit", "orders"])
            try expectEqual(model.activeItems.map(\.taskName), ["利润分析", "订单同步"])
            try expectEqual(model.activeItems.map(\.message), ["生成报表", "读取订单"])
        }

        run("prioritizes failed and waiting before recent running items", failures: &failures) {
            let model = NotchStatusModel(paths: temporaryPaths())

            model.apply(event(id: "running-new", status: .running, updatedAt: date(30)))
            model.apply(event(id: "waiting", status: .waiting, updatedAt: date(10)))
            model.apply(event(id: "failed", status: .failed, updatedAt: date(5)))
            model.apply(event(id: "running-old", status: .running, updatedAt: date(1)))

            try expectEqual(model.activeItems.map(\.workflowId), ["failed", "waiting", "running-new", "running-old"])
        }

        run("success is removed after workflow scoped auto hide", failures: &failures) {
            let model = NotchStatusModel(paths: temporaryPaths())

            model.apply(event(id: "orders", status: .running, updatedAt: date(0)))
            model.apply(event(id: "profit", status: .running, updatedAt: date(1)))
            model.apply(event(id: "orders", status: .success, updatedAt: date(2)))

            try expectEqual(model.activeItems.map(\.workflowId), ["orders", "profit"])

            model.removeWorkflow("orders")

            try expectEqual(model.activeItems.map(\.workflowId), ["profit"])
            try expect(model.hasActiveItems, "expected remaining active workflow")
        }

        run("stale running removal only removes expired workflow", failures: &failures) {
            let model = NotchStatusModel(paths: temporaryPaths())

            model.apply(event(id: "old", status: .running, updatedAt: date(0)))
            model.apply(event(id: "new", status: .running, updatedAt: date(590)))

            model.removeStaleRunningWorkflows(now: date(601), staleAfter: 600)

            try expectEqual(model.activeItems.map(\.workflowId), ["new"])
        }

        if failures > 0 {
            exit(1)
        }

        print("All NotchFlow model tests passed.")
    }

    @MainActor
    private static func run(_ name: String, failures: inout Int, _ test: () throws -> Void) {
        do {
            try test()
            print("PASS \(name)")
        } catch {
            failures += 1
            print("FAIL \(name): \(error)")
        }
    }

    private static func event(
        id: String,
        taskName: String? = nil,
        message: String = "执行中",
        progress: Double? = nil,
        status: WorkflowDisplayStatus = .running,
        updatedAt: Date
    ) -> WorkflowEvent {
        WorkflowEvent(
            workflowId: id,
            taskName: taskName ?? id,
            message: message,
            progress: progress,
            status: status,
            updatedAt: updatedAt
        )
    }

    private static func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }

    private static func temporaryPaths() -> Paths {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NotchFlowTests-\(UUID().uuidString)", isDirectory: true)
        return Paths(
            appSupportDir: directory,
            statusJSON: directory.appendingPathComponent("status.json"),
            historyJSON: directory.appendingPathComponent("history.json")
        )
    }

    private static func expect(_ condition: Bool, _ message: String) throws {
        guard condition else {
            throw TestFailure(message)
        }
    }

    private static func expectEqual<T: Equatable>(_ actual: T, _ expected: T) throws {
        guard actual == expected else {
            throw TestFailure("expected \(expected), got \(actual)")
        }
    }
}

private struct TestFailure: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
