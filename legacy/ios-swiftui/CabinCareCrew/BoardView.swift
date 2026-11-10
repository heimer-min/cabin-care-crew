import SwiftUI

struct BoardView: View {
    @Environment(RequestStore.self) private var store
    @State private var filter: RequestStore.Filter = .open
    @State private var showSettings = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            VStack(spacing: 0) {
                header
                Picker("필터", selection: $filter) {
                    ForEach(RequestStore.Filter.allCases) { f in
                        Text("\(f.rawValue) \(store.count(f))").tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 12)

                list
            }
            .background(Color(.systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSettings) { SettingsView() }
            .alert("알림", isPresented: Binding(get: { store.errorMessage != nil },
                                                set: { if !$0 { store.errorMessage = nil } })) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
    }

    // MARK: 헤더

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("CABIN CARE ") .font(.caption.weight(.heavy)).kerning(2)
                + Text("✦").font(.caption).foregroundColor(.gold)
                + Text("  CREW").font(.caption2.weight(.bold)).kerning(2)
                Spacer()
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill").font(.title3)
                }
                .foregroundStyle(.white)
                .accessibilityLabel("설정")
            }
            Text("요청 보드").font(.largeTitle.bold())
            HStack(spacing: 8) {
                Label(store.flight, systemImage: "airplane")
                if !store.crewName.isEmpty {
                    Text("·")
                    Label(store.crewName, systemImage: "person.fill")
                }
                Spacer()
                ConnectionBadge(connection: store.connection)
            }
            .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .background(
            LinearGradient(colors: [Color(red: 0.063, green: 0.169, blue: 0.282), Color(red: 0.188, green: 0.373, blue: 0.514)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 24, bottomTrailingRadius: 24))
                .ignoresSafeArea(edges: .top)
        )
    }

    // MARK: 목록

    private var list: some View {
        let items = store.items(filter)
        return TimelineView(.periodic(from: .now, by: 30)) { context in
            List(items) { r in
                RequestCard(request: r, now: context.date,
                            isFresh: store.freshIDs.contains(r.id),
                            isBusy: store.busyIDs.contains(r.id)) { status in
                    Task { await store.setStatus(r, to: status) }
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .animation(.default, value: items.map(\.id))
            .refreshable { await store.reload() }
            .overlay {
                if items.isEmpty {
                    ContentUnavailableView(filter == .done ? "완료된 요청이 없습니다" : "새 요청이 없습니다",
                                           systemImage: filter == .done ? "checkmark.circle" : "tray",
                                           description: Text("승객이 QR로 요청하면 이곳에 바로 표시됩니다."))
                }
            }
        }
    }
}

struct ConnectionBadge: View {
    let connection: RequestStore.Connection

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
        }
        .font(.caption.weight(.bold))
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(.white.opacity(0.15), in: Capsule())
    }

    private var color: Color {
        switch connection { case .live: .green; case .connecting: .yellow; case .offline: .red }
    }
    private var text: String {
        switch connection { case .live: "실시간"; case .connecting: "연결 중"; case .offline: "연결 끊김" }
    }
}

#Preview {
    BoardView().environment(RequestStore())
}
