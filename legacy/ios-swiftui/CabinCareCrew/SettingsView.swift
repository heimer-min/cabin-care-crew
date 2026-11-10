import SwiftUI

struct SettingsView: View {
    @Environment(RequestStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var flightDraft = ""

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    TextField("예: KE123", text: $flightDraft)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                } header: {
                    Text("담당 항공편")
                } footer: {
                    Text("승객 QR 주소의 flight 값과 같아야 합니다. 예: ?flight=KE123&seat=24A")
                }

                Section("승무원") {
                    TextField("이름 (요청 담당자로 표시)", text: $store.crewName)
                }

                Section {
                    Toggle("새 요청 알림음", isOn: $store.soundOn)
                    Toggle("화면 꺼짐 방지", isOn: $store.keepAwake)
                    Button("알림 권한 설정 열기") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                } header: {
                    Text("알림")
                } footer: {
                    Text("앱이 화면에 켜져 있는 동안 새 요청을 실시간으로 받습니다. 시연 중에는 화면 꺼짐 방지를 켜 두세요.")
                }

                Section("연결 정보") {
                    LabeledContent("서버", value: Config.supabaseURL.host() ?? "")
                    LabeledContent("상태") { ConnectionBadge(connection: store.connection).foregroundStyle(.primary) }
                    Button("다시 연결") { store.connect() }
                }
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") {
                        store.changeFlight(to: flightDraft)
                        dismiss()
                    }
                }
            }
            .onAppear { flightDraft = store.flight }
        }
    }
}
