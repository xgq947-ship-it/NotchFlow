import Foundation
import NotchFlowCore

@MainActor
final class SubscriptionStore: ObservableObject {
    @Published private(set) var records: [SubscriptionRecord] = []
    @Published private(set) var databaseError: String?

    private let databaseURL: URL
    private var database: SubscriptionDatabase?

    init(databaseURL: URL) {
        self.databaseURL = databaseURL
        reload()
    }

    func reload() {
        if database == nil {
            do {
                database = try SubscriptionDatabase(url: databaseURL)
            } catch {
                databaseError = Self.describe(error)
                return
            }
        }
        guard let database else {
            return
        }
        do {
            records = try database.fetchAll()
            databaseError = nil
        } catch {
            databaseError = Self.describe(error)
        }
    }

    func save(_ values: SubscriptionFormValues, editing existing: SubscriptionRecord?) -> String? {
        guard let database else {
            return databaseError ?? "订阅数据库不可用"
        }

        let now = Date()
        let record = SubscriptionRecord(
            id: existing?.id ?? UUID(),
            name: values.name.trimmingCharacters(in: .whitespacesAndNewlines),
            account: normalized(values.account),
            plan: normalized(values.plan),
            price: values.price,
            currency: normalized(values.currency)?.uppercased(),
            startDate: values.startDate.map { SubscriptionDate(date: $0) },
            expiryDate: SubscriptionDate(date: values.expiryDate),
            cycle: values.cycle,
            customCycle: normalized(values.customCycle),
            isAutoRenew: values.isAutoRenew,
            notes: normalized(values.notes),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now
        )

        do {
            try database.save(record)
            records = try database.fetchAll()
            databaseError = nil
            return nil
        } catch {
            let message = Self.describe(error)
            databaseError = message
            return message
        }
    }

    func delete(_ record: SubscriptionRecord) {
        guard let database else {
            return
        }
        do {
            try database.delete(id: record.id)
            records = try database.fetchAll()
            databaseError = nil
        } catch {
            databaseError = Self.describe(error)
        }
    }

    private func normalized(_ value: String?) -> String? {
        guard let value else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? String(describing: error)
    }
}
