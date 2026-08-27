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

        run("single instance policy terminates later duplicate app instance", failures: &failures) {
            let bundleId = "com.dasheng.NotchFlow"
            let runningApplications = [
                RunningApplicationSnapshot(
                    processIdentifier: 100,
                    bundleIdentifier: bundleId,
                    launchDate: date(10)
                ),
                RunningApplicationSnapshot(
                    processIdentifier: 200,
                    bundleIdentifier: bundleId,
                    launchDate: date(20)
                ),
                RunningApplicationSnapshot(
                    processIdentifier: 300,
                    bundleIdentifier: "com.example.Other",
                    launchDate: date(1)
                )
            ]

            try expect(
                !SingleInstancePolicy.shouldTerminateCurrentProcess(
                    currentProcessIdentifier: 100,
                    bundleIdentifier: bundleId,
                    runningApplications: runningApplications
                ),
                "expected earliest NotchFlow process to stay alive"
            )
            try expect(
                SingleInstancePolicy.shouldTerminateCurrentProcess(
                    currentProcessIdentifier: 200,
                    bundleIdentifier: bundleId,
                    runningApplications: runningApplications
                ),
                "expected later NotchFlow process to terminate"
            )
        }

        run("inbox codec round-trips a workflow event", failures: &failures) {
            let original = event(
                id: "orders",
                taskName: "订单同步",
                message: "读取订单",
                progress: 0.5,
                status: .running,
                updatedAt: date(1_700_000_000)
            )
            let data = try WorkflowEventCodec.encode(original)
            let decoded = try WorkflowEventCodec.decode(data)

            try expectEqual(decoded.workflowId, original.workflowId)
            try expectEqual(decoded.taskName, original.taskName)
            try expectEqual(decoded.message, original.message)
            try expectEqual(decoded.progress, original.progress)
            try expectEqual(decoded.status, original.status)
            try expectEqual(Int(decoded.updatedAt.timeIntervalSince1970), 1_700_000_000)
        }

        run("inbox codec decodes python-style UTC iso8601 with Z", failures: &failures) {
            let json = """
            {"message":"开始执行","status":"running","taskName":"利润分析","updatedAt":"2026-06-16T04:00:00Z","workflowId":"profit"}
            """
            let decoded = try WorkflowEventCodec.decode(Data(json.utf8))

            try expectEqual(decoded.workflowId, "profit")
            try expectEqual(decoded.taskName, "利润分析")
            try expectEqual(decoded.status, .running)
            try expect(decoded.progress == nil, "missing progress must decode as nil")
        }

        run("inbox codec decodes fractional-second iso8601 timestamps", failures: &failures) {
            let json = """
            {"message":"读取中","status":"running","taskName":"订单同步","updatedAt":"2026-06-16T04:00:00.123Z","workflowId":"orders"}
            """
            let decoded = try WorkflowEventCodec.decode(Data(json.utf8))

            try expectEqual(decoded.workflowId, "orders")
            try expectEqual(Int(decoded.updatedAt.timeIntervalSince1970), 1_781_582_400)
        }

        run("live paths expose inbox dir and lock file under app support", failures: &failures) {
            let paths = Paths.live

            try expect(paths.inboxDir.path.hasSuffix("NotchFlow/inbox"), "inbox must live under the app support dir")
            try expect(paths.lockFile.lastPathComponent == "runtime.lock", "lock file must be runtime.lock")
            try expect(
                paths.subscriptionsDatabase.path.hasSuffix("NotchFlow/subscriptions.sqlite"),
                "subscription database must live under the app support dir"
            )
            try expectEqual(paths.inboxDir.deletingLastPathComponent().path, paths.appSupportDir.path)
        }

        run("subscription dates use calendar days and exact status boundaries", failures: &failures) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
            let now = calendar.date(from: DateComponents(
                calendar: calendar,
                timeZone: calendar.timeZone,
                year: 2026,
                month: 8,
                day: 14,
                hour: 23,
                minute: 58
            ))!

            let expectations: [(Int, SubscriptionStatus)] = [
                (31, .normal),
                (30, .upcoming),
                (8, .upcoming),
                (7, .warning),
                (1, .warning),
                (0, .dueToday),
                (-1, .expired)
            ]
            for (offset, expectedStatus) in expectations {
                let expiry = calendar.date(byAdding: .day, value: offset, to: now)!
                let subscriptionDate = SubscriptionDate(date: expiry, calendar: calendar)
                try expectEqual(subscriptionDate.daysRemaining(from: now, calendar: calendar), offset)
                try expectEqual(SubscriptionStatus.resolve(daysRemaining: offset), expectedStatus)
            }

            try expectEqual(SubscriptionStatus.remainingText(daysRemaining: 18), "还有 18 天到期")
            try expectEqual(SubscriptionStatus.remainingText(daysRemaining: 0), "今天到期")
            try expectEqual(SubscriptionStatus.remainingText(daysRemaining: -5), "已过期 5 天")
            try expect(SubscriptionDate(iso8601: "2026-02-30") == nil, "invalid local date must be rejected")
        }

        run("subscription query combines search filters sorting and statistics", failures: &failures) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            let now = calendar.date(from: DateComponents(year: 2026, month: 8, day: 14, hour: 12))!

            func record(
                id: String,
                name: String,
                account: String? = nil,
                notes: String? = nil,
                days: Int,
                autoRenew: Bool = false,
                createdAt: TimeInterval
            ) -> SubscriptionRecord {
                let expiry = calendar.date(byAdding: .day, value: days, to: now)!
                return SubscriptionRecord(
                    id: UUID(uuidString: id)!,
                    name: name,
                    account: account,
                    expiryDate: SubscriptionDate(date: expiry, calendar: calendar),
                    isAutoRenew: autoRenew,
                    notes: notes,
                    createdAt: Date(timeIntervalSince1970: createdAt),
                    updatedAt: Date(timeIntervalSince1970: createdAt)
                )
            }

            let records = [
                record(id: "00000000-0000-0000-0000-000000000001", name: "Old VPN", days: -4, createdAt: 1),
                record(id: "00000000-0000-0000-0000-000000000002", name: "Claude", account: "team@example.com", days: 3, autoRenew: true, createdAt: 2),
                record(id: "00000000-0000-0000-0000-000000000003", name: "Notion", notes: "Claude 项目资料", days: 10, createdAt: 3),
                record(id: "00000000-0000-0000-0000-000000000004", name: "Dropbox", days: 40, createdAt: 4)
            ]

            let upcoming = SubscriptionQuery.apply(
                records: records,
                searchText: "",
                filter: .upcoming,
                sort: .expiryDate,
                now: now,
                calendar: calendar
            )
            try expectEqual(upcoming.map(\.name), ["Claude", "Notion"])

            let searched = SubscriptionQuery.apply(
                records: records,
                searchText: "Claude",
                filter: .all,
                sort: .name,
                now: now,
                calendar: calendar
            )
            try expectEqual(searched.map(\.name), ["Claude", "Notion"])

            let autoRenew = SubscriptionQuery.apply(
                records: records,
                searchText: "team@example.com",
                filter: .autoRenew,
                sort: .createdAt,
                now: now,
                calendar: calendar
            )
            try expectEqual(autoRenew.map(\.name), ["Claude"])

            let statistics = SubscriptionQuery.statistics(records: records, now: now, calendar: calendar)
            try expectEqual(statistics, SubscriptionStatistics(total: 4, dueWithinSevenDays: 1, expired: 1))
        }

        run("subscription database persists create update and delete across reopen", failures: &failures) {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("NotchFlowSubscriptionTests-\(UUID().uuidString)", isDirectory: true)
            let databaseURL = directory.appendingPathComponent("subscriptions.sqlite")
            defer { try? FileManager.default.removeItem(at: directory) }

            let id = UUID()
            let original = SubscriptionRecord(
                id: id,
                name: "Mullvad VPN",
                account: "vpn@example.com",
                plan: "Standard",
                price: Decimal(string: "5.50"),
                currency: "EUR",
                startDate: SubscriptionDate(year: 2026, month: 8, day: 1),
                expiryDate: SubscriptionDate(year: 2026, month: 9, day: 1),
                cycle: .monthly,
                isAutoRenew: true,
                notes: "个人 VPN",
                createdAt: date(1_700_000_000),
                updatedAt: date(1_700_000_000)
            )

            do {
                let database = try SubscriptionDatabase(url: databaseURL)
                try database.save(original)
                try expectEqual(try database.fetchAll().map(\.id), [id])
            }

            do {
                let reopened = try SubscriptionDatabase(url: databaseURL)
                var loaded = try reopened.fetchAll()
                try expectEqual(loaded.count, 1)
                try expectEqual(loaded[0].name, "Mullvad VPN")
                try expectEqual(loaded[0].price, Decimal(string: "5.5"))
                try expectEqual(loaded[0].expiryDate.iso8601, "2026-09-01")
                try expectEqual(loaded[0].isAutoRenew, true)

                loaded[0].plan = "Pro"
                loaded[0].updatedAt = date(1_700_000_100)
                try reopened.save(loaded[0])

                let updated = try reopened.fetchAll()
                try expectEqual(updated[0].plan, "Pro")
                try expectEqual(updated[0].createdAt, original.createdAt)
                try expectEqual(updated[0].updatedAt, date(1_700_000_100))

                try reopened.delete(id: id)
                try expect((try reopened.fetchAll()).isEmpty, "deleted subscription must not remain")
            }
        }

        run("release info exposes first packaged version", failures: &failures) {
            try expectEqual(ReleaseInfo.version, "1.0.0")
            try expectEqual(ReleaseInfo.build, "100")
            try expectEqual(ReleaseInfo.interfaceVersion, "1")
        }

        run("diagnostics snapshot exposes app and NotchFlow paths", failures: &failures) {
            let paths = temporaryPaths()
            let snapshot = DiagnosticsSnapshot(
                version: "1.0.0",
                build: "100",
                interfaceVersion: "1",
                appPath: "/Applications/NotchFlow.app",
                paths: paths,
                isInboxListening: true,
                launchAtLoginEnabled: false
            )

            try expectEqual(snapshot.versionLine, "版本号：1.0.0")
            try expectEqual(snapshot.buildLine, "Build：100")
            try expectEqual(snapshot.interfaceLine, "接口版本：1")
            try expectEqual(snapshot.appPathLine, "App 路径：/Applications/NotchFlow.app")
            try expect(snapshot.inboxPathLine.hasSuffix("/inbox"), "expected inbox path line")
            try expect(snapshot.lockPathLine.hasSuffix("/runtime.lock"), "expected lock path line")
            try expectEqual(snapshot.listenerLine, "inbox 监听：运行中")
            try expectEqual(snapshot.launchAtLoginLine, "开机自动启动：关闭")
        }

        run("package script declares dmg release contract", failures: &failures) {
            let script = try String(contentsOfFile: "script/package_dmg.sh", encoding: .utf8)

            try expect(script.contains("APP_VERSION=\"1.0.0\""), "package script must declare version")
            try expect(
                script.contains("BUNDLE_ID=\"com.dasheng.NotchFlow.v2\""),
                "packaged app must use the repaired v2 menu-bar identity"
            )
            try expect(script.contains("CFBundleShortVersionString"), "package script must write short version")
            try expect(script.contains("CFBundleVersion"), "package script must write build number")
            try expect(script.contains("hdiutil create"), "package script must create a DMG")
            try expect(script.contains("codesign"), "package script must sign the app bundle")
            try expect(script.contains("/Applications"), "package script must add Applications shortcut")
        }

        run("release guide documents the first dmg flow", failures: &failures) {
            let guide = try String(contentsOfFile: "docs/release.md", encoding: .utf8)

            try expect(guide.contains("NotchFlow-1.0.0.dmg"), "release guide must mention first DMG")
            try expect(guide.contains("swift run NotchFlowTestRunner"), "release guide must require test runner")
            try expect(guide.contains("script/package_dmg.sh"), "release guide must point to package script")
        }

        run("build script does not force a new app instance", failures: &failures) {
            let script = try String(contentsOfFile: "script/build_and_run.sh", encoding: .utf8)

            try expect(!script.contains("open -n"), "script must not use open -n")
        }

        run("build script signs the generated app bundle", failures: &failures) {
            let script = try String(contentsOfFile: "script/build_and_run.sh", encoding: .utf8)

            try expect(
                script.contains("codesign --force --deep --sign - \"$APP_BUNDLE\""),
                "build script must ad-hoc sign the complete app bundle"
            )
            try expect(
                script.contains("codesign --verify --deep --strict \"$APP_BUNDLE\""),
                "build script must verify the generated app bundle signature"
            )
        }

        run("build script refreshes LaunchServices URL registration", failures: &failures) {
            let script = try String(contentsOfFile: "script/build_and_run.sh", encoding: .utf8)

            try expect(
                script.contains("BUNDLE_ID=\"com.dasheng.NotchFlow.v2\""),
                "development app must use the repaired v2 menu-bar identity"
            )
            try expect(script.contains("lsregister"), "script must refresh LaunchServices after generating Info.plist")
            try expect(script.contains("-f \"$APP_BUNDLE\""), "script must force-register the generated app bundle")
            try expect(
                script.contains("-u \"$APP_BUNDLE\""),
                "build script must unregister the previous identity before replacing the app"
            )
        }

        run("build script unregisters legacy dist app bundle", failures: &failures) {
            let script = try String(contentsOfFile: "script/build_and_run.sh", encoding: .utf8)

            try expect(script.contains("unregister_legacy_apps"), "script must remove stale URL Scheme registrations")
            try expect(script.contains("-u \"$legacy_bundle\""), "script must unregister legacy bundles from LaunchServices")
            try expect(script.contains("rm -rf \"$legacy_bundle\""), "script must delete the stale generated app bundle")
        }

        run("app does not mutate global NOTCHFLOW launchctl environment", failures: &failures) {
            let appDelegate = try String(contentsOfFile: "NotchFlow/AppDelegate.swift", encoding: .utf8)
            let environmentController = try? String(contentsOfFile: "NotchFlow/EnvironmentController.swift", encoding: .utf8)

            try expect(!appDelegate.contains("EnvironmentController"), "app must not enable NotchFlow by launchctl side effect")
            try expect(!(environmentController ?? "").contains("launchctl"), "app must not call launchctl setenv/unsetenv")
            try expect(!(environmentController ?? "").contains("NOTCHFLOW_ENABLED"), "app must not own the workflow opt-in variable")
        }

        run("app keeps its menu item inserted and reopens the automation window", failures: &failures) {
            let appDelegate = try String(contentsOfFile: "NotchFlow/AppDelegate.swift", encoding: .utf8)
            let statusItemController = try String(
                contentsOfFile: "NotchFlow/StatusItemController.swift",
                encoding: .utf8
            )

            try expect(
                appDelegate.contains("statusItemController.install()"),
                "app must install its status item during launch"
            )
            try expect(
                statusItemController.contains("let autosaveName = \"NotchFlowMainStatusItem\""),
                "status item must use a stable identity instead of the conflicting Item-0 record"
            )
            try expect(
                statusItemController.contains("NSStatusItem Preferred Position"),
                "status item must seed a visible menu-bar position on macOS 26"
            )
            try expect(
                statusItemController.contains("item.menu = menu")
                    && statusItemController.contains("func menuNeedsUpdate"),
                "status item must use a native menu instead of a glass-styled SwiftUI popover"
            )
            try expect(
                appDelegate.contains("applicationOpenUntitledFile"),
                "initial Finder launch must open the automation window"
            )
            try expect(
                appDelegate.contains("applicationShouldHandleReopen"),
                "double-clicking a running app must reopen the automation window"
            )
            try expect(
                appDelegate.contains("services.automationWindowController.show()"),
                "Finder launch and reopen events must show the existing automation window"
            )
        }

        run("parses launch agent plist core fields", failures: &failures) {
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
              <key>Label</key>
              <string>com.dasheng.cat-hourly-sales</string>
              <key>ProgramArguments</key>
              <array>
                <string>/bin/bash</string>
                <string>/Users/dasheng/.hermes/scripts/cat_hourly_sales_wrapper.sh</string>
              </array>
              <key>StartCalendarInterval</key>
              <array>
                <dict>
                  <key>Hour</key>
                  <integer>8</integer>
                  <key>Minute</key>
                  <integer>0</integer>
                </dict>
                <dict>
                  <key>Hour</key>
                  <integer>9</integer>
                  <key>Minute</key>
                  <integer>30</integer>
                </dict>
              </array>
            </dict>
            </plist>
            """
            let definition = try LaunchAgentPlistParser.parse(data: Data(plist.utf8))

            try expectEqual(definition.label, "com.dasheng.cat-hourly-sales")
            try expectEqual(definition.programArguments, [
                "/bin/bash",
                "/Users/dasheng/.hermes/scripts/cat_hourly_sales_wrapper.sh"
            ])
            try expectEqual(definition.runAtLoad, false)
            try expectEqual(definition.startInterval, nil)
            try expectEqual(definition.startCalendarInterval, ["08:00", "09:30"])
            try expectEqual(definition.command, "/bin/bash /Users/dasheng/.hermes/scripts/cat_hourly_sales_wrapper.sh")
        }

        run("parses launch daemon plist with program and run at load", failures: &failures) {
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
              <key>Label</key>
              <string>com.example.daemon</string>
              <key>Program</key>
              <string>/usr/local/bin/exampled</string>
              <key>RunAtLoad</key>
              <true/>
              <key>StartInterval</key>
              <integer>3600</integer>
            </dict>
            </plist>
            """
            let definition = try LaunchAgentPlistParser.parse(data: Data(plist.utf8))

            try expectEqual(definition.label, "com.example.daemon")
            try expectEqual(definition.program, "/usr/local/bin/exampled")
            try expectEqual(definition.runAtLoad, true)
            try expectEqual(definition.startInterval, 3600)
            try expectEqual(definition.command, "/usr/local/bin/exampled")
            try expect(definition.startCalendarInterval.isEmpty, "expected no calendar entries")
        }

        run("parses hermes cron jobs json", failures: &failures) {
            let json = """
            {
              "jobs": [
                {
                  "id": "f17b1ee2382f",
                  "name": "猫超商品列表月更",
                  "script": "maochao_product_list_monthly.py",
                  "schedule": {"kind": "cron", "expr": "30 9 1 * *", "display": "30 9 1 * *"},
                  "schedule_display": "30 9 1 * *",
                  "enabled": true,
                  "paused_at": null,
                  "state": "scheduled",
                  "last_status": "ok"
                },
                {
                  "id": "abc123",
                  "name": "暂停的任务",
                  "prompt": "总结今日销售",
                  "schedule_display": "0 18 * * *",
                  "enabled": false,
                  "paused_at": "2026-06-01T00:00:00+08:00",
                  "state": "paused"
                }
              ]
            }
            """
            let jobs = try HermesCronParser.parseJSON(Data(json.utf8))

            try expectEqual(jobs.count, 2)
            try expectEqual(jobs[0].id, "f17b1ee2382f")
            try expectEqual(jobs[0].name, "猫超商品列表月更")
            try expectEqual(jobs[0].schedule, "30 9 1 * *")
            try expectEqual(jobs[0].command, "maochao_product_list_monthly.py")
            try expectEqual(jobs[0].status, .scheduled)
            try expectEqual(jobs[1].status, .paused)
            try expectEqual(jobs[1].command, "总结今日销售")
        }

        run("parses hermes cron list text output", failures: &failures) {
            let text = """
                f17b1ee2382f [active]
                  Name:      猫超商品列表月更
                  Schedule:  30 9 1 * *
                  Script:    maochao_product_list_monthly.py

                abc123 [paused]
                  Name:      暂停的任务
                  Schedule:  0 18 * * *
                  Script:    summary.py
            """
            let jobs = HermesCronParser.parseText(text)

            try expectEqual(jobs.count, 2)
            try expectEqual(jobs[0].id, "f17b1ee2382f")
            try expectEqual(jobs[0].name, "猫超商品列表月更")
            try expectEqual(jobs[0].schedule, "30 9 1 * *")
            try expectEqual(jobs[0].command, "maochao_product_list_monthly.py")
            try expectEqual(jobs[0].status, .scheduled)
            try expectEqual(jobs[1].status, .paused)
        }

        run("automation probe turns a query failure into an error result", failures: &failures) {
            struct Boom: Error {}
            let result = AutomationProbe.capture(source: "launchctl list") {
                throw Boom()
            }

            try expect(result.items.isEmpty, "failed probe must not surface items")
            try expect(result.errorMessage != nil, "failed probe must record an error message")
        }

        run("classifies a weekly launch agent and formats its schedule", failures: &failures) {
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
              <key>Label</key>
              <string>com.dasheng.mac-monthly-cleanup</string>
              <key>RunAtLoad</key>
              <false/>
              <key>StartCalendarInterval</key>
              <dict>
                <key>Weekday</key>
                <integer>1</integer>
                <key>Hour</key>
                <integer>10</integer>
                <key>Minute</key>
                <integer>0</integer>
              </dict>
            </dict>
            </plist>
            """
            let definition = try LaunchAgentPlistParser.parse(data: Data(plist.utf8))

            try expectEqual(definition.group, .weeklyMonthly)
            try expectEqual(definition.scheduleDescription, "每周一 10:00")
        }

        run("classifies a monthly launch agent and formats its schedule", failures: &failures) {
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
              <key>Label</key>
              <string>com.dasheng.cat-monthly-bill</string>
              <key>StartCalendarInterval</key>
              <dict>
                <key>Day</key>
                <integer>1</integer>
                <key>Hour</key>
                <integer>15</integer>
                <key>Minute</key>
                <integer>30</integer>
              </dict>
            </dict>
            </plist>
            """
            let definition = try LaunchAgentPlistParser.parse(data: Data(plist.utf8))

            try expectEqual(definition.group, .weeklyMonthly)
            try expectEqual(definition.scheduleDescription, "每月1号 15:30")
        }

        run("classifies a daily launch agent and summarizes many times", failures: &failures) {
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
              <key>Label</key>
              <string>com.dasheng.cat-hourly-sales</string>
              <key>StartCalendarInterval</key>
              <array>
                <dict><key>Hour</key><integer>8</integer><key>Minute</key><integer>0</integer></dict>
                <dict><key>Hour</key><integer>9</integer><key>Minute</key><integer>0</integer></dict>
                <dict><key>Hour</key><integer>10</integer><key>Minute</key><integer>0</integer></dict>
                <dict><key>Hour</key><integer>11</integer><key>Minute</key><integer>0</integer></dict>
              </array>
            </dict>
            </plist>
            """
            let definition = try LaunchAgentPlistParser.parse(data: Data(plist.utf8))

            try expectEqual(definition.group, .daily)
            try expectEqual(definition.scheduleDescription, "08:00–11:00（共 4 次）")
        }

        run("classifies a keep-alive launch agent as infrastructure", failures: &failures) {
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
              <key>Label</key>
              <string>ai.hermes.gateway</string>
              <key>KeepAlive</key>
              <true/>
              <key>RunAtLoad</key>
              <true/>
            </dict>
            </plist>
            """
            let definition = try LaunchAgentPlistParser.parse(data: Data(plist.utf8))

            try expectEqual(definition.keepAlive, true)
            try expectEqual(definition.group, .infrastructure)
            try expectEqual(definition.scheduleDescription, "开机自启 + 崩溃重启")
        }

        run("formats a monthly cron expression into a friendly schedule", failures: &failures) {
            try expectEqual(HermesCronParser.friendlySchedule(cron: "0 9 1 * *"), "1号 09:00")
            try expectEqual(HermesCronParser.friendlySchedule(cron: "30 15 1 * *"), "1号 15:30")
            // Unsupported patterns fall back to the raw expression untouched.
            try expectEqual(HermesCronParser.friendlySchedule(cron: "*/5 * * * *"), "*/5 * * * *")
        }

        run("captures the no_agent flag from hermes cron json", failures: &failures) {
            let json = """
            {"jobs": [{"id": "x", "name": "月更", "script": "a.py", "no_agent": true, "schedule_display": "0 9 1 * *", "enabled": true}]}
            """
            let jobs = try HermesCronParser.parseJSON(Data(json.utf8))

            try expectEqual(jobs.count, 1)
            try expectEqual(jobs[0].noAgent, true)
        }

        run("parses workflow frontmatter into a catalog definition", failures: &failures) {
            let md = """
            ---
            type: workflow
            status: active
            updated: 2026-06-18
            workflow_id: revenue_query
            cn_name: "营业额查询"
            platform: jst
            hermes_auto: true
            run_cmd: "python3 run.py workflow revenue_query"
            triggers: ["营业额查询", "今日营业额"]
            ---

            # 营业额查询
            """
            let definition = WorkflowCatalogParser.parseFrontmatter(md)

            try expect(definition != nil, "expected a parsed workflow definition")
            try expectEqual(definition?.workflowID, "revenue_query")
            try expectEqual(definition?.name, "营业额查询")
            try expectEqual(definition?.platform, "jst")
            try expectEqual(definition?.hermesAuto, true)
            try expectEqual(definition?.runCommand, "python3 run.py workflow revenue_query")
            try expectEqual(WorkflowCatalogParser.platformLabel("local/jst"), "本地/聚水潭")
            try expectEqual(WorkflowCatalogParser.platformLabel("jd/pdd"), "京东/拼多多")
            try expectEqual(WorkflowCatalogParser.automationStatus(for: "active"), .available)
        }

        run("skips non-workflow knowledge base documents", failures: &failures) {
            let md = """
            ---
            type: overview
            status: active
            ---
            # 系统能力地图
            """
            try expect(WorkflowCatalogParser.parseFrontmatter(md) == nil, "overview docs must be skipped")
        }

        run("falls back to filename id when frontmatter omits workflow_id", failures: &failures) {
            let md = """
            ---
            type: workflow
            cn_name: "买家秀自动化"
            platform: local
            ---
            """
            let definition = WorkflowCatalogParser.parseFrontmatter(md, fallbackID: "buyer_show")

            try expectEqual(definition?.workflowID, "buyer_show")
            try expectEqual(definition?.hermesAuto, false)
        }

        run("automation probe passes items through on success", failures: &failures) {
            let item = AutomationItem(
                id: "launchd:com.example.daemon",
                category: .launchd,
                name: "com.example.daemon",
                status: .loaded,
                source: "/Library/LaunchDaemons",
                detail: "/usr/local/bin/exampled",
                schedule: nil,
                readAt: date(0)
            )
            let result = AutomationProbe.capture(source: "/Library/LaunchDaemons") {
                [item]
            }

            try expectEqual(result.items, [item])
            try expect(result.errorMessage == nil, "successful probe must not record an error")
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
