import Foundation

enum EnvironmentController {
    static let enabledKey = "NOTCHFLOW_ENABLED"

    static func enable() {
        runLaunchctl(["setenv", enabledKey, "1"])
    }

    static func disable() {
        runLaunchctl(["unsetenv", enabledKey])
    }

    private static func runLaunchctl(_ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            // Environment sync is best-effort; URL display must keep working.
        }
    }
}
