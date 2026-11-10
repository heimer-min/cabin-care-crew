import SwiftUI

struct RequestCard: View {
    let request: CabinRequest
    let now: Date
    let isFresh: Bool
    let isBusy: Bool
    let onStatus: (RequestStatus) -> Void

    private var late: Bool { request.isLate(now: now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(request.seat)
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(Color.navy)
                if isFresh {
                    Text("NEW")
                        .font(.caption2.weight(.heavy))
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Color.gold, in: Capsule())
                        .foregroundStyle(.white)
                }
                Spacer()
                StatusBadge(status: request.status)
            }

            Text("\(request.emoji) \(request.title)")
                .font(.headline)

            if let meal = request.meal {
                Text("🍽️ \(meal)").font(.subheadline).foregroundStyle(.secondary)
            }

            if let note = request.note, !note.isEmpty {
                Text("💬 \(note)")
                    .font(.subheadline)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
            }

            HStack(spacing: 4) {
                Text(request.createdAt, format: .dateTime.hour().minute())
                Text("요청 ·")
                Text(elapsed)
                if late { Image(systemName: "clock.badge.exclamationmark.fill").foregroundStyle(.orange) }
                if let h = request.handledBy { Text("· 담당 \(h)") }
            }
            .font(.caption)
            .foregroundStyle(late ? .orange : .secondary)

            actions
                .padding(.top, 4)
        }
        .padding(16)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(borderColor, lineWidth: isFresh || late ? 2.5 : 1)
        )
        .opacity(request.status == .done ? 0.75 : 1)
        .animation(.easeInOut, value: isFresh)
    }

    private var borderColor: Color {
        if isFresh { return .gold }
        if late { return .orange }
        return Color(.separator)
    }

    private var elapsed: String {
        let mins = Int(now.timeIntervalSince(request.createdAt) / 60)
        if mins < 1 { return "방금" }
        if mins < 60 { return "\(mins)분 전" }
        return "\(mins / 60)시간 \(mins % 60)분 전"
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 10) {
            switch request.status {
            case .pending:
                button("확인 · 처리 시작", systemImage: "hand.raised.fill", prominent: true, to: .inProgress)
            case .inProgress:
                button("되돌리기", systemImage: "arrow.uturn.backward", prominent: false, to: .pending)
                button("완료", systemImage: "checkmark", prominent: true, to: .done)
            case .done:
                button("다시 열기", systemImage: "arrow.clockwise", prominent: false, to: .inProgress)
            }
        }
        .disabled(isBusy)
        .overlay { if isBusy { ProgressView() } }
    }

    @ViewBuilder
    private func button(_ title: String, systemImage: String, prominent: Bool, to status: RequestStatus) -> some View {
        let label = Label(title, systemImage: systemImage)
            .labelStyle(.titleAndIcon)
            .font(.subheadline.weight(.bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        if prominent {
            Button { onStatus(status) } label: { label }
                .buttonStyle(.borderedProminent)
                .tint(.navy)
        } else {
            Button { onStatus(status) } label: { label }
                .buttonStyle(.bordered)
                .tint(.navy)
        }
    }
}

struct StatusBadge: View {
    let status: RequestStatus
    var body: some View {
        Text(status.label)
            .font(.caption.weight(.heavy))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(status.tint.opacity(0.15), in: Capsule())
            .foregroundStyle(status.tint)
    }
}
