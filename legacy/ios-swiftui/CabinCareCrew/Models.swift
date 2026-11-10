import SwiftUI

enum RequestStatus: String, Codable, CaseIterable {
    case pending
    case inProgress = "in_progress"
    case done

    var label: String {
        switch self {
        case .pending: "접수됨"
        case .inProgress: "처리 중"
        case .done: "완료"
        }
    }

    var tint: Color {
        switch self {
        case .pending: .orange
        case .inProgress: .blue
        case .done: .green
        }
    }
}

struct CabinRequest: Codable, Identifiable, Equatable {
    let id: String
    let createdAt: Date
    var updatedAt: Date
    let flight: String
    let seat: String
    let category: String
    let categoryLabel: String
    let item: String
    let meal: String?
    let quantity: Int
    let note: String?
    var status: RequestStatus
    var handledBy: String?

    var emoji: String {
        switch category {
        case "drink": "☕"
        case "comfort": "🛏️"
        case "meal": "🍽️"
        case "duty": "🛍️"
        default: "💬"
        }
    }

    var title: String {
        "\(categoryLabel) · \(item)" + (quantity > 1 ? " ×\(quantity)" : "")
    }

    /// 접수 후 10분이 지났는데 아직 끝나지 않은 요청
    func isLate(now: Date = .now) -> Bool {
        status != .done && now.timeIntervalSince(createdAt) >= 600
    }
}

// MARK: - JSON

enum JSON {
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let date = parseDate(s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "날짜 형식 오류: \(s)"))
        }
        return d
    }()

    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let plain = ISO8601DateFormatter()

    /// Postgres 의 "2026-11-10T11:49:59.590173+00:00" (마이크로초) 형식을 처리합니다.
    static func parseDate(_ raw: String) -> Date? {
        var s = raw
        if let dot = s.firstIndex(of: ".") {
            let digitsEnd = s[s.index(after: dot)...].firstIndex(where: { !$0.isNumber }) ?? s.endIndex
            let digits = s[s.index(after: dot)..<digitsEnd]
            if digits.count > 3 {
                s.replaceSubrange(s.index(after: dot)..<digitsEnd, with: digits.prefix(3))
            }
        }
        return fractional.date(from: s) ?? plain.date(from: s)
    }
}
