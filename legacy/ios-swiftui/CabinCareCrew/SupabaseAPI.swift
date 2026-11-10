import Foundation

/// Supabase REST(PostgREST) 호출. 외부 라이브러리 없이 URLSession 만 사용합니다.
enum SupabaseAPI {
    struct APIError: LocalizedError {
        let status: Int
        let body: String
        var errorDescription: String? { "서버 오류 (\(status))" }
    }

    private static func request(_ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil) -> URLRequest {
        var comps = URLComponents(url: Config.supabaseURL.appendingPathComponent("rest/v1/\(path)"), resolvingAgainstBaseURL: false)!
        comps.queryItems = query.isEmpty ? nil : query
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.timeoutInterval = 15
        req.setValue(Config.apiKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("return=representation", forHTTPHeaderField: "Prefer")
        }
        return req
    }

    private static func send(_ req: URLRequest) async throws -> Data {
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw APIError(status: code, body: String(data: data, encoding: .utf8) ?? "")
        }
        return data
    }

    /// 해당 편명의 요청 목록 (최근 200개)
    static func list(flight: String) async throws -> [CabinRequest] {
        let req = request("requests", query: [
            .init(name: "select", value: "*"),
            .init(name: "flight", value: "eq.\(flight)"),
            .init(name: "order", value: "created_at.desc"),
            .init(name: "limit", value: "200"),
        ])
        return try JSON.decoder.decode([CabinRequest].self, from: try await send(req))
    }

    /// 상태 변경. handledBy 가 nil 이면 담당자를 비웁니다.
    static func update(id: String, status: RequestStatus, handledBy: String?) async throws -> CabinRequest? {
        let body: [String: Any] = ["status": status.rawValue, "handled_by": handledBy ?? NSNull()]
        let req = request("requests", query: [.init(name: "id", value: "eq.\(id)")],
                          method: "PATCH", body: try JSONSerialization.data(withJSONObject: body))
        return try JSON.decoder.decode([CabinRequest].self, from: try await send(req)).first
    }
}
