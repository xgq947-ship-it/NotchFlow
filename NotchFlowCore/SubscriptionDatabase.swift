import Foundation
import SQLite3

private let subscriptionSQLiteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public struct SubscriptionDatabaseError: LocalizedError, Equatable, Sendable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var errorDescription: String? { message }
}

/// Small SQLite repository dedicated to subscription records. The schema is
/// versioned through `PRAGMA user_version` so later reminder/export fields can
/// be added without replacing the user's local database.
public final class SubscriptionDatabase {
    private static let schemaVersion = 1

    private var connection: OpaquePointer?

    public init(url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        var openedConnection: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        let openResult = sqlite3_open_v2(url.path, &openedConnection, flags, nil)
        guard openResult == SQLITE_OK, let openedConnection else {
            let detail = openedConnection.map { String(cString: sqlite3_errmsg($0)) } ?? "未知错误"
            if let openedConnection {
                sqlite3_close_v2(openedConnection)
            }
            throw SubscriptionDatabaseError("无法打开订阅数据库：\(detail)")
        }

        connection = openedConnection
        sqlite3_busy_timeout(openedConnection, 3_000)

        do {
            try execute("PRAGMA foreign_keys = ON")
            try execute("PRAGMA journal_mode = WAL")
            try execute("PRAGMA synchronous = NORMAL")
            try migrateIfNeeded()
        } catch {
            sqlite3_close_v2(openedConnection)
            connection = nil
            throw error
        }
    }

    deinit {
        if let connection {
            sqlite3_close_v2(connection)
        }
    }

    public func fetchAll() throws -> [SubscriptionRecord] {
        let sql = """
        SELECT
            id, name, account, plan, price, currency, start_date,
            expiry_date, cycle, custom_cycle, auto_renew, notes,
            created_at, updated_at
        FROM subscriptions
        ORDER BY expiry_date ASC, name COLLATE NOCASE ASC
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        var records: [SubscriptionRecord] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE {
                break
            }
            guard result == SQLITE_ROW else {
                throw databaseError(prefix: "读取订阅记录失败")
            }
            records.append(try decodeRecord(from: statement))
        }
        return records
    }

    public func save(_ record: SubscriptionRecord) throws {
        let trimmedName = record.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw SubscriptionDatabaseError("软件名称不能为空")
        }

        let sql = """
        INSERT INTO subscriptions (
            id, name, account, plan, price, currency, start_date,
            expiry_date, cycle, custom_cycle, auto_renew, notes,
            created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            account = excluded.account,
            plan = excluded.plan,
            price = excluded.price,
            currency = excluded.currency,
            start_date = excluded.start_date,
            expiry_date = excluded.expiry_date,
            cycle = excluded.cycle,
            custom_cycle = excluded.custom_cycle,
            auto_renew = excluded.auto_renew,
            notes = excluded.notes,
            updated_at = excluded.updated_at
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(record.id.uuidString, at: 1, to: statement)
        try bind(trimmedName, at: 2, to: statement)
        try bind(normalized(record.account), at: 3, to: statement)
        try bind(normalized(record.plan), at: 4, to: statement)
        try bind(record.price.map(decimalString), at: 5, to: statement)
        try bind(normalized(record.currency)?.uppercased(), at: 6, to: statement)
        try bind(record.startDate?.iso8601, at: 7, to: statement)
        try bind(record.expiryDate.iso8601, at: 8, to: statement)
        try bind(record.cycle.rawValue, at: 9, to: statement)
        try bind(normalized(record.customCycle), at: 10, to: statement)
        try bind(Int32(record.isAutoRenew ? 1 : 0), at: 11, to: statement)
        try bind(normalized(record.notes), at: 12, to: statement)
        try bind(record.createdAt.timeIntervalSince1970, at: 13, to: statement)
        try bind(record.updatedAt.timeIntervalSince1970, at: 14, to: statement)

        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw databaseError(prefix: "保存订阅记录失败")
        }
    }

    public func delete(id: UUID) throws {
        let statement = try prepare("DELETE FROM subscriptions WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        try bind(id.uuidString, at: 1, to: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw databaseError(prefix: "删除订阅记录失败")
        }
    }

    private func migrateIfNeeded() throws {
        let currentVersion = try queryInteger("PRAGMA user_version")
        guard currentVersion <= Self.schemaVersion else {
            throw SubscriptionDatabaseError(
                "订阅数据库版本 \(currentVersion) 高于当前 App 支持的版本 \(Self.schemaVersion)"
            )
        }
        guard currentVersion < Self.schemaVersion else {
            return
        }

        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            if currentVersion == 0 {
                try execute(
                    """
                    CREATE TABLE subscriptions (
                        id TEXT PRIMARY KEY NOT NULL,
                        name TEXT NOT NULL CHECK(length(trim(name)) > 0),
                        account TEXT,
                        plan TEXT,
                        price TEXT,
                        currency TEXT,
                        start_date TEXT,
                        expiry_date TEXT NOT NULL,
                        cycle TEXT NOT NULL,
                        custom_cycle TEXT,
                        auto_renew INTEGER NOT NULL DEFAULT 0 CHECK(auto_renew IN (0, 1)),
                        notes TEXT,
                        created_at REAL NOT NULL,
                        updated_at REAL NOT NULL
                    )
                    """
                )
                try execute("CREATE INDEX subscriptions_expiry_date_idx ON subscriptions(expiry_date)")
                try execute("CREATE INDEX subscriptions_created_at_idx ON subscriptions(created_at)")
            }
            try execute("PRAGMA user_version = \(Self.schemaVersion)")
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func decodeRecord(from statement: OpaquePointer) throws -> SubscriptionRecord {
        guard
            let idText = text(at: 0, from: statement),
            let id = UUID(uuidString: idText),
            let name = text(at: 1, from: statement),
            let expiryText = text(at: 7, from: statement),
            let expiryDate = SubscriptionDate(iso8601: expiryText),
            let cycleText = text(at: 8, from: statement),
            let cycle = SubscriptionCycle(rawValue: cycleText)
        else {
            throw SubscriptionDatabaseError("订阅数据库中存在无法识别的记录")
        }

        let price: Decimal?
        if let priceText = text(at: 4, from: statement) {
            guard let parsed = Decimal(string: priceText, locale: Locale(identifier: "en_US_POSIX")) else {
                throw SubscriptionDatabaseError("“\(name)”的价格格式无效")
            }
            price = parsed
        } else {
            price = nil
        }

        let startDate: SubscriptionDate?
        if let startText = text(at: 6, from: statement) {
            guard let parsed = SubscriptionDate(iso8601: startText) else {
                throw SubscriptionDatabaseError("“\(name)”的开始日期格式无效")
            }
            startDate = parsed
        } else {
            startDate = nil
        }

        return SubscriptionRecord(
            id: id,
            name: name,
            account: text(at: 2, from: statement),
            plan: text(at: 3, from: statement),
            price: price,
            currency: text(at: 5, from: statement),
            startDate: startDate,
            expiryDate: expiryDate,
            cycle: cycle,
            customCycle: text(at: 9, from: statement),
            isAutoRenew: sqlite3_column_int(statement, 10) != 0,
            notes: text(at: 11, from: statement),
            createdAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 12)),
            updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 13))
        )
    }

    private func execute(_ sql: String) throws {
        guard let connection else {
            throw SubscriptionDatabaseError("订阅数据库连接已关闭")
        }
        var errorPointer: UnsafeMutablePointer<CChar>?
        let result = sqlite3_exec(connection, sql, nil, nil, &errorPointer)
        guard result == SQLITE_OK else {
            let detail = errorPointer.map { String(cString: $0) }
                ?? String(cString: sqlite3_errmsg(connection))
            sqlite3_free(errorPointer)
            throw SubscriptionDatabaseError("订阅数据库操作失败：\(detail)")
        }
    }

    private func queryInteger(_ sql: String) throws -> Int {
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw databaseError(prefix: "读取订阅数据库版本失败")
        }
        return Int(sqlite3_column_int(statement, 0))
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        guard let connection else {
            throw SubscriptionDatabaseError("订阅数据库连接已关闭")
        }
        var statement: OpaquePointer?
        let result = sqlite3_prepare_v2(connection, sql, -1, &statement, nil)
        guard result == SQLITE_OK, let statement else {
            throw databaseError(prefix: "准备订阅数据库操作失败")
        }
        return statement
    }

    private func bind(_ value: String?, at index: Int32, to statement: OpaquePointer) throws {
        let result: Int32
        if let value {
            result = sqlite3_bind_text(statement, index, value, -1, subscriptionSQLiteTransient)
        } else {
            result = sqlite3_bind_null(statement, index)
        }
        guard result == SQLITE_OK else {
            throw databaseError(prefix: "写入订阅文本字段失败")
        }
    }

    private func bind(_ value: Int32, at index: Int32, to statement: OpaquePointer) throws {
        guard sqlite3_bind_int(statement, index, value) == SQLITE_OK else {
            throw databaseError(prefix: "写入订阅数字字段失败")
        }
    }

    private func bind(_ value: Double, at index: Int32, to statement: OpaquePointer) throws {
        guard sqlite3_bind_double(statement, index, value) == SQLITE_OK else {
            throw databaseError(prefix: "写入订阅时间字段失败")
        }
    }

    private func text(at index: Int32, from statement: OpaquePointer) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else {
            return nil
        }
        guard let bytes = sqlite3_column_text(statement, index) else {
            return ""
        }
        let count = Int(sqlite3_column_bytes(statement, index))
        let buffer = UnsafeBufferPointer(start: bytes, count: count)
        return String(decoding: buffer, as: UTF8.self)
    }

    private func normalized(_ value: String?) -> String? {
        guard let value else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func decimalString(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).stringValue
    }

    private func databaseError(prefix: String) -> SubscriptionDatabaseError {
        let detail = connection.map { String(cString: sqlite3_errmsg($0)) } ?? "连接已关闭"
        return SubscriptionDatabaseError("\(prefix)：\(detail)")
    }
}
