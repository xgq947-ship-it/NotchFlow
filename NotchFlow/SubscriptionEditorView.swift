import NotchFlowCore
import SwiftUI

struct SubscriptionFormValues {
    var name: String
    var account: String
    var plan: String
    var price: Decimal?
    var currency: String
    var startDate: Date?
    var expiryDate: Date
    var cycle: SubscriptionCycle
    var customCycle: String
    var isAutoRenew: Bool
    var notes: String
}

struct SubscriptionEditorView: View {
    @Environment(\.dismiss) private var dismiss

    private let isEditing: Bool
    private let onSave: (SubscriptionFormValues) -> String?

    @State private var name: String
    @State private var account: String
    @State private var plan: String
    @State private var priceText: String
    @State private var currency: String
    @State private var hasStartDate: Bool
    @State private var startDate: Date
    @State private var expiryDate: Date
    @State private var cycle: SubscriptionCycle
    @State private var customCycle: String
    @State private var isAutoRenew: Bool
    @State private var notes: String
    @State private var formError: String?

    init(
        record: SubscriptionRecord?,
        onSave: @escaping (SubscriptionFormValues) -> String?
    ) {
        self.isEditing = record != nil
        self.onSave = onSave

        _name = State(initialValue: record?.name ?? "")
        _account = State(initialValue: record?.account ?? "")
        _plan = State(initialValue: record?.plan ?? "")
        _priceText = State(initialValue: record?.price.map { NSDecimalNumber(decimal: $0).stringValue } ?? "")
        _currency = State(initialValue: record?.currency ?? "CNY")
        _hasStartDate = State(initialValue: record?.startDate != nil)
        _startDate = State(initialValue: record?.startDate?.date() ?? Date())
        _expiryDate = State(initialValue: record?.expiryDate.date() ?? Date())
        _cycle = State(initialValue: record?.cycle ?? .monthly)
        _customCycle = State(initialValue: record?.customCycle ?? "")
        _isAutoRenew = State(initialValue: record?.isAutoRenew ?? false)
        _notes = State(initialValue: record?.notes ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(isEditing ? "编辑订阅" : "新增订阅")
                        .font(.title2.weight(.semibold))
                    Text("仅软件名称和到期日期为必填项")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 12)

            Form {
                Section("基本信息") {
                    TextField("软件名称 *", text: $name)
                    TextField("账号 / 邮箱", text: $account)
                    TextField("订阅套餐", text: $plan)
                }

                Section("费用与周期") {
                    HStack(spacing: 10) {
                        TextField("订阅价格", text: $priceText)
                        TextField("币种", text: $currency)
                            .frame(width: 90)
                    }
                    Picker("订阅周期", selection: $cycle) {
                        ForEach(SubscriptionCycle.allCases, id: \.self) { cycle in
                            Text(cycle.label).tag(cycle)
                        }
                    }
                    if cycle == .custom {
                        TextField("周期说明，例如 3 个月", text: $customCycle)
                    }
                }

                Section("日期") {
                    Toggle("填写开始日期", isOn: $hasStartDate)
                    if hasStartDate {
                        DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                    }
                    DatePicker("到期日期 *", selection: $expiryDate, displayedComponents: .date)
                }

                Section("其他") {
                    Toggle("自动续费", isOn: $isAutoRenew)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("备注")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextEditor(text: $notes)
                            .font(.body)
                            .frame(minHeight: 72)
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack(spacing: 10) {
                if let formError {
                    Label(formError, systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                } else {
                    Spacer()
                }

                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(isEditing ? "保存" : "新增") {
                    submit()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 520, height: 620)
    }

    private func submit() {
        formError = nil
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            formError = "请填写软件名称"
            return
        }

        let price: Decimal?
        let trimmedPrice = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedPrice.isEmpty {
            price = nil
        } else {
            guard
                let parsed = Decimal(string: trimmedPrice, locale: Locale(identifier: "en_US_POSIX")),
                parsed >= 0
            else {
                formError = "价格格式不正确"
                return
            }
            price = parsed
        }

        let values = SubscriptionFormValues(
            name: trimmedName,
            account: account,
            plan: plan,
            price: price,
            currency: currency,
            startDate: hasStartDate ? startDate : nil,
            expiryDate: expiryDate,
            cycle: cycle,
            customCycle: customCycle,
            isAutoRenew: isAutoRenew,
            notes: notes
        )

        if let error = onSave(values) {
            formError = error
        } else {
            dismiss()
        }
    }
}
