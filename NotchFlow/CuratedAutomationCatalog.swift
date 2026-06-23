import Foundation

/// Human-curated display name + description for known automation labels.
/// These notes do not exist in any plist/json on disk, so they are maintained
/// here and overlaid onto the live-parsed data. Unknown labels fall back to a
/// derived name and an empty description.
enum CuratedAutomationCatalog {
    struct Entry {
        var displayName: String?
        var summary: String
    }

    /// Keyed by launchd Label.
    static let launchd: [String: Entry] = [
        // 基础设施
        "ai.hermes.gateway": Entry(displayName: "ai.hermes.gateway", summary: "Hermes Gateway 守护进程"),
        "com.dasheng.snipaste.autostart": Entry(displayName: "snipaste.autostart", summary: "Snipaste 截图工具"),
        "com.dasheng.snipaste-middle-click": Entry(displayName: "snipaste-middle-click", summary: "Snipaste 中键辅助"),
        "io.github.clash-verge-rev.clash-verge-rev": Entry(displayName: "clash-verge-rev", summary: "代理客户端"),

        // 每日定时
        "com.dasheng.cat-hourly-sales": Entry(displayName: "cat-hourly-sales", summary: "猫超实时销售（每小时一次）"),
        "com.dasheng.daily-profit-feishu": Entry(displayName: "daily-profit-feishu", summary: "每日利润播报 → 飞书"),
        "com.dasheng.cat-marketing-risk-warning": Entry(displayName: "cat-marketing-risk-warning", summary: "猫超营销风险预警"),
        "com.dasheng.cat-xp-workorder": Entry(displayName: "cat-xp-workorder", summary: "猫超 XP 工单监控"),
        "com.dasheng.jst-pickup-watch": Entry(displayName: "jst-pickup-watch", summary: "聚水潭揽收监控"),
        "com.dasheng.jst-pickup-watch-1730": Entry(displayName: "jst-pickup-watch-1730", summary: "聚水潭揽收监控（第二次）"),
        "ai.hermes.massage-chair": Entry(displayName: "massage-chair", summary: "按摩椅订单自动备注（每日 8 点 / 17 点）"),

        // 每周 / 每月
        "com.dasheng.mac-monthly-cleanup": Entry(displayName: "mac-monthly-cleanup", summary: "Mac 月度清理"),
        "com.dasheng.cat-fulfillment-watch": Entry(displayName: "cat-fulfillment-watch", summary: "猫超履约监控"),
        "com.dasheng.monthly-profit-feishu": Entry(displayName: "monthly-profit-feishu", summary: "月度利润播报"),
        "com.dasheng.tmcs-fund-table": Entry(displayName: "tmcs-fund-table", summary: "猫超资金表生成"),
        "com.dasheng.cat-monthly-bill": Entry(displayName: "cat-monthly-bill", summary: "猫超月账单整理")
    ]

    /// Friendly display name for a launchd label, falling back to stripping the
    /// common reverse-DNS prefix.
    static func displayName(forLabel label: String) -> String {
        if let entry = launchd[label], let name = entry.displayName {
            return name
        }
        if label.hasPrefix("com.dasheng.") {
            return String(label.dropFirst("com.dasheng.".count))
        }
        return label
    }

    static func summary(forLabel label: String) -> String? {
        launchd[label]?.summary
    }
}
