import Foundation

/// inbox 文件的 JSON 编解码契约。workflow 侧（Python）按同样字段写文件，App 侧解码消费。
///
/// 字段与 `WorkflowEvent` 一致：`workflowId / taskName / message / progress(可选) / status / updatedAt`。
/// `updatedAt` 用 ISO8601；解码同时兼容带/不带小数秒，避免两侧时间格式细微差异导致丢事件。
public enum WorkflowEventCodec {
    public static func encode(_ event: WorkflowEvent) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(event)
    }

    public static func decode(_ data: Data) throws -> WorkflowEvent {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { innerDecoder in
            let container = try innerDecoder.singleValueContainer()
            let raw = try container.decode(String.self)
            guard let date = parseDate(raw) else {
                throw DecodingError.dataCorrupted(
                    DecodingError.Context(
                        codingPath: innerDecoder.codingPath,
                        debugDescription: "无法解析时间字符串：\(raw)"
                    )
                )
            }
            return date
        }
        return try decoder.decode(WorkflowEvent.self, from: data)
    }

    static func parseDate(_ raw: String) -> Date? {
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: raw) {
            return date
        }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: raw)
    }
}
