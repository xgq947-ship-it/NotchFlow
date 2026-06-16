import Foundation

public struct RunningApplicationSnapshot: Equatable, Sendable {
    public var processIdentifier: Int32
    public var bundleIdentifier: String?
    public var launchDate: Date?

    public init(processIdentifier: Int32, bundleIdentifier: String?, launchDate: Date?) {
        self.processIdentifier = processIdentifier
        self.bundleIdentifier = bundleIdentifier
        self.launchDate = launchDate
    }
}

public enum SingleInstancePolicy {
    public static func shouldTerminateCurrentProcess(
        currentProcessIdentifier: Int32,
        bundleIdentifier: String?,
        runningApplications: [RunningApplicationSnapshot]
    ) -> Bool {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else {
            return false
        }

        let matchingApplications = runningApplications
            .filter { $0.bundleIdentifier == bundleIdentifier }
            .sorted(by: launchOrder)

        guard matchingApplications.count > 1 else {
            return false
        }

        return matchingApplications.first?.processIdentifier != currentProcessIdentifier
    }

    private static func launchOrder(_ lhs: RunningApplicationSnapshot, _ rhs: RunningApplicationSnapshot) -> Bool {
        switch (lhs.launchDate, rhs.launchDate) {
        case let (left?, right?) where left != right:
            return left < right
        case (nil, _?):
            return true
        case (_?, nil):
            return false
        default:
            return lhs.processIdentifier < rhs.processIdentifier
        }
    }
}
