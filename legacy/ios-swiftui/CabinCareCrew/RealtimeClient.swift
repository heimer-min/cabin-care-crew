import Foundation

/// Supabase Realtime(Phoenix 채널) 최소 구현.
/// requests 테이블에서 해당 편명의 INSERT / UPDATE 를 실시간으로 받습니다.
/// 연결이 끊기면 3초 뒤 자동 재연결합니다.
@MainActor
final class RealtimeClient {
    enum Event {
        case insert(CabinRequest)
        case update(CabinRequest)
        case delete(id: String)
    }

    var onEvent: ((Event) -> Void)?
    /// true = 구독 완료(실시간 수신 중), false = 끊김
    var onLiveChange: ((Bool) -> Void)?

    private var task: URLSessionWebSocketTask?
    private var listenTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var flight = ""
    private var stopped = true
    private var ref = 0

    func connect(flight: String) {
        disconnect()
        self.flight = flight
        stopped = false
        open()
    }

    func disconnect() {
        stopped = true
        listenTask?.cancel(); listenTask = nil
        heartbeatTask?.cancel(); heartbeatTask = nil
        task?.cancel(with: .goingAway, reason: nil); task = nil
    }

    /// 앱이 다시 활성화될 때 연결 상태가 의심스러우면 새로 연결
    func reconnect() {
        guard !flight.isEmpty else { return }
        connect(flight: flight)
    }

    private func nextRef() -> String { ref += 1; return String(ref) }

    private func open() {
        var comps = URLComponents(url: Config.supabaseURL.appendingPathComponent("realtime/v1/websocket"),
                                  resolvingAgainstBaseURL: false)!
        comps.scheme = "wss"
        comps.queryItems = [.init(name: "apikey", value: Config.apiKey), .init(name: "vsn", value: "1.0.0")]
        let ws = URLSession.shared.webSocketTask(with: comps.url!)
        task = ws
        ws.resume()

        let topic = "realtime:crew-\(flight)-\(UUID().uuidString.prefix(6))"
        let join: [String: Any] = [
            "topic": topic,
            "event": "phx_join",
            "ref": nextRef(),
            "join_ref": "1",
            "payload": [
                "config": [
                    "broadcast": ["self": false],
                    "presence": ["key": ""],
                    "postgres_changes": [[
                        "event": "*", "schema": "public", "table": "requests",
                        "filter": "flight=eq.\(flight)",
                    ]],
                ],
                "access_token": Config.apiKey,
            ],
        ]

        listenTask = Task { [weak self] in
            do {
                try await ws.send(.string(Self.encode(join)))
                self?.startHeartbeat(ws)
                while !Task.isCancelled {
                    let message = try await ws.receive()
                    if case .string(let text) = message { self?.handle(text, topic: topic) }
                }
            } catch {
                self?.connectionLost(ws)
            }
        }
    }

    private func startHeartbeat(_ ws: URLSessionWebSocketTask) {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(25))
                guard !Task.isCancelled, let self else { return }
                let hb: [String: Any] = ["topic": "phoenix", "event": "heartbeat", "payload": [:], "ref": self.nextRef()]
                try? await ws.send(.string(Self.encode(hb)))
            }
        }
    }

    private func connectionLost(_ ws: URLSessionWebSocketTask) {
        guard ws === task, !stopped else { return }
        heartbeatTask?.cancel()
        onLiveChange?(false)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, !self.stopped, ws === self.task else { return }
            self.open()
        }
    }

    private func handle(_ text: String, topic: String) {
        guard let obj = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any],
              let event = obj["event"] as? String,
              (obj["topic"] as? String) == topic,
              let payload = obj["payload"] as? [String: Any] else { return }

        switch event {
        case "system":
            if (payload["extension"] as? String) == "postgres_changes" {
                onLiveChange?((payload["status"] as? String) == "ok")
            }
        case "phx_error", "phx_close":
            task?.cancel(with: .abnormalClosure, reason: nil) // listen 루프가 에러로 끝나며 재연결
        case "postgres_changes":
            guard let data = payload["data"] as? [String: Any], let type = data["type"] as? String else { return }
            switch type {
            case "INSERT", "UPDATE":
                guard let record = data["record"],
                      let json = try? JSONSerialization.data(withJSONObject: record),
                      let row = try? JSON.decoder.decode(CabinRequest.self, from: json) else { return }
                onEvent?(type == "INSERT" ? .insert(row) : .update(row))
            case "DELETE":
                if let old = data["old_record"] as? [String: Any], let id = old["id"] as? String {
                    onEvent?(.delete(id: id))
                }
            default: break
            }
        default:
            break
        }
    }

    private static func encode(_ obj: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: obj)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }
}
