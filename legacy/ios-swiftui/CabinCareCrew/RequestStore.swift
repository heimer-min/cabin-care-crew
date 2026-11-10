import SwiftUI
import Observation

@MainActor
@Observable
final class RequestStore {
    enum Connection { case connecting, live, offline }

    enum Filter: String, CaseIterable, Identifiable {
        case open = "진행 중", pending = "접수됨", inProgress = "처리 중", done = "완료"
        var id: Self { self }
    }

    // 설정 (기기에 저장)
    var flight: String { didSet { defaults.set(flight, forKey: "flight") } }
    var crewName: String { didSet { defaults.set(crewName, forKey: "crewName") } }
    var soundOn: Bool { didSet { defaults.set(soundOn, forKey: "soundOn") } }
    var keepAwake: Bool { didSet { defaults.set(keepAwake, forKey: "keepAwake"); applyIdleTimer() } }

    // 상태
    private(set) var requests: [CabinRequest] = []
    private(set) var connection: Connection = .connecting
    private(set) var freshIDs: Set<String> = []
    private(set) var busyIDs: Set<String> = []
    var errorMessage: String?

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let realtime = RealtimeClient()
    @ObservationIgnored private var started = false

    init() {
        flight = defaults.string(forKey: "flight") ?? Config.defaultFlight
        crewName = defaults.string(forKey: "crewName") ?? ""
        soundOn = defaults.object(forKey: "soundOn") as? Bool ?? true
        keepAwake = defaults.object(forKey: "keepAwake") as? Bool ?? true
        realtime.onEvent = { [weak self] in self?.apply($0) }
        realtime.onLiveChange = { [weak self] in self?.liveChanged($0) }
    }

    // MARK: 연결

    func start() {
        guard !started else { return }
        started = true
        connect()
    }

    func connect() {
        connection = .connecting
        realtime.connect(flight: flight)
        Task { await reload() }
    }

    func changeFlight(to newValue: String) {
        let cleaned = newValue.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(10)
        let value = cleaned.isEmpty ? Config.defaultFlight : String(cleaned)
        guard value != flight else { return }
        flight = value
        requests = []
        connect()
    }

    /// 앱이 다시 화면에 나타났을 때: 목록을 새로 받고, 끊겨 있으면 재연결
    func resume() {
        guard started else { return }
        applyIdleTimer()
        if connection != .live { connect() } else { Task { await reload() } }
    }

    func reload() async {
        do {
            requests = try await SupabaseAPI.list(flight: flight)
        } catch {
            if (error as? URLError)?.code != .cancelled {
                errorMessage = "요청 목록을 불러오지 못했습니다.\n네트워크 연결을 확인해 주세요."
            }
        }
    }

    private func liveChanged(_ live: Bool) {
        let wasOffline = connection == .offline
        connection = live ? .live : .offline
        if live && wasOffline { Task { await reload() } } // 끊긴 동안 놓친 요청 보충
    }

    private func apply(_ event: RealtimeClient.Event) {
        switch event {
        case .insert(let row):
            guard row.flight == flight, !requests.contains(where: { $0.id == row.id }) else { return }
            requests.insert(row, at: 0)
            markFresh(row.id)
            Alerts.newRequest(row, sound: soundOn)
        case .update(let row):
            guard row.flight == flight else { return }
            if let i = requests.firstIndex(where: { $0.id == row.id }) { requests[i] = row } else { requests.insert(row, at: 0) }
        case .delete(let id):
            requests.removeAll { $0.id == id }
        }
    }

    private func markFresh(_ id: String) {
        freshIDs.insert(id)
        Task {
            try? await Task.sleep(for: .seconds(8))
            freshIDs.remove(id)
        }
    }

    // MARK: 상태 변경

    func setStatus(_ request: CabinRequest, to status: RequestStatus) async {
        busyIDs.insert(request.id)
        defer { busyIDs.remove(request.id) }
        let name = crewName.trimmingCharacters(in: .whitespaces)
        let handler: String? = status == .pending ? nil : (name.isEmpty ? request.handledBy : name)
        do {
            if let updated = try await SupabaseAPI.update(id: request.id, status: status, handledBy: handler),
               let i = requests.firstIndex(where: { $0.id == updated.id }) {
                withAnimation { requests[i] = updated }
            }
            Alerts.success()
        } catch {
            errorMessage = "상태를 변경하지 못했습니다. 다시 시도해 주세요."
        }
    }

    // MARK: 목록

    func items(_ filter: Filter) -> [CabinRequest] {
        switch filter {
        case .open:
            // 진행 중: 오래 기다린 요청이 위로
            requests.filter { $0.status != .done }.sorted { $0.createdAt < $1.createdAt }
        case .pending:
            requests.filter { $0.status == .pending }.sorted { $0.createdAt < $1.createdAt }
        case .inProgress:
            requests.filter { $0.status == .inProgress }.sorted { $0.createdAt < $1.createdAt }
        case .done:
            requests.filter { $0.status == .done }.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    func count(_ filter: Filter) -> Int { items(filter).count }

    func applyIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = keepAwake
    }
}
